"""Run: python3 -B test_home.py; add --integration for live Yazi checks."""
import importlib.util
import os
import sys
import tempfile
import unittest
from pathlib import Path
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location('dashboard', Path(__file__).with_name('dashboard.py'))
home = importlib.util.module_from_spec(spec)
spec.loader.exec_module(home)

class StoreTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='yazi-home-unit-')
        self.root = Path(self.temp.name)
        self.store = home.Store(self.root/'state/history.sqlite3')
        self.a = self.root/'alpha space'; self.a.mkdir()
        self.b = self.root/'βeta'; self.b.mkdir()
    def tearDown(self):
        self.store.db.close()
        self.temp.cleanup()
    def test_frequency_recent_and_unique(self):
        for path in [self.a, self.a, self.b]:
            self.store.record(str(path))
        self.assertEqual(self.store.rows(1)[0][0], str(self.a))
        self.assertEqual(self.store.rows(1)[0][2], 2)
        self.assertEqual(self.store.rows(2)[0][0], str(self.b))
        self.assertEqual(len(self.store.rows(2)), 2)
    def test_bookmark_persistence_and_removal(self):
        self.store.toggle(str(self.a))
        again = home.Store(self.root/'state/history.sqlite3')
        try:
            self.assertIn(str(self.a), [r[0] for r in again.rows(0)])
            again.toggle(str(self.a))
            self.assertNotIn(str(self.a), [r[0] for r in self.store.rows(0)])
        finally:
            again.db.close()
    def test_filter_and_missing_remote_paths(self):
        self.store.record(str(self.b))
        self.assertEqual(self.store.rows(1, 'ΒETA')[0][0], str(self.b))
        self.store.record('sftp://example/path')
        self.b.rmdir()
        self.assertEqual(self.store.rows(1), [])
    def test_concurrent_connections_preserve_counts(self):
        again = home.Store(self.root/'state/history.sqlite3')
        try:
            for _ in range(3):
                self.store.record(str(self.a)); again.record(str(self.a))
            self.assertEqual(self.store.rows(1)[0][2], 6)
        finally:
            again.db.close()
    def test_retention(self):
        with self.store.db:
            self.store.db.executemany('INSERT INTO visits VALUES (?, 1, ?)',
                                     [(f'/missing/{i}', i) for i in range(1005)])
        self.store.record(str(self.a))
        self.assertEqual(self.store.db.execute('SELECT count(*) FROM visits').fetchone()[0], 1000)
    def test_save_is_idempotent(self):
        self.store.save(str(self.a))
        self.store.save(str(self.a))
        self.assertEqual([r[0] for r in self.store.rows(0)].count(str(self.a)), 1)
    def test_fuzzy_ranking_and_unicode_width(self):
        rows = [(str(self.a), 'Workspace', 1), (str(self.b), 'Other', 1)]
        self.assertIsNotNone(home.match_score(rows[0], 'wsp'))
        self.assertIsNone(home.match_score(rows[1], 'zzzz'))
        self.assertLessEqual(home.cell_width(home.clipped('資料 directory', 8)), 8)
        self.assertEqual(home.clipped('abc', 0), '')
    def test_render_is_cached_and_fits_screen(self):
        from unittest.mock import patch
        self.store.record(str(self.a))
        dashboard = home.Dashboard(self.store, str(self.root))
        class Screen:
            def __init__(self, height, width): self.height, self.width = height, width
            def getmaxyx(self): return self.height, self.width
            def erase(self): pass
            def refresh(self): pass
            def addstr(self, y, x, text, *args):
                assert 0 <= y < self.height and 0 <= x < self.width
                assert x+home.cell_width(text) < self.width
        with patch.object(self.store, 'rows', side_effect=AssertionError('draw queried data')):
            for height, width in [(32, 120), (24, 80), (18, 45), (10, 20), (40, 180)]:
                dashboard.screen = Screen(height, width)
                for section in range(3):
                    dashboard.section = section
                    dashboard.draw()
                    dashboard.help = True
                    dashboard.draw()
        dashboard.query = 'alpha'
        dashboard.update_filter()
        self.assertIn(str(self.a), [r[0] for r in dashboard.rows(1)])
    def test_control_characters(self):
        self.assertEqual(home.display('a\x1bb\nc'), 'a b c')


def integration():
    import fcntl, pty, select, signal, sqlite3, struct, subprocess, time
    def read_for(fd, seconds):
        out=b''; end=time.monotonic()+seconds
        while time.monotonic()<end:
            if select.select([fd], [], [], 0.1)[0]:
                try:
                    chunk=os.read(fd,65536)
                    if not chunk: break
                    out+=chunk
                except OSError: break
        return out
    def until(fd, expected, timeout=20):
        out=b''; end=time.monotonic()+timeout
        while expected not in out.decode(errors='replace') and time.monotonic()<end:
            out+=read_for(fd,0.2)
        assert expected in out.decode(errors='replace'), 'Missing '+expected+': '+out.decode(errors='replace')[-5000:]
        return out
    def stop(proc):
        if proc.poll() is not None:
            return
        os.killpg(proc.pid, signal.SIGTERM)
        try:
            proc.wait(timeout=2)
        except subprocess.TimeoutExpired:
            os.killpg(proc.pid, signal.SIGKILL)
            proc.wait(timeout=5)
    with tempfile.TemporaryDirectory(prefix='yazi-home-integration-') as temp:
        root=Path(temp); target=root/'target space'; target.mkdir()
        env=dict(os.environ, TERM='xterm-256color', COLORTERM='truecolor', XDG_STATE_HOME=str(root/'state'), PWD=str(root))
        def launch(*entries):
            master,slave=pty.openpty()
            fcntl.ioctl(master, termios.TIOCSWINSZ, struct.pack('HHHH',32,120,0,0))
            proc=subprocess.Popen(['yazi',*entries],cwd=root,stdin=slave,stdout=slave,stderr=slave,env=env,start_new_session=True)
            os.close(slave)
            return master,proc
        import termios
        m,p=launch(); output=b''
        try:
            output+=until(m,'D E W')
            output+=read_for(m,0.3)
            decoded=output.decode(errors='replace')
            assert 'FREQUENT' in decoded and 'RECENT' in decoded, 'Wide panels missing'
            os.write(m,b'b'); output+=read_for(m,0.5)
            os.write(m,b'g'+str(target).encode()+b'\r')
            output+=until(m,'NORMAL')
            output+=read_for(m,0.5)
            db=sqlite3.connect(root/'state/yazi/home/history.sqlite3')
            assert db.execute('SELECT 1 FROM bookmarks WHERE path=?',(str(root),)).fetchone(), 'Bookmark not saved'
            # Directory actions can settle after the first frame on return.
            end=time.monotonic()+5
            while not db.execute('SELECT 1 FROM visits WHERE path=?',(str(target),)).fetchone() and time.monotonic()<end:
                output+=read_for(m,0.2)
            assert db.execute('SELECT 1 FROM visits WHERE path=?',(str(target),)).fetchone(), 'Jump/tracking failed'
            os.write(m,b'gH'); output+=until(m,'D E W')
            fcntl.ioctl(m,termios.TIOCSWINSZ,struct.pack('HHHH',20,65,0,0)); p.send_signal(signal.SIGWINCH)
            output+=read_for(m,0.6)
            os.write(m,b'3'); output+=read_for(m,0.4)
            os.write(m,b'/target'); output+=read_for(m,0.3)
            os.write(m,b'\r'); output+=until(m,'NORMAL')
            os.write(m,b'gH'); output+=until(m,'D E W')
            os.write(m,b'\x1b'); output+=until(m,'NORMAL')
            os.write(m,b'q'); output+=read_for(m,0.5)
            if p.poll() is None:
                os.write(m,b'q'); output+=read_for(m,0.5)
            # Catch errors in the terminal bridge, not just the standalone helper.
            text=output.decode(errors='replace')
            assert not any(e in text for e in ['runtime error','stack traceback','Traceback','Failed to']), text[-5000:]
            db.close()
        finally:
            if p.poll() is None:
                stop(p)
            os.close(m)
        # Launch again against the same state: bookmarks survive process exit.
        m,p=launch()
        try:
            until(m,'D E W')
            db=sqlite3.connect(root/'state/yazi/home/history.sqlite3')
            assert db.execute('SELECT 1 FROM bookmarks WHERE path=?',(str(root),)).fetchone()
            assert db.execute('SELECT count FROM visits WHERE path=?',(str(root),)).fetchone()[0]>=2
            db.close()
            os.write(m,b'q')
            quit_output = read_for(m, 2)
            p.wait(timeout=15)
            assert p.returncode == 0, 'Dashboard q did not quit Yazi cleanly'
        finally:
            if p.poll() is None:
                stop(p)
            os.close(m)
        # Explicit paths must browse directly, including the current cwd and files.
        sample = root/'sample file.txt'; sample.write_text('Yazi startup test\n')
        for entries in [(str(root),), (str(target),), ('.',), (str(sample),), (str(root),str(target))]:
            m,p=launch(*entries)
            try:
                output=until(m,'NORMAL')
                assert 'D E W' not in output.decode(errors='replace'), ('Unexpected startup dashboard',entries)
                # Skipping startup must not disable manually opening the dashboard.
                os.write(m,b'gH'); until(m,'D E W')
                os.write(m,b'\x1b'); until(m,'NORMAL')
                os.write(m,b'q'); read_for(m,.3)
                p.wait(timeout=15)
                assert p.returncode==0, entries
            finally:
                if p.poll() is None:
                    stop(p)
                os.close(m)
    print('PASS: no-argument dashboard startup; explicit directories, cwd, files and multiple paths skip startup; manual g H, bookmarks, tracking, layouts and clean exit.')

if __name__ == '__main__':
    if '--integration' in sys.argv:
        integration()
    else:
        unittest.main()
