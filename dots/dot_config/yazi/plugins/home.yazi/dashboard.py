#!/usr/bin/env python3
"""Home dashboard companion for Yazi. Python standard library only."""
import argparse
import curses
import os
import sqlite3
import sys
import time
import tomllib
import unicodedata
from pathlib import Path

SECTIONS = ('BOOKMARKS', 'FREQUENT', 'RECENT')


def state_path():
    return Path(os.environ.get('XDG_STATE_HOME', str(Path.home() / '.local/state'))) / 'yazi/home/history.sqlite3'


class Store:
    def __init__(self, path=None):
        path = Path(path) if path else state_path()
        path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        self.db = sqlite3.connect(path, timeout=5)
        self.db.execute('CREATE TABLE IF NOT EXISTS visits (path TEXT PRIMARY KEY, count INTEGER NOT NULL, last REAL NOT NULL)')
        self.db.execute('CREATE TABLE IF NOT EXISTS bookmarks (path TEXT PRIMARY KEY, label TEXT NOT NULL, created REAL NOT NULL)')
        self.db.execute('CREATE TABLE IF NOT EXISTS settings (key TEXT PRIMARY KEY, value TEXT)')
        with self.db:
            if not self.db.execute("SELECT 1 FROM settings WHERE key='seeded'").fetchone():
                home = Path.home()
                seeds = [('Home', home), ('Workspace', home/'Workspace'), ('Projects', home/'Projects'),
                         ('Downloads', home/'Downloads'), ('Documents', home/'Documents'),
                         ('Notes', home/'Workspace/notes/obsidian/0000'), ('Config', home/'.config')]
                for label, target in seeds:
                    if target.is_dir():
                        self.db.execute('INSERT OR IGNORE INTO bookmarks VALUES (?, ?, ?)', (str(target), label, time.time()))
                self.db.execute("INSERT INTO settings VALUES ('seeded', '1')")

    def record(self, path):
        # Remote URLs are intentionally excluded from the local directory tracker.
        if not path.startswith('/') or not os.path.isdir(path):
            return
        with self.db:
            self.db.execute('INSERT INTO visits VALUES (?, 1, ?) ON CONFLICT(path) DO UPDATE SET count=count+1, last=excluded.last', (path, time.time()))
            self.db.execute('DELETE FROM visits WHERE path NOT IN (SELECT path FROM visits ORDER BY last DESC LIMIT 1000)')

    def save(self, path):
        if not os.path.isdir(path):
            return 'Directory no longer exists'
        with self.db:
            self.db.execute('INSERT OR IGNORE INTO bookmarks VALUES (?, ?, ?)', (path, Path(path).name or '/', time.time()))
        return 'Bookmark saved'

    def toggle(self, path):
        with self.db:
            if self.db.execute('SELECT 1 FROM bookmarks WHERE path=?', (path,)).fetchone():
                self.db.execute('DELETE FROM bookmarks WHERE path=?', (path,))
                return 'Bookmark removed'
            if not os.path.isdir(path):
                return 'Directory no longer exists'
            self.db.execute('INSERT INTO bookmarks VALUES (?, ?, ?)', (path, Path(path).name or '/', time.time()))
            return 'Bookmark saved'

    def rows(self, section, query=''):
        if section == 0:
            rows = self.db.execute('SELECT path, label, 0 FROM bookmarks ORDER BY created, path').fetchall()
        else:
            order = 'count DESC, last DESC, path' if section == 1 else 'last DESC, path'
            rows = self.db.execute('SELECT path, path, count FROM visits ORDER BY '+order).fetchall()
            rows = [(p, Path(p).name or '/', n) for p, _, n in rows]
        return [(p, label, n) for p, label, n in rows
                if os.path.isdir(p) and query.casefold() in (p+' '+label).casefold()]


def display(value):
    # Keep filenames containing control characters from affecting terminal output.
    return ''.join(c if c.isprintable() else ' ' for c in str(value))


def short(path):
    home = str(Path.home())
    return '~'+path[len(home):] if path == home or path.startswith(home+'/') else path


def cell_width(text):
    return sum(0 if unicodedata.combining(c) else 2 if unicodedata.east_asian_width(c) in ('W', 'F') else 1 for c in text)


def clipped(text, width):
    text = display(text)
    if width <= 0:
        return ''
    if cell_width(text) <= width:
        return text
    out, used = '', 0
    for char in text:
        size = cell_width(char)
        if used+size > width-1:
            break
        out += char
        used += size
    return out+'…'


def path_fit(path, width):
    text = display(short(path))
    if cell_width(text) <= width:
        return text
    # Preserve the destination name rather than only the start of a long path.
    tail = Path(text).name
    if cell_width(tail)+3 < width:
        return clipped(str(Path(text).parent), width-cell_width(tail)-2)+'/'+tail
    return clipped(text, width)


def match_score(row, query):
    path, label, _ = row
    haystack = (label+' '+short(path)).casefold()
    tokens = query.casefold().split()
    if not tokens:
        return 0
    score = 0
    for token in tokens:
        if token in haystack:
            score += haystack.index(token)
            continue
        cursor, gaps = 0, 0
        for char in token:
            pos = haystack.find(char, cursor)
            if pos < 0:
                return None
            gaps += pos-cursor
            cursor = pos+1
        score += 100+gaps
    return score


class Dashboard:
    def __init__(self, store, cwd):
        self.store, self.cwd = store, cwd
        self.section = 0
        self.indices = [0, 0, 0]
        self.query = ''
        self.message = ''
        self.prompt_mode = None
        self.prompt = ''
        self.colors = {}
        self.help = False
        self.visible = 8
        self.reload()

    def reload(self):
        # Read once on open/refresh or bookmark edits, never while idle or drawing.
        self.cached = [self.store.rows(i) for i in range(3)]
        self.last_visits = dict(self.store.db.execute('SELECT path, last FROM visits'))
        self.bookmarks = {row[0] for row in self.cached[0]}
        self.update_filter()

    def update_filter(self):
        self.filtered = []
        for rows in self.cached:
            scored = [(match_score(row, self.query), index, row) for index, row in enumerate(rows)]
            scored = [item for item in scored if item[0] is not None]
            if self.query.strip():
                scored.sort(key=lambda item: (item[0], item[1]))
            self.filtered.append([item[2] for item in scored])
        if self.query and not self.filtered[self.section]:
            self.section = next((i for i, rows in enumerate(self.filtered) if rows), self.section)
        self.clamp()

    def clamp(self):
        self.indices = [max(0, min(index, len(self.filtered[i])-1)) for i, index in enumerate(self.indices)]

    def rows(self, section):
        return self.filtered[section]

    def selected(self):
        rows = self.rows(self.section)
        return rows[self.indices[self.section]][0] if rows else None

    def color_setup(self):
        if not curses.has_colors():
            self.colors = {name: 0 for name in ('normal', 'accent', 'muted', 'selected', 'lavender', 'panel')}
            self.colors['selected'] = curses.A_REVERSE
            return
        curses.start_color()
        config = Path(os.environ.get('XDG_CONFIG_HOME', str(Path.home() / '.config')))
        try:
            theme = tomllib.loads((config / 'yazi/flavors/noctalia.yazi/flavor.toml').read_text())
            colors = {
                'cyan': theme['mode']['normal_main']['bg'], 'lavender': theme['mode']['unset_main']['bg'],
                'text': theme['mgr']['cwd']['fg'], 'muted': theme['mode']['normal_alt']['fg'],
                'bg': theme['status']['progress_normal']['bg'], 'panel': theme['mode']['normal_alt']['bg'],
            }
            palette = {name: tuple(int(value[i:i+2], 16) for i in (1, 3, 5)) for name, value in colors.items()}
        except (OSError, ValueError, KeyError):
            palette = {'cyan': (255, 255, 255), 'lavender': (192, 192, 192),
                       'text': (255, 255, 255), 'muted': (128, 128, 128),
                       'bg': (0, 0, 0), 'panel': (0, 0, 0)}
        fallback = {'cyan': 6, 'lavender': 5, 'text': 7, 'muted': 7, 'bg': 0, 'panel': 0}
        cube = (0, 95, 135, 175, 215, 255)
        palette256 = [(16+36*r+6*g+b, (rv, gv, bv))
                      for r, rv in enumerate(cube)
                      for g, gv in enumerate(cube)
                      for b, bv in enumerate(cube)]
        palette256 += [(232+i, (8+10*i,)*3) for i in range(24)]
        slots = {name: min(palette256, key=lambda c: sum((a-b)**2 for a, b in zip(rgb, c[1])))[0]
                 if curses.COLORS >= 256 else fallback[name] for name, rgb in palette.items()}
        for i, (name, fg, bg) in enumerate([
            ('normal', 'text', 'bg'), ('accent', 'cyan', 'bg'),
            ('muted', 'muted', 'bg'), ('selected', 'cyan', 'panel'),
            ('lavender', 'lavender', 'bg'), ('panel', 'text', 'panel')], 1):
            curses.init_pair(i, slots[fg], slots[bg])
            self.colors[name] = curses.color_pair(i)
        self.colors['accent'] |= curses.A_BOLD
        self.colors['selected'] |= curses.A_BOLD

    def put(self, y, x, text, style='normal', width=None):
        h, w = self.screen.getmaxyx()
        if y < 0 or y >= h or x < 0 or x >= w-1:
            return
        limit = min(w-x-1, width if width is not None else w-x-1)
        if limit < 1:
            return
        try:
            self.screen.addstr(y, x, clipped(text, limit), self.colors.get(style, 0))
        except curses.error:
            pass

    def box(self, x, y, w, h, active):
        if w < 3 or h < 3:
            return
        style = 'accent' if active else 'muted'
        self.put(y, x, '╭'+'─'*(w-2)+'╮', style)
        self.put(y+h-1, x, '╰'+'─'*(w-2)+'╯', style)
        for line in range(y+1, y+h-1):
            self.put(line, x, '│', style)
            self.put(line, x+w-1, '│', style)

    def age(self, path):
        seconds = max(0, time.time()-self.last_visits.get(path, time.time()))
        if seconds < 60:
            return 'now'
        if seconds < 3600:
            return f'{int(seconds//60)}m'
        if seconds < 86400:
            return f'{int(seconds//3600)}h'
        return f'{int(seconds//86400)}d'

    def draw_panel(self, section, x, y, w, height):
        active = section == self.section
        rows = self.rows(section)
        index = self.indices[section]
        self.box(x, y, w, height, active)
        self.put(y, x+2, f' {section+1} {SECTIONS[section]} ', 'accent' if active else 'muted', w-8)
        count_badge = f' {len(rows)} '
        self.put(y, x+w-cell_width(count_badge)-2, count_badge, 'muted')
        visible = max(1, height-3)
        self.visible = visible
        start = max(0, min(index-visible//2, len(rows)-visible))
        if not rows:
            self.put(y+2, x+2, 'No matches' if self.query else 'Nothing here yet', 'muted', w-4)
            if height >= 6:
                self.put(y+3, x+2, 'b saves this folder' if section == 0 else 'Builds as you browse', 'muted', w-4)
            return
        for offset, (path, label, count) in enumerate(rows[start:start+visible]):
            selected = active and start+offset == index
            meta = f'{count}×' if section == 1 else self.age(path) if section == 2 else ''
            prefix = '› ' if selected else '  '
            available = w-4-cell_width(meta)-(1 if meta else 0)
            text = clipped(prefix+label, available)
            text += ' '*max(0, available-cell_width(text))
            if meta:
                text += ' '+meta
            self.put(y+2+offset, x+2, text, 'selected' if selected else 'normal', w-4)
        if len(rows) > visible:
            marker = f' {index+1}/{len(rows)} '
            self.put(y+height-1, x+w-cell_width(marker)-2, marker, 'muted')

    def draw(self):
        self.screen.erase()
        h, w = self.screen.getmaxyx()
        if h < 12 or w < 26:
            self.put(0, 1, 'DEW / HOME', 'accent')
            self.put(2, 1, 'Resize terminal to browse', 'muted')
            self.put(h-2, 1, 'Esc returns to Yazi', 'muted')
            self.screen.refresh()
            return
        width = min(128, w-2)
        x = max(1, (w-width)//2)
        extra = 4 if self.help and h >= 24 else 0
        ideal_rows = max(6, min(16, max(map(len, self.filtered))+3))
        content_height = min(h, ideal_rows+10+extra)
        top = max(0, (h-content_height)//2)
        bottom = top+content_height-1
        self.put(top, x+1, 'D E W  /  H O M E', 'accent', width-2)
        summary = f'{len(self.cached[0])} saved · {len(self.cached[2])} places'
        if width >= 64:
            self.put(top, x+width-cell_width(summary)-1, summary, 'muted')
        self.put(top+1, x+1, path_fit(self.cwd, width-2), 'muted', width-2)
        search = ('Go to  '+self.prompt) if self.prompt_mode == 'goto' else ('/  '+self.prompt) if self.prompt_mode == 'search' else ('/  '+self.query) if self.query else '/  Search by name or path'
        self.put(top+3, x+1, search, 'accent' if self.prompt_mode else 'muted', width-2)
        panel_y, panel_h = top+5, bottom-top-9-extra
        if panel_h >= 4 and width >= 24:
            if width >= 100:
                first = (width-2)*4//10
                other = (width-first-2)//2
                sizes = [first, other, width-first-other-2]
                px = x
                for section, size in enumerate(sizes):
                    self.draw_panel(section, px, panel_y, size, panel_h)
                    px += size+1
            else:
                tabs = '1 Bookmarks   2 Frequent   3 Recent'
                self.put(top+4, x+1, tabs, 'lavender', width-2)
                self.draw_panel(self.section, x, panel_y, width, panel_h)
        else:
            self.put(top+5, x+1, 'Resize to browse · Esc returns to Yazi', 'muted', width-2)
        detail_y = bottom-4-extra
        selected = self.selected()
        self.put(detail_y, x+1, ('★ ' if selected in self.bookmarks else '→ ')+path_fit(selected, width-4) if selected else 'No directory selected', 'lavender', width-2)
        if self.message:
            self.put(detail_y+1, x+1, self.message, 'accent', width-2)
        if extra:
            for offset, line in enumerate([
                '1–3 panels   Tab / Shift+Tab switch   h/l left/right',
                'j/k move   Home/End first/last   PgUp/PgDn page',
                'b save current   s toggle selected bookmark   r refresh',
                'g directory path   Ctrl+U clear search   Esc clear / back',
            ]):
                self.put(bottom-5+offset, x+1, line, 'muted', width-2)
        hints = 'Enter open   / search   Tab switch   b save   ? help   q quit   Esc back'
        if width < 65:
            hints = 'Enter open  / search  Tab panel  q quit  Esc back'
        self.put(bottom-1, x+1, hints, 'muted', width-2)
        self.screen.refresh()

    def run(self, screen):
        self.screen = screen
        self.color_setup()
        screen.bkgd(' ', self.colors['normal'])
        try:
            curses.curs_set(0)
            curses.set_escdelay(25)
        except curses.error:
            pass
        screen.keypad(True)
        screen.timeout(-1)  # Input driven: no polling, SQL, stats, or redraws while idle.
        while True:
            self.clamp()
            self.draw()
            try:
                key = screen.get_wch()
            except curses.error:
                continue
            if key == curses.KEY_RESIZE:
                continue
            self.message = ''
            if self.prompt_mode:
                if key == '\x1b':
                    self.prompt_mode = None
                    self.query = ''
                    self.update_filter()
                elif key in ('\n', '\r', curses.KEY_ENTER):
                    if self.prompt_mode == 'goto':
                        path = os.path.abspath(os.path.join(self.cwd, os.path.expanduser(self.prompt)))
                        if os.path.isdir(path):
                            return path
                        self.message = 'Directory does not exist'
                        self.prompt_mode = None
                    else:
                        path = self.selected()
                        if path and os.path.isdir(path):
                            return path
                        self.message = 'No match · change the search or press Esc'
                elif key in ('\t', curses.KEY_BTAB):
                    self.section = (self.section+(1 if key == '\t' else -1))%3
                elif key in (curses.KEY_DOWN, curses.KEY_UP):
                    self.indices[self.section] += 1 if key == curses.KEY_DOWN else -1
                elif key == '\x15':
                    self.prompt = ''
                elif key in ('\b', '\x7f', curses.KEY_BACKSPACE):
                    self.prompt = self.prompt[:-1]
                elif isinstance(key, str) and key.isprintable():
                    self.prompt += key
                if self.prompt_mode == 'search':
                    changed = self.query != self.prompt
                    self.query = self.prompt
                    if changed:
                        self.indices = [0, 0, 0]
                        self.update_filter()
                continue
            if key == 'q':
                return '__YAZI_HOME_QUIT__'
            if key == '\x1b':
                if self.query:
                    self.query = ''
                    self.update_filter()
                elif self.help:
                    self.help = False
                else:
                    return None
            elif key in ('\t', 'l', curses.KEY_RIGHT):
                self.section = (self.section+1)%3
            elif key in ('h', curses.KEY_LEFT, curses.KEY_BTAB):
                self.section = (self.section-1)%3
            elif key in ('1', '2', '3'):
                self.section = int(key)-1
            elif key in ('j', curses.KEY_DOWN):
                self.indices[self.section] += 1
            elif key in ('k', curses.KEY_UP):
                self.indices[self.section] -= 1
            elif key in (curses.KEY_NPAGE, '\x04'):
                self.indices[self.section] += self.visible
            elif key in (curses.KEY_PPAGE, '\x15'):
                self.indices[self.section] -= self.visible
            elif key == curses.KEY_HOME:
                self.indices[self.section] = 0
            elif key == curses.KEY_END:
                self.indices[self.section] = len(self.rows(self.section))-1
            elif key in ('\n', '\r', curses.KEY_ENTER):
                selected = self.selected()
                if selected and os.path.isdir(selected):
                    return selected
                self.message = 'Directory unavailable · press r to refresh'
            elif key in ('/', 'g'):
                self.prompt_mode = 'search' if key == '/' else 'goto'
                self.prompt = self.query if key == '/' else ''
            elif key == 'b':
                self.message = self.store.save(self.cwd)
                self.reload()
            elif key == 's' and self.selected():
                self.message = self.store.toggle(self.selected())
                self.reload()
            elif key == 'r':
                self.color_setup()
                self.screen.bkgd(' ', self.colors['normal'])
                self.reload()
                self.message = 'Updated bookmarks and directory history'
            elif key == '?':
                self.help = not self.help


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--record')
    parser.add_argument('--cwd', default=os.getcwd())
    args = parser.parse_args()
    os.umask(0o077)
    store = Store()
    try:
        if args.record is not None:
            store.record(args.record)
            return
        result = curses.wrapper(Dashboard(store, args.cwd).run)
        if result:
            sys.stderr.write(result)
    finally:
        store.db.close()


if __name__ == '__main__':
    main()
