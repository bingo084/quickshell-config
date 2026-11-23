pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services

BarButton {
    id: root
    property int selectedAction: IdleService.DisplayOff
    readonly property int markedAction: IdleService.stopAt >= 0 ? IdleService.stopAt : IdleService.delayed
    readonly property list<string> labels: ["Display Off", "Lock", "Sleep"]
    readonly property list<string> icons: ["video-display-symbolic", "system-lock-screen-symbolic", "system-suspend-symbolic"]
    readonly property list<int> timeStops: [1, 10, 30, 120, IdleService.maximumMinutes]

    function formatMinutes(minutes: int): string {
        const hours = Math.floor(minutes / 60);
        const rest = minutes % 60;
        if (hours === 0)
            return `${rest}m`;
        return rest > 0 ? `${hours}h ${rest}m` : `${hours}h`;
    }

    function positionFor(minutes: int): real {
        for (let index = 1; index < timeStops.length; index++) {
            if (minutes <= timeStops[index])
                return index - 1 + (minutes - timeStops[index - 1]) / (timeStops[index] - timeStops[index - 1]);
        }
        return timeStops.length - 1;
    }

    function minutesAt(position: real): int {
        const index = Math.min(Math.floor(position), timeStops.length - 2);
        return Math.round(timeStops[index] + (position - index) * (timeStops[index + 1] - timeStops[index]));
    }

    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onClicked: mouse => {
        if (mouse.button === Qt.RightButton) {
            popup.closeOthers();
            IdleService.cycleNever();
        } else {
            popup.toggle();
        }
    }

    content: Icon {
        id: idleIcon
        name: "inhibit-symbolic"

        Rectangle {
            id: badge
            // Keep the badge proportions in the theme icon's 16px grid.
            readonly property real unit: idleIcon.width / 16
            anchors.right: idleIcon.right
            anchors.bottom: idleIcon.bottom
            anchors.margins: -unit
            width: 9 * unit
            height: width
            radius: width / 2
            visible: root.markedAction >= 0
            color: {
                if (root.markedAction === IdleService.Sleep)
                    return Theme.textSecondary;
                if (root.markedAction === IdleService.Lock)
                    return Theme.warning;
                return Theme.critical;
            }

            Rectangle {
                x: (parent.width - width) / 2
                y: (parent.height - height) / 2
                width: 5 * badge.unit
                height: badge.unit
                color: Qt.alpha(Theme.background, 1)
            }
        }
    }

    Popup {
        id: popup
        anchorItem: root
        preferredWidth: 320
        onVisibleChanged: {
            if (visible)
                panel.now = new Date();
        }

        ColumnLayout {
            id: panel
            readonly property int action: root.selectedAction
            readonly property int minutes: IdleService.times[action]
            readonly property int displayedMinutes: slider.pressed ? slider.previewMinutes : minutes
            readonly property int minimum: IdleService.minimumMinutes(action)
            readonly property bool stopped: IdleService.isStopped(action)
            readonly property bool blocked: stopped && IdleService.stopAt !== action
            property date now: new Date()

            spacing: 8

            function selectTime(minutes: int) {
                now = new Date();
                if (minutes !== panel.minutes || IdleService.stopAt === action)
                    IdleService.setTime(action, minutes);
            }

            Timer {
                interval: 60000
                repeat: true
                running: popup.visible
                onTriggered: panel.now = new Date()
            }

            RowLayout {
                Text {
                    Layout.fillWidth: true
                    text: "Idle"
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: Theme.textPrimary
                }

                Button {
                    text: "Reset"
                    font.pixelSize: 12
                    enabled: IdleService.modified
                    onClicked: IdleService.restore()
                }
            }

            ColumnLayout {
                spacing: 2

                Repeater {
                    model: root.labels

                    Button {
                        id: row
                        required property int index
                        required property string modelData
                        readonly property int minutes: checked ? panel.displayedMinutes : IdleService.times[index]
                        readonly property bool stopped: IdleService.isStopped(index) && !(checked && slider.pressed)

                        Layout.fillWidth: true
                        checked: panel.action === index
                        onClicked: root.selectedAction = index

                        contentItem: RowLayout {
                            spacing: 6

                            Icon {
                                name: root.icons[row.index]
                                size: 16
                                implicitSize: row.index === IdleService.DisplayOff ? 14 : size
                            }
                            Text {
                                Layout.fillWidth: true
                                text: row.modelData
                                color: Theme.textPrimary
                            }
                            Text {
                                text: row.stopped ? "Never" : root.formatMinutes(row.minutes)
                                color: row.stopped || row.minutes !== IdleService.defaults[row.index] ? Theme.textPrimary : Theme.textSecondary
                            }
                        }
                    }
                }
            }

            Separator {}

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                    opacity: !panel.stopped || slider.pressed ? 1 : 0
                    text: "Around " + Qt.formatTime(new Date(panel.now.getTime() + panel.displayedMinutes * 60000), "hh:mm")
                    font.pixelSize: 12
                    color: Theme.textSecondary
                }

                Slider {
                    id: slider
                    readonly property int previewMinutes: Math.max(panel.minimum, root.minutesAt(value))

                    function commit() {
                        panel.selectTime(previewMinutes);
                        value = Qt.binding(() => root.positionFor(panel.minutes));
                    }

                    Layout.fillWidth: true
                    to: root.timeStops.length - 1
                    value: root.positionFor(panel.minutes)
                    enabled: !panel.blocked
                    wheelEnabled: false
                    handleOpacity: panel.stopped && !pressed ? 0 : 1
                    palette.highlight: panel.stopped && !pressed ? "transparent" : Theme.accent
                    onPressedChanged: {
                        if (pressed)
                            panel.now = new Date();
                        else
                            commit();
                    }
                    onMoved: {
                        const minimum = root.positionFor(panel.minimum);
                        if (value < minimum)
                            value = minimum;
                        if (!pressed)
                            commit();
                    }

                    Rectangle {
                        parent: slider.background
                        width: parent.width * root.positionFor(panel.minimum) / slider.to
                        height: parent.height
                        radius: height / 2
                        color: Qt.tint(Theme.trackBackground, Qt.alpha(Theme.background, 0.55))
                        visible: width > 0
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    uniformCellSizes: true
                    spacing: 4

                    Repeater {
                        model: [5, 15, 30, 120]

                        Button {
                            required property int modelData

                            Layout.fillWidth: true
                            variant: Button.Filled
                            text: root.formatMinutes(modelData)
                            enabled: !panel.blocked && modelData >= panel.minimum
                            checked: !panel.stopped && panel.minutes === modelData
                            onClicked: panel.selectTime(modelData)
                        }
                    }
                    Button {
                        Layout.fillWidth: true
                        variant: Button.Filled
                        text: "∞"
                        font.pixelSize: 16
                        checked: IdleService.stopAt === panel.action
                        tooltip.text: checked ? "Cancel Never" : "Never"
                        onClicked: IdleService.toggleNever(panel.action)
                    }
                }
            }
        }
    }
}
