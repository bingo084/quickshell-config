pragma ComponentBehavior: Bound
pragma Singleton

import QtQuick
import Quickshell
import qs.components
import qs.services.updates

Singleton {
    id: root
    readonly property var importantPackages: ["linux", "nvidia-open-dkms", "mesa", "niri", "quickshell"]
    readonly property var links: ({
            "atuin": "https://github.com/atuinsh/atuin/releases",
            "chezmoi": "https://github.com/twpayne/chezmoi/releases",
            "firefox": "https://www.firefox.com/en-US/releases/",
            "fish": "https://fishshell.com/docs/current/relnotes.html",
            "google-chrome": "https://chromereleases.googleblog.com/search/label/Stable%20updates",
            "kitty": "https://sw.kovidgoyal.net/kitty/changelog/",
            "lazygit": "https://github.com/jesseduffield/lazygit/releases",
            "neovim": "https://github.com/neovim/neovim/releases",
            "quickshell": "https://github.com/quickshell-mirror/quickshell/releases",
            "quickshell-git": "https://github.com/quickshell-mirror/quickshell/commits",
            "rbw": "https://git.tozt.net/rbw/tree/CHANGELOG.md",
            "sing-box": "https://sing-box.sagernet.org/changelog/",
            "starship": "https://github.com/starship/starship/releases",
            "telegram-desktop": "https://desktop.telegram.org/changelog",
            "xremap-wlroots-bin": "https://github.com/xremap/xremap/releases",
            "zsh": "https://github.com/zsh-users/zsh/blob/master/NEWS"
        })
    readonly property bool nixos: OsInfoService.get("ID") === "nixos"
    readonly property var backend: nixos ? NixUpdates : ArchUpdates
    readonly property var packages: backend.groups.reduce((rows, group) => rows.concat(sortedPackages(group)), [])
    readonly property bool hasUpdates: count > 0 || (nixos && backend.inputs.length > 0)
    readonly property var news: nixos ? [] : backend.news
    readonly property var updatedAt: backend.updatedAt
    readonly property string error: backend.error
    readonly property int count: packages.length
    property bool checking
    readonly property bool installerOpen: installer.running
    property bool pending

    Component.onCompleted: refresh()

    function refresh() {
        if (checking)
            return;
        checking = true;
        pending = false;
        refreshDelay.stop();
        return backend.refresh(links).catch(error => {
            console.warn("Updates refresh failed:", error.message);
        }).then(() => {
            root.checking = false;
            if (root.pending && !refreshDelay.running)
                refreshDelay.start();
        });
    }

    function install() {
        if (!installerOpen)
            installer.running = true;
    }

    function summaryPrompt(): string {
        return backend.summaryPrompt(packages);
    }

    function link(name: string): string {
        const url = root.links[name];
        if (url)
            return url;
        const website = root.backend.websites[name];
        if (!website)
            return "";
        const repo = website.match(/^https?:\/\/(github\.com|codeberg\.org)\/([^/]+)\/([^/?#]+)/);
        if (!repo || repo[1] === "codeberg.org" && name.endsWith("-git"))
            return website;
        const path = name.endsWith("-git") ? "commits" : "releases";
        return "https://" + repo[1] + "/" + repo[2] + "/" + repo[3].replace(/\.git$/, "") + "/" + path;
    }

    function sortedPackages(packages: var): var {
        const priority = name => {
            const index = root.importantPackages.indexOf(name);
            return index === -1 ? root.importantPackages.length : index;
        };
        return packages.map(pkg => Object.assign({}, pkg, {
                level: updateLevel(pkg.oldVersion, pkg.newVersion),
                important: root.importantPackages.includes(pkg.name)
            })).sort((a, b) => priority(a.name) - priority(b.name) || a.name.localeCompare(b.name));
    }

    function updateLevel(oldVersion: string, newVersion: string): string {
        const versions = [oldVersion, newVersion].map(version => version.match(/^(?:\d+:)?v?(\d{1,4})(?:[._](\d+))?(?=$|[._+~-]|alpha|beta|rc)/i));
        if (versions.some(version => version === null))
            return "normal";
        const [previous, next] = versions.map(version => [Number(version[1]), Number(version[2] || 0)]);
        if (next[0] > previous[0])
            return "major";
        if (next[0] === previous[0] && next[1] > previous[1])
            return "minor";
        return "normal";
    }

    Connections {
        target: root.backend
        function onChanged() {
            root.pending = true;
            refreshDelay.restart();
        }
    }

    Connections {
        target: SessionService

        function onResumed() {
            root.refresh();
        }
    }

    Connections {
        target: NetworkService

        function onReady() {
            root.refresh();
        }
    }

    Process {
        id: installer
        command: root.backend.installCommand
    }

    Timer {
        id: refreshDelay
        interval: 1000
        onTriggered: root.refresh()
    }

    Timer {
        interval: 3600000
        running: true
        repeat: true
        onTriggered: root.refresh()
    }
}
