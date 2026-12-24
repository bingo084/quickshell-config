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
                if (!match)
                    continue;
                const image = /^\[\[ binary data (.+?) (png|jpeg|jpg|gif|webp|bmp|tiff) (\d+)x(\d+) \]\]$/i.exec(match[2]);
                entries.push({
                    id: match[1],
                    name: image ? `${image[2].toUpperCase()} · ${image[3]} × ${image[4]} · ${image[1]}` : match[2],
                    file: /^(?:(?:copy|cut) )?file:\/\/(?:localhost)?\//i.test(match[2]),
                    imageFormat: image?.[2].toLowerCase() ?? "",
                    imageWidth: Number(image?.[3] ?? 0),
                    imageHeight: Number(image?.[4] ?? 0)
                });
            }
            root.entries = entries;
        }
    }
    onExited: (code, status) => failed = code !== 0 || status !== 0
}
