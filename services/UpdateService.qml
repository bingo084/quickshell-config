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
            "7zip": "https://www.7-zip.org/history.txt",
            "android-tools": "https://developer.android.com/tools/releases/platform-tools",
            "archlinuxcn-keyring": "https://github.com/archlinuxcn/repo/commits",
            "capnproto": "https://capnproto.org/news/",
            "cheese-tiger": "https://github.com/viui798/viui-tiger-sentense/releases",
            "chezmoi": "https://github.com/twpayne/chezmoi/releases",
            "clapper": "https://github.com/Rafostar/clapper/releases",
            "coreutils-full": "https://github.com/coreutils/coreutils/blob/master/NEWS",
            "curl": "https://curl.se/changes.html",
            "dav1d": "https://code.videolan.org/videolan/dav1d/-/blob/master/NEWS",
            "dbus-broker": "https://github.com/bus1/dbus-broker/releases",
            "dconf": "https://github.com/GNOME/dconf/blob/main/NEWS",
            "enchant": "https://github.com/rrthomas/enchant/blob/main/NEWS",
            "fcitx5-configtool": "https://github.com/fcitx/fcitx5-configtool/tags",
            "fcitx5-gtk": "https://github.com/fcitx/fcitx5-gtk/tags",
            "fcitx5-qt": "https://github.com/fcitx/fcitx5-qt/tags",
            "fcitx5-rime": "https://github.com/fcitx/fcitx5-rime/tags",
            "firefox": "https://www.firefox.com/en-US/releases/",
            "firefox-i18n-zh-cn": "https://www.firefox.com/en-US/releases/",
            "fish": "https://fishshell.com/docs/current/relnotes.html",
            "fontconfig": "https://gitlab.freedesktop.org/fontconfig/fontconfig/-/releases",
            "git": "https://github.com/git/git/tree/master/Documentation/RelNotes",
            "git-delta": "https://github.com/dandavison/delta/releases",
            "glibc": "https://github.com/bminor/glibc/blob/master/NEWS",
            "glibc-locales": "https://github.com/bminor/glibc/blob/master/NEWS",
            "gnome-keyring": "https://github.com/GNOME/gnome-keyring/blob/main/NEWS",
            "go": "https://go.dev/doc/devel/release",
            "google-chrome": "https://chromereleases.googleblog.com/search/label/Stable%20updates",
            "gst-thumbnailers": "https://github.com/GNOME/gst-thumbnailers/blob/main/NEWS",
            "gvfs": "https://github.com/GNOME/gvfs/blob/master/NEWS",
            "gvfs-mtp": "https://github.com/GNOME/gvfs/blob/master/NEWS",
            "hugo": "https://github.com/gohugoio/hugo/releases",
            "imagemagick": "https://github.com/ImageMagick/ImageMagick/releases",
            "jq": "https://github.com/jqlang/jq/releases",
            "kitty": "https://sw.kovidgoyal.net/kitty/changelog/",
            "librist": "https://code.videolan.org/rist/librist/-/tags",
            "linux-firmware": "https://gitlab.com/kernel-firmware/linux-firmware/-/tags",
            "mactahoe-icon-theme": "https://github.com/vinceliuice/MacTahoe-icon-theme/releases",
            "mark-shot": "https://github.com/jswysnemc/mark-shot/releases",
            "mission-center": "https://gitlab.com/mission-center-devs/mission-center/-/releases",
            "nautilus": "https://github.com/GNOME/nautilus/blob/main/NEWS",
            "neovim": "https://github.com/neovim/neovim/releases",
            "network-manager-applet": "https://github.com/GNOME/network-manager-applet/blob/main/NEWS",
            "networkmanager": "https://gitlab.freedesktop.org/NetworkManager/NetworkManager/-/blob/main/NEWS",
            "npm": "https://github.com/npm/cli/releases",
            "nvidia-open-dkms": "https://github.com/NVIDIA/open-gpu-kernel-modules/releases",
            "nvidia-settings": "https://github.com/NVIDIA/nvidia-settings/tags",
            "openssh": "https://www.openssh.com/releasenotes.html",
            "pacman": "https://gitlab.archlinux.org/pacman/pacman/-/tags",
            "pavucontrol": "https://www.freedesktop.org/software/pulseaudio/pavucontrol/#news",
            "polkit-kde-agent": "https://invent.kde.org/plasma/polkit-kde-agent-1/-/tags",
            "polkit-kde-agent-1": "https://invent.kde.org/plasma/polkit-kde-agent-1/-/tags",
            "power-profiles-daemon": "https://gitlab.freedesktop.org/upower/power-profiles-daemon/-/releases",
            "python": "https://docs.python.org/3/whatsnew/changelog.html",
            "python-gobject": "https://github.com/GNOME/pygobject/blob/main/NEWS",
            "python-jaraco.collections": "https://github.com/jaraco/jaraco.collections/blob/main/NEWS.rst",
            "python-jaraco.functools": "https://github.com/jaraco/jaraco.functools/blob/main/NEWS.rst",
            "qml-niri": "https://github.com/imiric/qml-niri/releases",
            "qq": "https://im.qq.com/linuxqq/index.shtml",
            "quickshell": "https://git.outfoxxed.me/quickshell/quickshell/releases",
            "rbw": "https://git.tozt.net/rbw/tree/CHANGELOG.md",
            "rust": "https://github.com/rust-lang/rust/releases",
            "seahorse": "https://github.com/GNOME/seahorse/blob/main/NEWS",
            "seatd": "https://git.sr.ht/~kennylevinsen/seatd/refs",
            "starship": "https://github.com/starship/starship/releases",
            "strace": "https://github.com/strace/strace/releases",
            "sudo": "https://www.sudo.ws/releases/stable/",
            "systemd": "https://github.com/systemd/systemd/releases",
            "telegram-desktop": "https://desktop.telegram.org/changelog",
            "typst": "https://typst.app/docs/changelog/",
            "udiskie": "https://github.com/coldfix/udiskie/blob/master/CHANGES.rst",
            "virt-manager": "https://github.com/virt-manager/virt-manager/releases",
            "wireplumber": "https://gitlab.freedesktop.org/pipewire/wireplumber/-/releases",
            "xdg-desktop-portal": "https://github.com/flatpak/xdg-desktop-portal/releases",
            "xdg-desktop-portal-gnome": "https://github.com/GNOME/xdg-desktop-portal-gnome/blob/main/NEWS",
            "xorg-server": "https://gitlab.freedesktop.org/xorg/xserver/-/tags",
            "xorg-server-common": "https://gitlab.freedesktop.org/xorg/xserver/-/tags",
            "xremap-wlroots-bin": "https://github.com/xremap/xremap/releases",
            "zsh": "https://github.com/zsh-users/zsh/blob/master/NEWS"
        })
    // Split packages from the same project share the upstream release notes.
    readonly property var projectLinks: ({
            "gstreamer.freedesktop.org": "https://gstreamer.freedesktop.org/releases/",
            "pipewire.org": "https://gitlab.freedesktop.org/pipewire/pipewire/-/releases",
            "www.mesa3d.org": "https://docs.mesa3d.org/relnotes.html",
            "www.qemu.org": "https://www.qemu.org/blog/",
            "www.qt.io": "https://www.qt.io/blog/tag/releases"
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

    function link(pkg): string {
        const name = pkg.name;
        // Codex's packaged CHANGELOG redirects readers to GitHub Releases.
        if (name !== "codex" && /^https?:\/\//.test(pkg.changelog))
            return pkg.changelog;
        if (root.nixos && name === "linux")
            return "https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git/refs/tags";
        if (root.links[name])
            return root.links[name];
        const website = root.nixos ? pkg.homepage : root.backend.websites[name];
        if (!website || !/^https?:\/\//.test(website))
            return "";
        const host = website.split("/")[2];
        if (root.projectLinks[host])
            return root.projectLinks[host];
        if (website.startsWith("https://github.com/NixOS/nixpkgs/tree/"))
            return website.replace("/tree/", "/commits/");
        const repo = website.match(/^https?:\/\/(github\.com|codeberg\.org)\/([^/]+)\/([^/?#]+)\/?$/);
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
