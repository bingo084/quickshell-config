pragma Singleton

import QtCore
import QtQml
import Quickshell
import Quickshell.Io
import qs.services

Singleton {
    id: root
    property ShellScreen output
    property bool clipboardMode
    readonly property var launchCounts: {
        if (history.launchCountsJson) {
            try {
                return new Map(JSON.parse(history.launchCountsJson));
            } catch (error) {
                console.warn("Could not read launcher usage:", error.message);
            }
        }
        return new Map(history.recent.map(id => [id, 1]));
    }

    Settings {
        id: history
        location: "file://" + Quickshell.statePath("launcher.ini")
        property list<string> recent: []
        property string launchCountsJson
    }

    IpcHandler {
        target: "launcher"
        function toggle() {
            root.toggle(NiriService.focusedScreen());
        }
        function clipboard() {
            root.toggle(NiriService.focusedScreen(), true);
        }
    }

    function toggle(screen: ShellScreen, clipboard = false) {
        if (output === screen && clipboardMode === clipboard) {
            output = null;
            return;
        }
        clipboardMode = clipboard;
        output = screen;
    }

    function applications(query: string): list<DesktopEntry> {
        const apps = DesktopEntries.applications.values;
        const key = query.trim().toLowerCase();
        if (!key)
            return Array.from(apps).sort((a, b) => (launchCounts.get(b.id) ?? 0) - (launchCounts.get(a.id) ?? 0) || a.name.localeCompare(b.name));
        function rank(app) {
            const name = app.name.toLowerCase();
            if (name === key)
                return 0;
            if (name.startsWith(key))
                return 1;
            // An abbreviation starting at the first letter outranks a match inside another word.
            const start = name.indexOf(key[0]);
            let end = start;
            for (let i = 1; i < key.length && end >= 0; i++)
                end = name.indexOf(key[i], end + 1);
            const skipped = end - start + 1 - key.length;
            if (end >= 0 && start === 0)
                return 2 + skipped / (1 + skipped);
            if (name.includes(key))
                return 3;
            if ([app.id, app.genericName, ...app.keywords].some(value => value.toLowerCase().includes(key)))
                return 4;
            if (end >= 0 && key.length >= 3)
                return 5 + skipped / (1 + skipped);
            return Infinity;
        }
        const matches = [];
        for (const app of apps) {
            const score = rank(app);
            if (Number.isFinite(score))
                matches.push({
                    app,
                    score
                });
        }
        matches.sort((a, b) => a.score - b.score || a.app.name.localeCompare(b.app.name));
        return matches.map(hit => hit.app);
    }

    function launch(app: DesktopEntry) {
        output = null;
        app.execute();
        const counts = new Map(launchCounts);
        counts.set(app.id, (counts.get(app.id) ?? 0) + 1);
        history.launchCountsJson = JSON.stringify([...counts]);
    }
}
