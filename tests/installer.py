#!/usr/bin/env python3
"""Installer end-to-end tests: real chezmoi, temporary homes, fake package/services."""
import importlib.util
import fcntl
import json
import os
from pathlib import Path
import shutil
import socket
import time
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
REAL_CHEZMOI = shutil.which("chezmoi")
FAKE = r"""#!/usr/bin/python3
import json,os,sys
from pathlib import Path
name=Path(sys.argv[0]).name; args=sys.argv[1:]
with open(os.environ['CALL_LOG'],'a') as log: log.write(json.dumps([name,*args])+'\n')
if name=='sudo':
 if args==['-v']:sys.exit(0)
 if args[0] not in ('pacman','systemctl','chsh'):raise SystemExit('unsafe sudo target')
 os.execvp(args[0],args)
elif name=='pacman':
 if '-Q' in args:
  pkg=args[-1]
  if pkg==os.getenv('MISSING_PACKAGE'):sys.exit(1)
  versions={'hyprland':os.getenv('HYPR_VERSION','0.57.2-4'),'noctalia':'5.7.0-1','yazi':'26.9.1-2'}
  print(pkg,versions.get(pkg,'1.0-1'))
 sys.exit(0)
elif name=='noctalia':
 if args[:2]==['config','validate'] and os.getenv('FAIL_VALIDATE'):sys.exit(1)
 if args[:3]==['msg','plugins','enable'] and args[-1]==os.getenv('FAIL_PLUGIN'):sys.exit(1)
 sys.exit(0)
elif name=='systemctl':
 if 'is-active' in args:sys.exit(0 if args[-1]==os.getenv('ACTIVE_BACKEND') else 1)
 if 'list-unit-files' in args:print(args[1]+' disabled')
 sys.exit(0)
elif name=='chezmoi':
 if 'apply' in args and os.getenv('FAIL_APPLY'):
  home=Path(os.environ['HOME']);(home/'.config/example.txt').write_text('partially applied')
  (home/'.config/new-file').write_text('partially created')
  sys.exit(1)
 os.execv(os.environ['REAL_CHEZMOI'],[os.environ['REAL_CHEZMOI'],*args])
elif name in ('yay','paru'):
 sys.exit(1 if os.getenv('FAIL_AUR') else 0)
else:sys.exit(0)
"""

class InstallerTests(unittest.TestCase):
 def setUp(self):
  self.temp=tempfile.TemporaryDirectory(prefix='hyprdots-install-');self.addCleanup(self.temp.cleanup)
  self.home=Path(self.temp.name)/'user home';self.home.mkdir()
  self.repo=self.home/'.dotfiles';self.repo.mkdir();(self.repo/'scripts').mkdir();(self.repo/'packages').mkdir()
  for name in ('install.sh','post-install.sh'):shutil.copy2(ROOT/name,self.repo/name)
  shutil.copy2(ROOT/'scripts/install-support.py',self.repo/'scripts/install-support.py')
  self.write('.chezmoiroot','dots\n')
  self.write('profiles/.current','black\n')
  for profile in ('black','malachite'):
   plugins='["author/tool"]' if profile=='black' else '["author/tool","ankitkumar/shloka"]'
   self.write(f'profiles/{profile}/noctalia/settings.toml',f'[theme]\nsource="builtin"\nbuiltin="Nord"\n[plugins]\nenabled={plugins}\n')
  self.write('packages/arch-desktop.txt','hyprland\nnoctalia\nyazi\npython\nfish\nchezmoi\nlua\nutil-linux\n')
  self.write('packages/aur-optional.txt','mpvpaper\n')
  self.write('dots/dot_config/hypr/hyprland.lua','return {}\n')
  self.write('dots/dot_config/example.txt','new /home/rev/path\n')
  self.write('dots/dot_config/new-file','new file\n')
  self.write('dots/dot_config/symlink_link','new-target')
  self.write('dots/Pictures/Wallpapers/test.jpg','fixture image')
  self.write('dots/dot_local/state/noctalia/settings.toml','[theme]\nsource="builtin"\n')
  self.write('scripts/profile-theme.py','import sys\n# discovery succeeds without desktop state\n')
  self.write('scripts/profile-switch','#!/bin/bash\nprintf "%s\\n" "$1" >> "$PROFILE_LOG"\n')
  (self.home/'.config').mkdir();self.original=self.home/'.config/example.txt'
  self.original.write_text('original');self.original.chmod(0o640)
  (self.home/'.config/link').symlink_to('old-target')
  self.bin=self.home/'bin';self.bin.mkdir()
  for command in ('sudo','pacman','systemctl','noctalia','chezmoi','fc-cache','xdg-user-dirs-update','chsh','sleep','yay','paru'):
   path=self.bin/command;path.write_text(FAKE);path.chmod(0o755)
  self.log=self.home/'calls.jsonl'
  self.env=dict(os.environ,HOME=str(self.home),PATH=str(self.bin)+':'+os.environ['PATH'],
                CALL_LOG=str(self.log),REAL_CHEZMOI=REAL_CHEZMOI,PROFILE_LOG=str(self.home/'profile.log'),
                HYPRLAND_INSTANCE_SIGNATURE='isolated-fixture',WAYLAND_DISPLAY='wayland-fixture')
  for name in ('XDG_CONFIG_HOME','XDG_STATE_HOME','XDG_CACHE_HOME','XDG_DATA_HOME'):
   self.env.pop(name,None)
 def write(self,relative,text):
  path=self.repo/relative;path.parent.mkdir(parents=True,exist_ok=True);path.write_text(text);return path
 def run_install(self,*args,**env):
  return subprocess.run(['bash',str(self.repo/'install.sh'),*args],env=dict(self.env,**env),capture_output=True,text=True,timeout=35)
 def calls(self):return [json.loads(line) for line in self.log.read_text().splitlines()] if self.log.exists() else []
 def assert_failed_cleanly(self,result):
  self.assertNotEqual(result.returncode,0,result.stdout+result.stderr)
  self.assertEqual(self.original.read_text(),'original')
  self.assertEqual(self.original.stat().st_mode & 0o777,0o640)
  self.assertEqual(os.readlink(self.home/'.config/link'),'old-target')
  self.assertFalse((self.home/'.config/new-file').exists())
  self.assertEqual((self.repo/'dots/dot_config/example.txt').read_text(),'new /home/rev/path\n')
 def test_success_personalizes_and_reruns(self):
  for _ in range(2):
   result=self.run_install('--yes','--no-services');self.assertEqual(result.returncode,0,result.stdout+result.stderr)
   self.assertEqual(self.original.read_text(),f'new {self.home}/path\n')
   self.assertEqual(os.readlink(self.home/'.config/link'),'new-target')
  self.assertEqual(len(list((self.home/'.local/state/hyprdots').glob('install-backup-*/manifest.json'))),2)
  config=(self.home/'.config/chezmoi/chezmoi.toml').read_text()
  self.assertIn(str(self.repo/'dots'),config)
  self.assertFalse(any(call[0]=='systemctl' for call in self.calls()))
  self.assertFalse(any(call[0]=='hyprctl' for call in self.calls()))
  upgrades=[c for c in self.calls() if c[:2]==['pacman','-Syu']]
  self.assertEqual(len(upgrades),2);self.assertTrue(all('--needed' in c for c in upgrades))
 def test_apply_failure_restores_files_modes_links_and_source(self):
  self.assert_failed_cleanly(self.run_install('--yes','--no-services',FAIL_APPLY='1'))
 def test_validation_failure_rolls_back(self):
  self.assert_failed_cleanly(self.run_install('--yes','--no-services',FAIL_VALIDATE='1'))
 def test_commit_failure_rolls_back(self):
  p=self.repo/'scripts/install-support.py';text=p.read_text().replace('        commands[operation](*arguments)','        if operation == "commit": raise ValueError("injected commit failure")\n        commands[operation](*arguments)');p.write_text(text)
  self.assert_failed_cleanly(self.run_install('--yes','--no-services'))
 def test_backup_failure_never_applies(self):
  p=self.repo/'scripts/install-support.py';text=p.read_text().replace('        commands[operation](*arguments)','        if operation == "backup": raise ValueError("injected backup failure")\n        commands[operation](*arguments)');p.write_text(text)
  self.assert_failed_cleanly(self.run_install('--yes','--no-services'))
  self.assertFalse(any('apply' in c for c in self.calls() if c[0]=='chezmoi'))
 def test_syntax_failure_leaves_checkout_and_targets_unchanged(self):
  self.write('dots/dot_config/hypr/hyprland.lua','local = syntax error\n')
  self.assert_failed_cleanly(self.run_install('--yes','--no-services'))
 def test_decline_apply_preserves_checkout(self):
  result=subprocess.run(['bash',str(self.repo/'install.sh'),'--no-services'],env=self.env,input='y\nn\n',capture_output=True,text=True,timeout=35)
  self.assertEqual(result.returncode,0,result.stderr)
  self.assertEqual(self.original.read_text(),'original')
  self.assertEqual((self.repo/'dots/dot_config/example.txt').read_text(),'new /home/rev/path\n')
 def test_check_is_read_only(self):
  before={str(p.relative_to(self.home)) for p in self.home.rglob('*')}
  result=self.run_install('--check');self.assertEqual(result.returncode,0,result.stdout+result.stderr)
  after={str(p.relative_to(self.home)) for p in self.home.rglob('*')}
  self.assertEqual(after-before,{'calls.jsonl'})
  self.assertFalse(any(c[0]=='sudo' for c in self.calls()))
 def test_installer_lock_prevents_concurrent_package_operations(self):
  state=self.home/'.local/state/hyprdots';state.mkdir(parents=True)
  with (state/'install.lock').open('w') as lock:
   fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
   result=self.run_install('--yes','--no-services')
  self.assertNotEqual(result.returncode,0);self.assertIn('Another installer',result.stderr)
  self.assertFalse(any('-Syu' in c for c in self.calls()))
 def test_alternate_chezmoi_config_is_not_discarded(self):
  path=self.home/'.config/chezmoi/chezmoi.yaml';path.parent.mkdir();path.write_text('sourceDir: /old\n')
  result=self.run_install('--yes','--no-services')
  self.assertNotEqual(result.returncode,0);self.assertIn('migrated to TOML',result.stderr)
  self.assertEqual(path.read_text(),'sourceDir: /old\n');self.assertFalse(self.calls())
 def test_old_version_is_rejected_before_deployment(self):
  result=self.run_install('--yes','--no-services',HYPR_VERSION='0.55.0-1')
  self.assert_failed_cleanly(result);self.assertIn('older than required',result.stderr)
 def test_profile_selection_and_tty_opt_in(self):
  result=self.run_install('--yes','--no-services','--profile','malachite','--tty-autostart')
  self.assertEqual(result.returncode,0,result.stdout+result.stderr)
  self.assertEqual((self.repo/'profiles/.current').read_text(),'malachite\n')
  self.assertTrue((self.home/'.local/state/hyprdots/tty-autostart').exists())
  self.assertIn('ankitkumar/shloka',(self.home/'.local/state/noctalia/settings.toml').read_text())
 def test_fish_startup_is_opt_in_local_and_tty_only(self):
  for name,body in {'tty':'#!/bin/sh\nprintf "/dev/tty1\\n"\n',
                    'start-hyprland':'#!/bin/sh\nprintf "started\\n" >> "$HOME/started"\n'}.items():
   path=self.bin/name;path.write_text(body)
   path.chmod(0o755)
  command=['fish','--no-config','--interactive','--login','--command','source $argv[1]',
           str(ROOT/'dots/dot_config/fish/private_conf.d/auto-Hypr.fish')]
  env=dict(self.env)
  for name in ('DISPLAY','WAYLAND_DISPLAY','SSH_CONNECTION','SSH_TTY'):env.pop(name,None)
  result=subprocess.run(command,env=env,capture_output=True,text=True,timeout=10)
  self.assertEqual(result.returncode,0,result.stderr);self.assertFalse((self.home/'started').exists())
  marker=self.home/'.local/state/hyprdots/tty-autostart';marker.parent.mkdir(parents=True);marker.touch()
  for flags in ({'SSH_CONNECTION':'test'},{'WAYLAND_DISPLAY':'wayland-test'}):
   result=subprocess.run(command,env=dict(env,**flags),capture_output=True,text=True,timeout=10)
   self.assertEqual(result.returncode,0,result.stderr);self.assertFalse((self.home/'started').exists())
  result=subprocess.run(command,env=env,capture_output=True,text=True,timeout=10)
  self.assertEqual(result.returncode,0,result.stderr);self.assertTrue((self.home/'started').exists())
 def test_private_state_layout(self):
  state=self.repo/'dots/dot_local/state/noctalia'
  state.rename(state.with_name('private_noctalia'))
  result=self.run_install('--yes','--no-services');self.assertEqual(result.returncode,0,result.stdout+result.stderr)
  self.assertEqual((self.home/'.local/state/noctalia').stat().st_mode & 0o777,0o700)
 def test_existing_chezmoi_options_are_preserved(self):
  config=self.home/'.config/chezmoi/chezmoi.toml';config.parent.mkdir();config.write_text('sourceDir="/old"\ncolor=false\n[edit]\ncommand="nvim"\n')
  result=self.run_install('--yes','--no-services');self.assertEqual(result.returncode,0,result.stdout+result.stderr)
  self.assertIn('command="nvim"',config.read_text());self.assertIn('color=false',config.read_text())
 def test_network_backend_is_not_replaced(self):
  result=self.run_install('--yes',ACTIVE_BACKEND='iwd.service')
  self.assertEqual(result.returncode,0,result.stdout+result.stderr)
  self.assertFalse(any('NetworkManager.service' in c and 'enable' in c for c in self.calls()))
 def test_optional_aur_failure_is_reported(self):
  result=self.run_install('--yes','--no-services','--with-aur',FAIL_AUR='1')
  self.assertEqual(result.returncode,0,result.stdout+result.stderr)
  self.assertIn('optional AUR packages failed',result.stderr)
  self.assertTrue(any(c[0]=='yay' and '--noconfirm' in c for c in self.calls()))
 def test_post_install_uses_selected_profile_and_is_repeatable(self):
  for _ in range(2):
   result=subprocess.run(['bash',str(self.repo/'post-install.sh'),'--yes'],env=self.env,capture_output=True,text=True,timeout=35)
   self.assertEqual(result.returncode,0,result.stdout+result.stderr)
  enabled=[c[-1] for c in self.calls() if c[:4]==['noctalia','msg','plugins','enable']]
  self.assertEqual(enabled,['author/tool','author/tool'])
  self.assertEqual((self.home/'profile.log').read_text(),'black\nblack\n')
 @unittest.skipUnless(shutil.which('mpd'), 'MPD binary unavailable')
 def test_real_mpd_configuration_in_isolated_home(self):
  state=self.home/'.local/state/mpd';(state/'playlists').mkdir(parents=True)
  (self.home/'Music').mkdir();runtime=self.home/'runtime';runtime.mkdir(mode=0o700)
  endpoint=self.home/'mpd.sock'
  config=(ROOT/'dots/dot_config/mpd/mpd.conf').read_text()
  config=config.replace('"~/', '"'+str(self.home)+'/')
  config=config.replace('bind_to_address "127.0.0.1"','bind_to_address "'+str(endpoint)+'"')
  path=self.home/'mpd.conf';path.write_text(config)
  env=dict(self.env,PULSE_SERVER='unix:'+str(self.home/'no-pulse'),XDG_RUNTIME_DIR=str(runtime),
           DBUS_SESSION_BUS_ADDRESS='unix:path='+str(self.home/'no-dbus'))
  proc=subprocess.Popen([shutil.which('mpd'),'--no-daemon','--stderr',str(path)],env=env,
                        stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.PIPE)
  try:
   for _ in range(100):
    if endpoint.exists() or proc.poll() is not None:break
    time.sleep(.05)
   self.assertIsNone(proc.poll(),proc.stderr.read().decode() if proc.poll() is not None else '')
   with socket.socket(socket.AF_UNIX,socket.SOCK_STREAM) as client:
    client.settimeout(2);client.connect(str(endpoint))
    self.assertTrue(client.recv(1024).startswith(b'OK MPD'))
    client.sendall(b'outputs\n')
    data=b''
    while b'\nOK\n' not in data:data+=client.recv(4096)
    self.assertIn(b'rmpc visualizer',data)
  finally:
   proc.terminate()
   try:proc.communicate(timeout=5)
   except subprocess.TimeoutExpired:proc.kill();proc.communicate(timeout=5)
 def test_post_install_requires_a_desktop_session(self):
  result=subprocess.run(['bash',str(self.repo/'post-install.sh'),'--yes'],env=dict(self.env,HYPRLAND_INSTANCE_SIGNATURE='',WAYLAND_DISPLAY=''),capture_output=True,text=True,timeout=10)
  self.assertNotEqual(result.returncode,0);self.assertIn('inside your Hyprland',result.stderr)
  self.assertFalse(self.calls())
 def test_failed_plugin_prevents_theme_activation(self):
  result=subprocess.run(['bash',str(self.repo/'post-install.sh'),'--yes'],env=dict(self.env,FAIL_PLUGIN='author/tool'),capture_output=True,text=True,timeout=35)
  self.assertNotEqual(result.returncode,0)
  self.assertFalse((self.home/'profile.log').exists())
  self.assertEqual(sum(c[:4]==['noctalia','msg','plugins','enable'] for c in self.calls()),3)

if __name__=='__main__':unittest.main()
