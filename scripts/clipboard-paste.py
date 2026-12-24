"""Restore a cliphist entry before pasting it into the focused window."""

import json
import os
import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryFile
from urllib.parse import unquote, urlsplit


def file_paths(data):
    try:
        lines = data.decode("utf-8").splitlines()
        if lines and lines[0] in ("copy", "cut"):
            lines.pop(0)
        paths = []
        for line in lines:
            if not line or line.startswith("#"):
                continue
            uri = urlsplit(line)
            if uri.scheme != "file" or uri.netloc.lower() not in ("", "localhost") or uri.query or uri.fragment:
                return []
            path = unquote(uri.path, errors="strict")
            if not path.startswith("/") or "\0" in path:
                return []
            paths.append(Path(path))
        return paths
    except ValueError:
        return []


def file_info(entry_id):
    data = subprocess.check_output(["cliphist", "decode", entry_id])
    files = []
    for path in file_paths(data):
        image = ""
        if path.suffix.lower() in (".png", ".jpg", ".jpeg", ".webp", ".bmp", ".gif", ".tiff"):
            try:
                if path.is_file():
                    image = path.as_uri()
            except OSError:
                pass
        files.append({"name": path.name or "/", "path": str(path), "image": image})
    print(json.dumps(files))


def paste():
    # Decode before replacing the clipboard. Entries can expire or contain binary data.
    with TemporaryFile() as data:
        subprocess.run(["cliphist", "decode", sys.argv[1]], stdout=data, check=True)
        data.seek(0)
        paths = file_paths(data.read()) if "--file" in sys.argv[2:] else []
        if paths:
            uris = "\r\n".join(path.as_uri() for path in paths) + "\r\n"
            subprocess.run(["wl-copy", "--type", "text/uri-list"], input=uris.encode(), check=True)
        else:
            data.seek(0)
            subprocess.run(["wl-copy"], stdin=data, check=True)

    if os.getenv("NIRI_SOCKET"):
        window = json.loads(subprocess.check_output(["niri", "msg", "-j", "focused-window"]))
        if not window:
            return
        if window.get("app_id") == "kitty" and window.get("pid"):
            socket = f"unix:{os.environ['XDG_RUNTIME_DIR']}/kitty-{window['pid']}"
            subprocess.run(["kitten", "@", "--to", socket, "action", "paste_from_clipboard"], check=True)
            return
    elif os.getenv("HYPRLAND_INSTANCE_SIGNATURE"):
        subprocess.run([os.path.expanduser("~/bin/wtype-paste")], check=True)
        return
    subprocess.run(["wtype", "-M", "ctrl", "-k", "v", "-m", "ctrl"], check=True)


if __name__ == "__main__":
    if "--file-info" in sys.argv[2:]:
        file_info(sys.argv[1])
    else:
        paste()
