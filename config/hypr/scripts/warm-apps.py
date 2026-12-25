#!/usr/bin/env python3
"""Read the dock's applications into memory shortly after login.

The first launch of an app is slow because its files come from the disk; the
second is not, because Linux keeps them in memory. This does that first reading
ahead of time. Nothing is started and nothing is reserved: the memory is the
ordinary file cache, which the system takes back the moment it is needed.

Off switch: Settings > Desktop > Dock, or dock.preload in settings.json.
"""
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or f"{HOME}/.local/state", "hyprveil")
SKIP = re.compile(r"/(doc|man|info|help|locale|licenses|gtk-doc|include|src)/|\.(pak\.info|debug|a|h)$")
MB = 1024 * 1024


def available():
    with open("/proc/meminfo") as f:
        return next(int(line.split()[1]) * 1024 for line in f if line.startswith("MemAvailable"))


def run(*command):
    try:
        return subprocess.run(command, capture_output=True, text=True, timeout=20).stdout
    except (OSError, subprocess.SubprocessError):
        return ""


def load(name, fallback):
    try:
        with open(os.path.join(STATE, name)) as f:
            return json.load(f)
    except (OSError, ValueError):
        return fallback


def desktop_file(name):
    data = os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share"
    for base in [f"{HOME}/.local/share", *data.split(":"),
                 f"{HOME}/.local/share/flatpak/exports/share", "/var/lib/flatpak/exports/share"]:
        path = os.path.join(base, "applications", name)
        if os.path.isfile(path):
            return path
    return None


def program(path):
    """The word that is the program in Exec=, or a Flatpak id."""
    with open(path, errors="replace") as f:
        line = next((l for l in f if l.startswith("Exec=")), "")
    try:
        words = shlex.split(line[5:].strip())
    except ValueError:
        return None
    while words and (os.path.basename(words[0]) == "env" or re.match(r"^\w+=", words[0])):
        words.pop(0)
    if not words:
        return None
    if os.path.basename(words[0]) == "flatpak":
        return next((w for w in words[1:] if w.count(".") >= 2 and not w.startswith("-")), None)
    return words[0]


def walk(folder):
    return [os.path.join(d, n) for d, _, names in os.walk(folder) for n in names]


def files_of(name):
    for base in ("/var/lib/flatpak/app", f"{HOME}/.local/share/flatpak/app"):
        folder = f"{base}/{name}/current/active/files"
        if os.path.isdir(folder):
            return walk(os.path.realpath(folder))
    binary = shutil.which(name)
    if not binary:
        return []
    binary = os.path.realpath(binary)
    package = run("rpm", "-qf", "--qf", "%{NAME}\n", binary).split("\n")[0]
    found = [binary]
    if re.fullmatch(r"[\w.+-]+", package):
        found += run("rpm", "-ql", package).splitlines()
    return found


def is_elf(path):
    try:
        with open(path, "rb") as f:
            return f.read(4) == b"\x7fELF"
    except OSError:
        return False


def libraries(files):
    programs = [f for f in files if os.access(f, os.X_OK) and ".so" not in os.path.basename(f) and is_elf(f)]
    found = []
    for path in sorted(programs, key=os.path.getsize, reverse=True)[:2]:
        found += re.findall(r"(/\S+) \(0x", run("ldd", path))
    return found


def main():
    if load("settings.json", {}).get("dock", {}).get("preload") is False:
        return
    # A quarter of what is free, and nothing at all on a machine short of it.
    room = available()
    if room < 1500 * MB:
        return
    budget = min(room // 4, 2000 * MB)
    started, seen, total = time.monotonic(), set(), 0
    for pin in load("dock-pins.json", []):
        path = desktop_file(pin.get("desktop_id", ""))
        name = program(path) if path else None
        if not name:
            continue
        files = [f for f in files_of(name) if os.path.isfile(f) and not SKIP.search(f)]
        before = total
        for item in files + libraries(files):
            item = os.path.realpath(item)
            try:
                size = os.path.getsize(item)
                if item in seen or total + size > budget:
                    continue
                seen.add(item)
                with open(item, "rb", buffering=0) as f:
                    while f.read(MB):
                        pass
                total += size
            except OSError:
                continue
        print(f"{name}: {(total - before) // MB} MB")
    print(f"{len(seen)} files, {total // MB} MB in {time.monotonic() - started:.1f} s")


if __name__ == "__main__":
    sys.exit(main())
