pragma Singleton

import QtCore
import QtQml
import Quickshell

Singleton {
    id: root
    // Resolve bundled icons before Qt searches the system theme on the first frame.
    readonly property var bundled: new Set([
        "network-receive-symbolic",
        "network-transmit-symbolic",
        "network-transmit-receive-symbolic",
        "openai",
        "power-balanced-symbolic",
        "power-performance-symbolic",
        "power-saver-symbolic",
        "qr-code"
    ])

    function resolve(name: string, source = "", theme = ""): var {
        source = source.toString();
        if (source) {
            const prefix = "image://icon/";
            name = source.startsWith(prefix) ? source.substring(prefix.length).split("?")[0] : "";
        }
        if (theme && name) {
            const file = themeFile(name, theme);
            if (file)
                return {
                    name: "",
                    source: file
                };
        }
        if (name === "input-keyboard-symbolic")
            name = "on-screen-keyboard-symbolic";
        else if (name === "input-gaming-symbolic")
            name = "gamepad-symbolic";
        if (root.bundled.has(name) || /^qweather\/\d+(-fill)?$/.test(name))
            return { name: "", source: "file://" + Quickshell.shellPath("assets/" + name + ".svg") };
        return {
            name: name,
            source: source
        };
    }

    function themeFile(name: string, theme: string): string {
        if (name.startsWith("/"))
            return "file://" + name;
        const extensions = /\.(svg|png|xpm)$/i.test(name) ? [""] : [".svg", ".png", ".xpm"];
        for (const size of ["scalable", "symbolic", "48x48", "32x32", "24x24", "22x22", "16x16", "64x64", "128x128", "256x256", "512x512"]) {
            for (const extension of extensions) {
                const file = StandardPaths.locate(StandardPaths.GenericDataLocation, "icons/" + theme + "/" + size + "/apps/" + name + extension).toString();
                if (file)
                    return file;
            }
        }
        return "";
    }
}
