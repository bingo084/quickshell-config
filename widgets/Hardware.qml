pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services
import qs.widgets.hardware

BarButton {
    id: root

    onClicked: popup.toggle()

    content: RowLayout {
        spacing: 6
        Icon {
            name: "computer-chip-symbolic"
        }

        ColumnLayout {
            spacing: 2

            Repeater {
                id: meters
                readonly property var metrics: [
                    {
                        value: HardwareService.cpu.usage,
                        valid: HardwareService.cpu.valid,
                        level: HardwareService.cpu.level
                    },
                    {
                        value: HardwareService.memory.usage,
                        valid: HardwareService.memory.valid,
                        level: HardwareService.memory.level
                    },
                    {
                        value: HardwareService.cpu.temperature / 100,
                        valid: HardwareService.cpu.temperatureValid,
                        level: HardwareService.cpu.temperatureLevel
                    },
                    {
                        value: HardwareService.filesystem.usage,
                        valid: HardwareService.filesystem.valid,
                        level: HardwareService.filesystem.level
                    }
                ]
                model: 4

                delegate: ProgressBar {
                    required property int index
                    readonly property var metric: meters.metrics[index]

                    implicitWidth: 60
                    implicitHeight: 2
                    value: metric.valid ? metric.value : 0
                    level: metric.level
                }
            }
        }
    }

    Popup {
        id: popup
        anchorItem: root
        preferredWidth: 480
        onVisibleChanged: {
            const panel = panelLoader.item as HardwarePanel;
            if (visible && panel)
                panel.selected = -1;
        }

        Loader {
            id: panelLoader
            // Keep the panel alive while PopupHost captures the closing frame.
            active: PopupHost.activePopup === popup
            sourceComponent: HardwarePanel {
                maximumHeight: popup.availableHeight
            }
        }
    }
}
