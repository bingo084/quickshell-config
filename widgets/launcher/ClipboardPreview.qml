pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.components
import qs.config

Rectangle {
    id: root
    required property var entry
    required property string position
    signal dismissed

    color: Theme.background
    radius: Theme.popupRadius
    border.color: Theme.border

    MouseArea {
        anchors.fill: parent
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 6
                text: root.entry?.imageFormat ? "Image preview" : "File preview"
                color: Theme.textPrimary
                font.weight: Font.Medium
            }
            Text {
                text: root.position
                color: Theme.textSecondary
                font.pixelSize: 12
            }
            Button {
                focusPolicy: Qt.NoFocus
                iconName: "window-close-symbolic"
                tooltip.text: "Close preview"
                onClicked: root.dismissed()
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            Repeater {
                model: root.entry ? [root.entry] : []
                delegate: Loader {
                    id: content
                    required property var modelData
                    anchors.fill: parent
                    sourceComponent: modelData.imageFormat ? imagePreview : filePreview

                    Component {
                        id: imagePreview
                        Item {
                            ClipboardImage {
                                id: image
                                anchors.centerIn: parent
                                width: Math.min(parent.width, sourceSize.width)
                                height: Math.min(parent.height, sourceSize.height)
                                entryId: content.modelData.id
                                format: content.modelData.imageFormat
                                decodeSize: 1800
                            }
                            Text {
                                anchors.centerIn: parent
                                visible: image.status !== Image.Ready
                                text: image.loading ? "Loading image…" : "Image unavailable"
                                color: Theme.textSecondary
                            }
                        }
                    }

                    Component {
                        id: filePreview
                        Item {
                            id: fileView
                            property var files: []

                            Process {
                                id: readFiles
                                running: true
                                command: ["python", Quickshell.shellPath("scripts/clipboard-paste.py"), content.modelData.id, "--file-info"]
                                stdout: StdioCollector {
                                    onStreamFinished: if (text)
                                        fileView.files = JSON.parse(text)
                                }
                            }

                            Image {
                                id: fileImage
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: Math.min(parent.width, sourceSize.width)
                                height: Math.min(parent.height, sourceSize.height)
                                source: fileView.files[0]?.image ?? ""
                                sourceSize: Qt.size(Math.floor(parent.width), Math.floor(parent.height * 0.75))
                                asynchronous: true
                                cache: false
                                fillMode: Image.PreserveAspectFit
                                y: Math.max(0, (parent.height - height - fileDetails.implicitHeight - 12) / 2)
                            }
                            ColumnLayout {
                                id: fileDetails
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: Math.min(parent.width, 600)
                                y: fileImage.status === Image.Ready ? fileImage.y + fileImage.height + 12 : Math.max(0, (parent.height - height) / 2)
                                spacing: 7
                                Icon {
                                    visible: fileImage.status !== Image.Ready
                                    Layout.alignment: Qt.AlignHCenter
                                    implicitSize: 44
                                    name: "text-x-generic-symbolic"
                                    color: Theme.textSecondary
                                }
                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    font.pixelSize: 18
                                    font.weight: Font.Medium
                                    color: Theme.textPrimary
                                    text: fileView.files[0]?.name ?? (readFiles.running ? "Loading file…" : "File unavailable")
                                    textFormat: Text.PlainText
                                    elide: Text.ElideMiddle
                                }
                                Text {
                                    visible: text !== ""
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    color: Theme.textSecondary
                                    text: fileView.files[0]?.path ?? ""
                                    textFormat: Text.PlainText
                                    elide: Text.ElideMiddle
                                }
                                Text {
                                    visible: fileView.files.length > 1
                                    Layout.alignment: Qt.AlignHCenter
                                    color: Theme.textSecondary
                                    text: fileView.files.length === 2 ? "1 more file" : `${fileView.files.length - 1} more files`
                                }
                            }
                        }
                    }
                }
            }
        }

        Text {
            visible: !!root.entry?.imageFormat
            Layout.alignment: Qt.AlignHCenter
            color: Theme.textSecondary
            font.pixelSize: 12
            text: root.entry?.name ?? ""
            textFormat: Text.PlainText
        }
    }
}
