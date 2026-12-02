"""Resolve a remote cover in Quickshell's size-limited artwork cache."""

import fcntl
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time

import gi

gi.require_version("GdkPixbuf", "2.0")
from gi.repository import GdkPixbuf, GLib


CACHE_BYTES = 64 * 1024 * 1024
CACHE_KEY = re.compile(r"[0-9a-f]{32}")


def readable_image(path):
    if not path.is_file() or not path.stat().st_size:
        return False
    try:
        GdkPixbuf.Pixbuf.new_from_file_at_scale(str(path), 1, 1, True)
        return True
    except GLib.Error:
        return False


def trim(directory, keep, started):
    entries = []
    for path in directory.iterdir():
        if CACHE_KEY.fullmatch(path.name):
            stat = path.stat()
            entries.append((stat.st_mtime_ns, path, stat.st_size))
        elif path.name.startswith(".cover-"):
            try:
                if started - path.stat().st_mtime_ns > 3600 * 10**9:
                    path.unlink()
            except FileNotFoundError:
                pass

    total = sum(size for _, _, size in entries)
    for modified, path, size in sorted(entries):
        if total <= CACHE_BYTES:
            break
        if path.name not in keep and modified < started:
            path.unlink(missing_ok=True)
            total -= size


def resolve(url, file, displayed):
    started = time.time_ns()
    file.parent.mkdir(parents=True, exist_ok=True)
    with (file.parent / ".lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if readable_image(file):
            os.utime(file)
        else:
            with tempfile.NamedTemporaryFile(dir=file.parent, prefix=".cover-", delete=False) as download:
                pending = Path(download.name)
            try:
                fcntl.flock(lock, fcntl.LOCK_UN)
                subprocess.run([
                    "curl", "--fail", "--location", "--silent", "--show-error",
                    "--proto", "=http,https", "--max-time", "15", "--max-filesize", str(CACHE_BYTES),
                    "--output", str(pending), "--", url,
                ], check=True)
                if not readable_image(pending):
                    raise ValueError("Downloaded cover is not a readable image")
                fcntl.flock(lock, fcntl.LOCK_EX)
                pending.replace(file)
            finally:
                pending.unlink(missing_ok=True)
        trim(file.parent, {file.name, displayed}, started)


if __name__ == "__main__":
    try:
        resolve(sys.argv[1], Path(sys.argv[2]), sys.argv[3])
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
