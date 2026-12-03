import QtQml
import Quickshell.Io

Process {
    id: root
    required property string filterText
    property var entries: []
    property bool failed
    readonly property var matches: {
        const terms = filterText.trim().toLowerCase().split(/\s+/);
        return entries.filter(entry => terms.every(term => entry.name.toLowerCase().includes(term)));
    }

    command: ["cliphist", "list"]
    running: true
    stdout: StdioCollector {
        onStreamFinished: {
            const entries = [];
            for (const line of text.split("\n")) {
                const match = /^(\d+)\t(.*)$/.exec(line);
                if (match)
                    entries.push({
                        id: match[1],
                        name: match[2]
                    });
            }
            root.entries = entries;
        }
    }
    onExited: (code, status) => failed = code !== 0 || status !== 0
}
