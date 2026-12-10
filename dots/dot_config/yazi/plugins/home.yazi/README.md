# DEW / Home

A personal Yazi home dashboard, built for Yazi 26.9.1. A Lua plugin hands the terminal to a Python curses interface, then returns the chosen directory to Yazi. Uses only Python's standard library; no additional packages.

## Use

Opens at startup only when Yazi is launched without an explicit path. `yazi /some/path`, `yazi .`, file arguments, and multiple paths open directly in the file browser. Press `g H` from Yazi to reopen it. `Esc` returns to browsing without changing directory; `q` quits Yazi itself. While typing a search or path, `q` remains a normal text character.

- `1`, `2`, `3`: bookmarks, frequent directories, recent directories.
- `Tab`, `h`, `l`, or left/right arrows: switch panel.
- `j`/`k` or up/down arrows: select; `Enter`: jump.
- `/`: filter paths and labels; Enter opens the selected match immediately; Esc clears the search. Search accepts abbreviated names and multiple words. Use arrows or Tab to choose a result while typing.
- `g`: type an absolute, relative, or `~/` directory path.
- `b`: save the current Yazi directory as a bookmark (safe to press again).
- `s`: toggle the highlighted directory as a bookmark.
- `r`: refresh; missing directories are hidden.
- `Home`/`End`: first/last directory; `PgUp`/`PgDn` or `Ctrl+U`/`Ctrl+D`: page.
- `?`: expand/collapse key hints.

Wide terminals show three compact panels, with more space for bookmarks and a path detail below the list. The interface redraws only on input or resize; data is loaded on opening, refresh, or bookmark edits. Press `r` to see visits from another instance. Wide terminals show three panels. Narrow terminals show the active panel; all panels remain accessible. Colors are read from the current generated Noctalia flavor on open and on `r` refresh. The dashboard temporarily occupies the terminal; Yatline and border plugins return on exit.

## Data

Local SQLite database: `${XDG_STATE_HOME:-~/.local/state}/yazi/home/history.sqlite3`.
Bookmarks persist across restarts. Defaults include Home, Workspace, Projects, Downloads, Documents, Notes, and Config when those folders exist. You can remove them with `s`.

Visits are recorded only for local directories entered in Yazi after installation. Frequent ranks by visit count, with recency breaking ties. Recent shows each directory once, latest first. History retains the 1,000 most recently visited directories. It does not read shell history or send data over the network. Multiple instances use SQLite transactions.

Set `require("home"):setup { startup = false }` in `init.lua` to disable opening on launch while retaining tracking and the shortcut. Remove that setup call and the `g H` binding to disable the plugin. The database remains until you remove it.

## Checks

Run `python3 -B test_home.py` for data checks, or `python3 -B test_home.py --integration` for isolated terminal checks (requires Yazi). Tests use temporary state, not your saved bookmarks.
