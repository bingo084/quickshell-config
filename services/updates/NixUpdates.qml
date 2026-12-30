pragma Singleton

import Quickshell
import Quickshell.Io
import qs.services

Singleton {
    id: root
    signal changed
    readonly property var repositories: ({
            "nixpkgs": "NixOS/nixpkgs",
            "home-manager": "nix-community/home-manager",
            "nix-packages": "bingo084/nix-packages"
        })
    // Activation can restart quickshell.service while update is still writing the lock.
    readonly property var installCommand: ["systemd-run", "--user", "--collect", "--expand-environment=no", "--wait", "--quiet", "kitty", "--title", "System update", "bash", "-c", "update; status=$?; printf '\\nPress Enter to close...'; read -r; exit $status"]
    readonly property string staleMessage: "Update check failed. Showing the last successful result."
    property var inputs: []
    property var groups: []
    property var updatedAt
    property string error

    FileView {
        path: Quickshell.env("HOME") + "/Projects/nixos/flake.lock"
        watchChanges: true
        onFileChanged: {
            reload();
            root.changed();
        }
    }

    function refresh() {
        return CommandService.run(["check-updates"]).then(result => {
            const data = JSON.parse(result.stdout);
            const {
                current,
                candidate,
                changes,
                checkedAt,
                stale
            } = data;
            if (!current?.nixpkgs || !candidate?.nixpkgs || !Array.isArray(changes) || !Number.isFinite(checkedAt) || typeof stale !== "boolean")
                throw new Error("Invalid check-updates result");
            const names = Object.keys(Object.assign({}, current, candidate));
            const inputs = names.filter(name => current[name] !== candidate[name]).map(name => {
                const repo = repositories[name];
                if (repo && current[name] && candidate[name])
                    return name + " https://github.com/" + repo + "/compare/" + current[name] + "..." + candidate[name];
                return name + " " + (current[name] ?? "—") + " → " + (candidate[name] ?? "—");
            });
            const packages = changes.map(pkg => ({
                        name: pkg.name,
                        homepage: pkg.homepage,
                        changelog: pkg.changelog,
                        oldVersion: pkg.old.join(", ") || "—",
                        newVersion: pkg.new.join(", ") || "—"
                    }));
            root.inputs = inputs;
            root.groups = [packages];
            root.updatedAt = new Date(checkedAt * 1000);
            root.error = stale ? root.staleMessage : "";
        }).catch(error => {
            root.error = root.updatedAt ? root.staleMessage : "Could not check for NixOS updates.";
            console.warn(error.message);
        });
    }

    function summaryPrompt(packages): string {
        return [
            "Research these pending NixOS unstable updates. Summarize them concisely in Simplified Chinese.",
            "Use the flake revision ranges and package versions below. Check the NixOS Discourse thread Breaking changes announcement for unstable, NixOS and Nixpkgs release notes, Home Manager news and upstream changes. Include only relevant notices within these ranges.",
            "Lead with required actions and breaking changes, then security and important bug fixes, visible changes, and a brief roundup of routine updates. State when to act and which configuration options determine applicability.",
            "Group related packages by upstream project. Skip empty sections and generic advice. Cite primary sources for significant findings. Flag unverified ranges and avoid inferring enabled services from this partial package list.",
            "Flake comparisons",
            ...root.inputs,
            "Top-level package changes",
            ...packages.map(row => row.name + " " + row.oldVersion + " → " + row.newVersion)
        ].join("\n");
    }
}
