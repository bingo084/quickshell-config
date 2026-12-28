//@ pragma UseQApplication
//@ pragma IconTheme MacTahoe
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.components
import qs.config
import qs.services
import qs.widgets

ShellRoot {
    IdleActionService {}
    Launcher {}
    Osd {}
    Notifications {}

    Variants {
        model: Quickshell.screens

        // qmllint disable uncreatable-type
        PanelWindow {
            id: bar
            required property ShellScreen modelData

            screen: modelData
            color: Theme.background
            BackgroundEffect.blurRegion: Region {
                item: bar.contentItem
            }
            focusable: PopupHost.activePopup !== null && PopupHost.bar === bar.contentItem
            anchors {
                left: true
                top: true
                right: true
            }
            implicitHeight: Theme.barHeight
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onClicked: PopupHost.close()
            }

            RowLayout {
                spacing: 0
                width: Math.max(0, Math.min(implicitWidth, rightItems.x - x - 8))
                anchors {
                    verticalCenter: parent.verticalCenter
                    left: parent.left
                    leftMargin: 10
                }
                Power {
                    screen: bar.modelData
                }
                Search {
                    screen: bar.modelData
                }
                Workspaces {
                    screen: bar.modelData
                }
                Windows {
                    screen: bar.modelData
                }
            }

            RowLayout {
                id: rightItems
                spacing: 0
                anchors {
                    verticalCenter: parent.verticalCenter
                    right: parent.right
                    rightMargin: 10
                }
                Traffic {}
                Media {}
                Weather {}
                Codex {}
                Updates {}
                Hardware {}
                Network {}
                Bluetooth {}
                Idle {}
                Audio {}
                Brightness {
                    screen: bar.modelData
                }
                Battery {}
                Clock {}
                Tray {}
                NotificationCenter {}
            }
        }
    }
}
