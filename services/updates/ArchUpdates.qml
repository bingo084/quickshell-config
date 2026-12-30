pragma ComponentBehavior: Bound
pragma Singleton

import QtQml.Models
import QtQml.XmlListModel
import QtQuick
import Quickshell
import Quickshell.Io
import qs.components
import qs.services

Singleton {
    id: root
    signal changed
    readonly property var groups: [state.official.packages, state.aur.packages]
    readonly property var installCommand: ["kitty", "--title", "System update", "zsh", "-ic", "command paru; update_exit=$?; printf '\\nPress Enter to close...'; read -r; exit $update_exit"]
    property var websites: ({})
    property var news: []
    property var updatedAt
    readonly property string error: [state.official.error, state.aur.error, state.newsError].filter(Boolean).join("\n")

    QtObject {
        id: state
        property var official: ({
                packages: [],
                error: ""
            })
        property var aur: ({
                packages: [],
                error: ""
            })
        property string newsError
    }

    function refresh(links) {
        return waitAll([refreshPackages(links), refreshNews()]);
    }

    function refreshPackages(links) {
        const official = refreshSource("Official", ["checkupdates", "--nocolor"], 2);
        const aur = refreshSource("AUR", ["paru", "-Qua", "--color", "never"], 1);
        return Promise.all([official, aur]).then(success => {
            if (success.every(Boolean))
                root.updatedAt = new Date();
            return refreshLinks(links);
        });
    }

    function refreshSource(source: string, command: list<string>, emptyExitCode: int): var {
        const key = source.toLowerCase();
        return CommandService.run(command, [0, emptyExitCode]).then(result => {
            const text = result.stdout.trim();
            const stderr = result.stderr.trim();
            if (result.exitCode === emptyExitCode && (text !== "" || stderr !== ""))
                throw new Error(source + " updates query failed (exit " + result.exitCode + "): " + stderr);
            state[key] = {
                packages: parsePackages(text, source),
                error: ""
            };
            return true;
        }).catch(error => {
            state[key] = {
                packages: state[key].packages,
                error: error.message
            };
            console.warn(error.message);
            return false;
        });
    }

    function parsePackages(text: string, source: string): var {
        const packages = [];
        for (const line of text ? text.split("\n") : []) {
            if (line.trim().endsWith(" [ignored]"))
                continue;
            const fields = line.trim().split(/\s+/);
            const [name, oldVersion, arrow, newVersion] = fields;
            if (fields.length !== 4 || arrow !== "->")
                throw new Error(source + " unexpected update entry: " + line);
            packages.push({
                name,
                oldVersion,
                newVersion,
                source
            });
        }
        return packages;
    }

    function refreshLinks(links) {
        const names = state.official.packages.concat(state.aur.packages).map(pkg => pkg.name).filter(name => !links[name]);
        if (names.length === 0) {
            root.websites = {};
            return Promise.resolve();
        }
        return CommandService.run(["env", "LC_ALL=C", "pacman", "-Qi"].concat(names)).then(result => {
            const websites = {};
            for (const record of result.stdout.split(/\n\s*\n/)) {
                const name = record.match(/^Name\s*:\s*(\S+)/m)?.[1];
                const url = record.match(/^URL\s*:\s*(\S+)/m)?.[1];
                if (name && url && url !== "None")
                    websites[name] = url;
            }
            root.websites = websites;
        }).catch(error => console.warn(error.message));
    }

    function refreshNews() {
        const buildDate = readBuildDate();
        const feed = newsFeed.read();
        return waitAll([buildDate, feed]).then(([latestBuild, items]) => {
            root.news = items.filter(item => item.date.getTime() >= latestBuild);
            state.newsError = "";
        }).catch(error => {
            state.newsError = error.message;
            console.warn(error.message);
        });
    }

    function readBuildDate() {
        return CommandService.run(["sh", "-c", "awk '/^%BUILDDATE%$/ { getline; if ($0 > latest) latest = $0 } END { printf \"%.0f\\n\", latest }' /var/lib/pacman/local/*/desc"]).then(result => {
            return Number(result.stdout.trim()) * 1000;
        });
    }

    // Wait for every task before propagating a failure, so refreshes cannot overlap.
    function waitAll(promises): var {
        const tasks = promises.map(promise => promise.then(value => ({
                        value
                    }), error => ({
                        error
                    })));
        return Promise.all(tasks).then(results => {
            const failure = results.find(result => result.error);
            if (failure)
                throw failure.error;
            return results.map(result => result.value);
        });
    }

    function summaryPrompt(packages): string {
        const sections = ["Official", "AUR"].map(source => {
            const updates = packages.filter(pkg => pkg.source === source).map(pkg => `${pkg.name} ${pkg.oldVersion} ${pkg.newVersion}`);
            return updates.length ? source + ":\n" + updates.join("\n") : "";
        }).filter(Boolean);
        return [
            "Research these pending Arch Linux updates. Summarize them concisely in Simplified Chinese.",
            "Check Arch Linux News, the Arch Security Tracker, upstream release notes or commits, and relevant official or AUR packaging changes. Report only findings that apply to the listed upgrades, after the installed version through the target version.",
            "Separate epoch and pkgrel from the upstream version. For pkgrel-only changes, check packaging and rebuilds. For Git snapshots, use available commit references and flag unverifiable ranges.",
            "Lead with required actions and breaking changes, then security and important bug fixes, visible changes, and a brief roundup of routine updates. State when each action is needed and who is affected.",
            "Group split packages by upstream project. Skip empty sections and generic advice. Cite primary sources for significant findings and flag missing evidence.",
            "Rows list package, installed version and target version.",
            ...sections
        ].join("\n\n");
    }

    XmlListModel {
        id: newsFeed
        property var completion: null
        query: "/rss/channel/item"
        XmlListModelRole {
            name: "title"
            elementName: "title"
        }
        XmlListModelRole {
            name: "url"
            elementName: "link"
        }
        XmlListModelRole {
            name: "date"
            elementName: "pubDate"
        }

        function read() {
            return new Promise((resolve, reject) => {
                completion = {
                    resolve,
                    reject
                };
                if (source.toString() === "")
                    source = "https://archlinux.org/feeds/news/";
                else
                    reload();
            });
        }

        function finish(items, error = null) {
            const callbacks = completion;
            completion = null;
            newsTimeout.stop();
            if (error)
                callbacks.reject(error);
            else
                callbacks.resolve(items);
        }

        onStatusChanged: {
            if (!completion)
                return;
            if (status === XmlListModel.Loading) {
                newsTimeout.restart();
            } else if (status === XmlListModel.Error) {
                finish(null, new Error("Arch news query failed: " + errorString()));
            } else if (status === XmlListModel.Ready) {
                if (count === 0) {
                    finish(null, new Error("Arch news feed is empty or invalid."));
                    return;
                }
                const items = [];
                for (let i = 0; i < newsItems.items.count; i++) {
                    const item = newsItems.items.get(i).model;
                    items.push({
                        title: item.title,
                        url: item.url,
                        date: new Date(item.date)
                    });
                }
                finish(items);
            }
        }
    }

    DelegateModel {
        id: newsItems
        model: newsFeed
    }

    Timer {
        id: newsTimeout
        interval: 15000
        onTriggered: {
            newsFeed.finish(null, new Error("Arch news request timed out."));
            newsFeed.source = "";
        }
    }

    Process {
        autoRestart: true
        command: ["tail", "-n", "0", "-F", "/var/log/pacman.log"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                if (line.endsWith("[ALPM] transaction completed")) {
                    root.changed();
                }
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("Package monitor:", line)
        }
    }
}
