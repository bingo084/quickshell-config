"""Restore a cliphist entry before pasting it into the focused window."""

import json
import os
import subprocess
import sys
from tempfile import TemporaryFile


def paste():
    # Decode before replacing the clipboard. Entries can expire or contain binary data.
    with TemporaryFile() as data:
        subprocess.run(["cliphist", "decode", sys.argv[1]], stdout=data, check=True)
        data.seek(0)
        subprocess.run(["wl-copy"], stdin=data, check=True)

    if os.getenv("NIRI_SOCKET"):
        window = json.loads(subprocess.check_output(["niri", "msg", "-j", "focused-window"]))
        if not window:
            return
        if window.get("app_id") == "kitty" and window.get("pid"):
            subprocess.run(["kitten", "@", "--to", f"unix:@mykitty-{window['pid']}", "action", "paste_from_clipboard"], check=True)
            return
    elif os.getenv("HYPRLAND_INSTANCE_SIGNATURE"):
        subprocess.run([os.path.expanduser("~/bin/wtype-paste")], check=True)
        return
    subprocess.run(["wtype", "-M", "ctrl", "-k", "v", "-m", "ctrl"], check=True)


if __name__ == "__main__":
    paste()
