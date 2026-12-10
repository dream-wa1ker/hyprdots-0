#!/usr/bin/env python3
"""Staging and file recovery for install.sh; never runs package or service commands."""
import json
import os
from pathlib import Path
import re
import shutil
import stat
import sys
import tempfile
import tomllib

def write(path, content, mode=0o644):
    path = Path(path); path.parent.mkdir(parents=True, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix=".hyprdots-", dir=path.parent)
    try:
        with os.fdopen(fd, "wb") as file:
            file.write(content); file.flush(); os.fsync(file.fileno())
        os.chmod(temporary, mode)
        os.replace(temporary, path)
    finally:
        if os.path.lexists(temporary): os.unlink(temporary)

def copy_file(source, target):
    try: os.link(source, target)
    except OSError: shutil.copy2(source, target)
    return target

def prepare(root, profile, stage):
    root, stage = Path(root), Path(stage)
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*", profile):
        raise ValueError("invalid profile name")
    home = str(Path.home())
    if not re.fullmatch(r"/[A-Za-z0-9_ ./-]+", home):
        raise ValueError("HOME contains characters unsupported by the saved Lua/TOML paths")
    for name in ("dots", "profiles"):
        shutil.copytree(root / name, stage / name, copy_function=copy_file, symlinks=True)
    # Replacement is atomic: never modify the original through a staging hardlink.
    for tree in (stage / "dots", stage / "profiles"):
        for path in tree.rglob("*"):
            if not path.is_file() or path.is_symlink(): continue
            try: old = path.read_text()
            except UnicodeError: continue
            new = old.replace("/home/rev/", home + "/")
            if new != old: write(path, new.encode(), stat.S_IMODE(path.stat().st_mode))
    saved = stage / "profiles" / profile / "noctalia/settings.toml"
    document = tomllib.loads(saved.read_text())
    if not document.get("theme") or not document.get("plugins"):
        raise ValueError("profile must contain theme and plugin settings")
    state = stage / "dots/dot_local/state"
    noctalia = state / "private_noctalia" if (state / "private_noctalia").exists() else state / "noctalia"
    write(noctalia / "settings.toml", saved.read_bytes())
    write(stage / "profiles/.current", (profile + "\n").encode())
    for path in (stage / "dots").rglob("*.toml"):
        if path.is_file(): tomllib.loads(path.read_text())
    changed = []
    for tree in ("dots", "profiles"):
        for path in (stage / tree).rglob("*"):
            if not path.is_file() or path.is_symlink(): continue
            relative = path.relative_to(stage)
            original = root / relative
            if not original.is_file() or original.read_bytes() != path.read_bytes():
                changed.append(str(relative))
    write(stage / "changes.json", json.dumps(changed).encode(), 0o600)

def source_paths(root, stage):
    for relative in json.loads((Path(stage) / "changes.json").read_text()):
        sys.stdout.buffer.write(os.fsencode(Path(root) / relative) + b"\0")

def commit(root, stage):
    root, stage = Path(root), Path(stage)
    for relative in json.loads((stage / "changes.json").read_text()):
        source = stage / relative
        write(root / relative, source.read_bytes(), stat.S_IMODE(source.stat().st_mode))

def checked(home, value):
    path = Path(os.path.abspath(value))
    if path == home or not path.is_relative_to(home):
        raise ValueError("backup target outside the user's home: " + str(path))
    # A leaf symlink is saved as a link; never read/write through an external parent.
    if not path.parent.resolve().is_relative_to(home.resolve()):
        raise ValueError("backup target has an external symlink parent: " + str(path))
    return path

def backup(home, destination, listing):
    home, directory = Path(home), Path(destination)
    directory.mkdir(mode=0o700)
    records = []
    for value in dict.fromkeys(os.fsdecode(p) for p in Path(listing).read_bytes().split(b"\0") if p):
        path = checked(home, value)
        item = {"path": str(path.relative_to(home)), "kind": "absent"}
        if path.is_symlink(): item.update(kind="symlink", target=os.readlink(path))
        elif path.is_dir(): item.update(kind="dir", mode=stat.S_IMODE(path.stat().st_mode))
        elif path.is_file():
            item.update(kind="file", copy=str(len(records)))
            shutil.copy2(path, directory / item["copy"])
        elif path.exists(): raise ValueError("cannot back up special file: " + str(path))
        records.append(item)
    write(directory / "manifest.json", json.dumps(records).encode(), 0o600)

def restore(home, destination):
    home, directory = Path(home), Path(destination)
    records = json.loads((directory / "manifest.json").read_text())
    # Remove only newly deployed files/links and empty directories; never recurse.
    for item in sorted(records, key=lambda x: x["path"].count("/"), reverse=True):
        if item["kind"] != "absent": continue
        path = checked(home, home / item["path"])
        if path.is_symlink() or path.is_file(): path.unlink()
        elif path.is_dir():
            try: path.rmdir()
            except OSError: pass
    for item in sorted(records, key=lambda x: x["path"].count("/")):
        if item["kind"] == "absent": continue
        path = checked(home, home / item["path"])
        if item["kind"] == "dir":
            if path.is_symlink(): path.unlink()
            path.mkdir(parents=True, exist_ok=True)
        elif item["kind"] == "symlink":
            if path.is_symlink() or path.is_file(): path.unlink()
            elif path.is_dir(): path.rmdir()
            path.parent.mkdir(parents=True, exist_ok=True); path.symlink_to(item["target"])
        else:
            if path.is_symlink(): path.unlink()
            elif path.is_dir(): path.rmdir()
            source = directory / item["copy"]
            write(path, source.read_bytes(), stat.S_IMODE(source.stat().st_mode))
            shutil.copystat(source, path)
    for item in reversed(records):
        if item["kind"] == "dir": os.chmod(home / item["path"], item["mode"])

def set_source(config, source):
    path = Path(config); text = path.read_text() if path.exists() else ""
    tomllib.loads(text)
    # sourceDir belongs to the root table. Preserve every unrelated option/section.
    first = re.search(r"(?m)^\s*\[", text)
    split = first.start() if first else len(text)
    head, tail = text[:split], text[split:]
    line = "sourceDir = " + json.dumps(str(Path(source))) + "\n"
    head, count = re.subn(r"(?m)^[ \t]*(?:sourceDir|\"sourceDir\"|'sourceDir')\s*=.*(?:\n|$)", lambda _: line, head)
    if not count: head = line + head
    result = head + tail; tomllib.loads(result)
    write(path, result.encode(), stat.S_IMODE(path.stat().st_mode) if path.exists() else 0o600)

def plugins(profile):
    values = tomllib.loads(Path(profile).read_text()).get("plugins", {}).get("enabled", [])
    if not isinstance(values, list) or not values: raise ValueError("profile has no enabled plugins")
    for value in dict.fromkeys(values):
        if not re.fullmatch(r"[A-Za-z0-9_-]+/[A-Za-z0-9_-]+", value): raise ValueError("invalid plugin ID")
        print(value)

if __name__ == "__main__":
    commands = {"prepare": prepare, "source-paths": source_paths, "commit": commit,
                "backup": backup, "restore": restore, "set-source": set_source, "plugins": plugins}
    try:
        operation, *arguments = sys.argv[1:]
        commands[operation](*arguments)
    except (OSError, ValueError, KeyError, TypeError) as error:
        print("install-support: " + str(error), file=sys.stderr); sys.exit(1)
