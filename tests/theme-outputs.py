#!/usr/bin/env python3
"""Offline coverage of template discovery, capture, and rollback; no shell hooks run."""
import importlib.util
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("theme_outputs", ROOT / "scripts/profile-theme.py")
theme = importlib.util.module_from_spec(spec)
spec.loader.exec_module(theme)

class OutputsTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="theme-outputs-")
        self.addCleanup(self.temp.cleanup)
        self.home = Path(self.temp.name)
        paths = {"HOME": self.home, "CONFIG": self.home / ".config", "STATE": self.home / ".local/state",
                 "DATA": self.home / ".local/share", "CACHE": self.home / ".cache",
                 "VAULT": self.home / "vault", "BUILTIN": self.home / "builtin.toml"}
        paths["THEME"] = paths["CONFIG"] / "hypr/noctalia.lua"
        for name, value in paths.items():
            patcher = patch.object(theme, name, value); patcher.start(); self.addCleanup(patcher.stop)
        self.write(theme.STATE / "noctalia/settings.toml", '[theme.templates]\nbuiltin_ids=[]\ncommunity_ids=["yazi","spicetify"]\n')
        self.metadata("yazi", '[templates.yazi]\noutput_path="$XDG_CONFIG_HOME/yazi/flavors/noctalia.yazi/flavor.toml"\npost_hook="touch /should-never-run"\n[templates.syntax]\noutput_path="$XDG_CONFIG_HOME/yazi/flavors/noctalia.yazi/tmtheme.xml"\n')
        self.metadata("spicetify", '[templates.spicetify]\noutput_path="$XDG_CONFIG_HOME/spicetify/Themes/Comfy/color.ini"\n')
    def write(self, path, text):
        path.parent.mkdir(parents=True, exist_ok=True); path.write_text(text); return path
    def metadata(self, name, text):
        return self.write(theme.STATE / f"noctalia/community-templates/{name}/template.toml", f"[catalog.{name}]\n" + text)
    def test_outputs_and_disabled_templates(self):
        self.metadata("unused", '[templates.unused]\noutput_path="$HOME/unused"\n')
        outputs = theme.template_outputs()
        self.assertIn(theme.CONFIG / "yazi/theme.toml", outputs)
        self.assertIn(theme.CONFIG / "spicetify/Themes/Comfy/color.ini", outputs)
        self.assertNotIn(self.home / "unused", outputs)
        self.assertFalse((Path('/should-never-run')).exists())
    def test_user_outputs_and_requires_path(self):
        self.write(theme.CONFIG / "noctalia/yazi.toml", '[theme.templates.user.git]\noutput_path="$XDG_CONFIG_HOME/yazi/theme.toml"\n')
        self.metadata("yazi", '[templates.optional]\nrequires_path="$HOME/not-installed"\noutput_path="$HOME/optional"\n')
        self.assertNotIn(self.home / "optional", theme.template_outputs())
        self.assertIn(theme.CONFIG / "yazi/theme.toml", theme.template_outputs())
    def test_snapshot_restores_and_removes_new_outputs(self):
        old = self.write(theme.CONFIG / "yazi/flavors/noctalia.yazi/flavor.toml", "old palette")
        created = theme.CONFIG / "spicetify/Themes/Comfy/color.ini"
        unrelated = self.write(theme.CONFIG / "yazi/history.sqlite3", "private history")
        backup = self.home / "backup"
        theme.snapshot(backup)
        old.write_text("new palette"); self.write(created, "new Spotify palette")
        theme.restore(backup)
        self.assertEqual(old.read_text(), "old palette")
        self.assertFalse(created.exists())
        self.assertEqual(unrelated.read_text(), "private history")
    def test_target_only_output_is_snapshotted_before_switch(self):
        self.metadata("target", '[templates.target]\noutput_path="$HOME/target-only"\n')
        target = self.write(self.home / "target.toml", '[theme.templates]\ncommunity_ids=["target"]\n')
        backup = self.home / "backup"; theme.snapshot(backup, target)
        records = json.loads((backup / "manifest.json").read_text())
        self.assertIn(str(self.home / "target-only"), [r["path"] for r in records])
        self.write(self.home / "target-only", "created during failed switch")
        theme.restore(backup); self.assertFalse((self.home / "target-only").exists())
    def test_capture_includes_outputs_not_private_state(self):
        output = self.write(theme.CONFIG / "yazi/flavors/noctalia.yazi/flavor.toml", "palette")
        history = self.write(theme.STATE / "yazi/home/history.sqlite3", "private")
        stream = io.BytesIO()
        class Stdout:
            buffer = stream
        with patch.object(theme.sys, "stdout", Stdout()): theme.capture()
        files = stream.getvalue().split(b"\0")
        self.assertIn(bytes(output), files); self.assertNotIn(bytes(history), files)
    def test_restore_does_not_depend_on_valid_current_settings(self):
        settings = theme.STATE / "noctalia/settings.toml"
        original = settings.read_text()
        backup = self.home / "backup"; theme.snapshot(backup)
        settings.write_text("[broken TOML")
        theme.restore(backup)
        self.assertEqual(settings.read_text(), original)
    def test_missing_metadata_fails_before_incomplete_backup(self):
        self.write(theme.STATE / "noctalia/settings.toml", '[theme.templates]\ncommunity_ids=["missing"]\n')
        with self.assertRaisesRegex(ValueError, "missing community template metadata"):
            theme.template_outputs()
    def test_system_symlink_is_not_imported(self):
        outside = self.home.parent / (self.home.name + "-external")
        outside.write_text("system palette"); self.addCleanup(outside.unlink)
        link = theme.CONFIG / "yazi/theme.toml"; link.parent.mkdir(parents=True, exist_ok=True); link.symlink_to(outside)
        self.assertFalse(theme.user_output(link))
    def test_unknown_dynamic_discovery_fails_without_executing(self):
        self.metadata("yazi", '[templates.unknown]\noutput_path_dynamic="touch /should-never-run"\n')
        with self.assertRaisesRegex(ValueError, "read-only output resolver"): theme.template_outputs()

if __name__ == "__main__": unittest.main()
