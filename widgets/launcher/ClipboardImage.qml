import QtQuick
import Quickshell.Io

Image {
    id: root
    required property string entryId
    required property string format
    property int decodeSize: 64
    readonly property bool loading: decode.running || status === Image.Loading

    fillMode: Image.PreserveAspectFit
    cache: false

    Process {
        id: decode
        command: ["sh", "-c", "cliphist decode \"$1\" | magick \"$2:-[0]\" -auto-orient -thumbnail \"$3\" -strip inline:-", "clipboard-image", root.entryId, root.format, `${root.decodeSize}x${root.decodeSize}>`]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.source = text.trim()
        }
    }
}
