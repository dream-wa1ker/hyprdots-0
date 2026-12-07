# xxd binary preview

Local Yazi 26.9.1 previewer using the installed `xxd` command. Unknown binary files fall back to this preview; standard text/code, JSON, PDF, archive and media rules keep their normal previewers.

Reads only the visible byte range using `xxd -s` and `-l`. Uses 16, 8, 4 or 1 bytes per line according to available pane width. Normal preview scrolling (`J` / `K`) seeks through bytes without reading the whole file.

Configured by the wildcard in `plugin.append_previewers` in `yazi.toml`. No external plugin package or extra dependency install is needed.
