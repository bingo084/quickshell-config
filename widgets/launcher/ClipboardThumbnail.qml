import QtQuick
import Quickshell.Io

Image {
    id: root
    required property string entryId
    required property string format

    fillMode: Image.PreserveAspectFit
    cache: false

    Process {
        command: ["sh", "-c", "cliphist decode \"$1\" | magick \"$2:-[0]\" -auto-orient -thumbnail '64x64>' -strip inline:-", "thumbnail", root.entryId, root.format]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.source = text.trim()
        }
    }
}
