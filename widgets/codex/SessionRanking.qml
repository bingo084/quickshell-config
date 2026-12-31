pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config

ColumnLayout {
    id: root
    required property var threads
    property string expanded: ""
    property bool all: false
    Layout.fillWidth: true
    visible: threads.length > 0
    spacing: 5

    function count(n) {
        return n.toLocaleString(Qt.locale("en_US"), "f", 0);
    }

    RowLayout {
        Layout.fillWidth: true
        Text {
            Layout.fillWidth: true
            text: "Sessions  ·  " + root.threads.length
            color: Theme.textPrimary
            font.weight: Font.Medium
        }
        Repeater {
            model: ["Calls", "Uncached", "Output"]
            Text {
                required property int index
                required property string modelData
                Layout.preferredWidth: index === 0 ? 42 : 84
                horizontalAlignment: Text.AlignRight
                text: modelData
                font.pixelSize: 11
                color: Theme.textSecondary
            }
        }
    }

    Repeater {
        model: root.all ? root.threads : root.threads.slice(0, 5)
        delegate: ColumnLayout {
            id: row
            required property var modelData
            readonly property string key: modelData.thread ?? "unknown"
            readonly property bool open: root.expanded === key
            Layout.fillWidth: true
            spacing: 4

            Button {
                Layout.fillWidth: true
                leftPadding: 0
                rightPadding: 0
                onClicked: root.expanded = row.open ? "" : row.key
                contentItem: RowLayout {
                    Text {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        textFormat: Text.PlainText
                        text: (row.open ? "⌄  " : "›  ") + row.modelData.title
                        font.pixelSize: 12
                        color: row.open ? Theme.accent : Theme.textPrimary
                        elide: Text.ElideRight
                    }
                    Repeater {
                        model: [row.modelData.calls, row.modelData.input - row.modelData.cached, row.modelData.output]
                        Text {
                            required property int index
                            required property var modelData
                            Layout.preferredWidth: index === 0 ? 42 : 84
                            horizontalAlignment: Text.AlignRight
                            text: root.count(modelData)
                            font.pixelSize: 12
                            color: Theme.textPrimary
                        }
                    }
                }
            }

            Text {
                visible: row.open
                Layout.fillWidth: true
                Layout.leftMargin: 12
                Layout.bottomMargin: 5
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Theme.textSecondary
                font.pixelSize: 12
                text: {
                    const r = row.modelData;
                    const hit = r.input ? (100 * r.cached / r.input).toFixed(1) + "%" : "—";
                    return r.title + "  ·  " + row.key.slice(0, 6) + "\n" + (r.models || "Model pending sync") +
                        "\nInput " + root.count(r.input) + "  ·  Peak " + root.count(r.peak) + "  ·  Cache " + hit;
                }
            }
        }
    }

    Button {
        visible: root.threads.length > 5
        text: root.all ? "Show less" : "Show all sessions"
        onClicked: root.all = !root.all
    }
}
