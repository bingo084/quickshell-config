import QtQuick
import Quickshell.Io

Image {
    id: root
    required property var entry
    property int decodeSize: 64
    readonly property bool loading: decode.running || status === Image.Loading

    asynchronous: true
    autoTransform: true
    cache: false
    fillMode: Image.PreserveAspectFit
    sourceSize: entry.imageWidth >= entry.imageHeight ? Qt.size(Math.min(entry.imageWidth, decodeSize), -1) : Qt.size(-1, Math.min(entry.imageHeight, decodeSize))

    Process {
        id: decode
        command: ["sh", "-c", "cliphist decode \"$1\" | base64 -w0", "clipboard-image", root.entry.id]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                if (text)
                    root.source = "data:image/" + root.entry.imageFormat + ";base64," + text;
            }
        }
    }
}
