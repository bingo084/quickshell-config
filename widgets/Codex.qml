pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services
import qs.widgets.codex
import "codex/Credits.mjs" as Credits
import "../services/QuotaHistory.mjs" as History

BarButton {
    id: root
    property date now: new Date()
    readonly property var windows: [CodexService.rateLimits?.primary, CodexService.rateLimits?.secondary]
    readonly property var availableWindows: windows.filter(Boolean)
    onWindowsChanged: root.now = new Date()
    readonly property real drop: root.windows.some(w => w?.windowDurationMins === 300) ? History.barDrop(CodexService.activity.history[300] ?? [], root.now.getTime()) : 0
    readonly property bool waiting: CodexService.waiting.length > 0
    readonly property int expiryLevel: Math.max(0, ...CodexService.availableResetCredits.map(credit => Credits.expiryLevel(credit, root.now)))

    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    onClicked: mouse => {
        if (mouse.button === Qt.MiddleButton) {
            popup.closeAll();
            Qt.openUrlExternally("https://chatgpt.com/settings/usage");
        } else if (mouse.button === Qt.RightButton) {
            popup.closeOthers();
            CodexService.refresh(true);
        } else {
            popup.toggle();
        }
    }

    Timer {
        interval: {
            let delay = 60000;
            if (popup.visible) {
                for (const window of root.windows) {
                    const ms = window?.resetsAt * 1000 - root.now.getTime();
                    if (ms > 60000)
                        delay = Math.min(delay, ms - 60000);
                    else if (ms > 0)
                        delay = Math.min(delay, ms % 1000 || 1000);
                }
            }
            return delay;
        }
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    content: RowLayout {
        spacing: 6

        Icon {
            id: codexIcon
            name: "assets/openai"
            spinning: CodexService.busy && !root.waiting
            pulsing: root.waiting
            showBadge: root.waiting || root.expiryLevel > 0
            badgeColor: root.waiting ? Theme.warning : Theme.levelColor(root.expiryLevel, Theme.textSecondary)
            color: {
                if (root.waiting)
                    return Theme.warning;
                if (root.windows.some(window => window?.usedPercent >= 100))
                    return Theme.critical;
                return CodexService.error !== "" ? Theme.warning : Theme.textPrimary;
            }
            Tooltip {
                anchorItem: codexIcon
                enabled: root.expiryLevel > 0 && !root.waiting
                text: "Usage limit reset expires soon"
            }
        }

        ColumnLayout {
            spacing: 4

            Repeater {
                model: root.windows.length

                delegate: QuotaMeter {
                    required property int index
                    quota: root.windows[index]
                    now: root.now
                    implicitWidth: 36
                    implicitHeight: 2
                    opacity: quota ? 1 : 0.4
                }
            }
        }

        Text {
            id: dropLabel
            visible: History.level(root.drop) > 0
            color: Theme.levelColor(History.level(root.drop), Theme.textSecondary)
            text: "↓" + root.drop + "%"
            font.pixelSize: 11
            Tooltip {
                anchorItem: dropLabel
                text: "5-hour quota used in the last 15 minutes"
            }
        }
    }

    Popup {
        id: popup
        anchorItem: root
        property int detailIndex: -1
        property bool details: false

        function leaveDetails() {
            details = false;
            detailIndex = -1;
        }

        readonly property real overviewWidth: 320
        readonly property real overviewMargin: 6
        readonly property real detailWidth: 480
        readonly property real detailMargin: 12
        readonly property real pageWidth: details ? detailWidth : overviewWidth
        preferredWidth: overviewWidth
        contentMargin: details ? detailMargin : overviewMargin

        onPageWidthChanged: {
            if (visible) {
                resize.to = pageWidth;
                resize.restart();
            }
        }

        onVisibleChanged: {
            if (visible) {
                root.now = new Date();
                CodexService.refresh();
            } else {
                resize.stop();
                leaveDetails();
                preferredWidth = pageWidth;
            }
        }

        Item {
            id: pages
            // Lay out once at the destination width while the card animates.
            function contentWidth(width, margin) {
                const card = Math.min(width, PopupHost.width || width);
                return Math.max(0, card - 2 * (margin + PopupHost.card.border.width));
            }
            implicitHeight: popup.details ? usage.implicitHeight : overview.implicitHeight

            NumberAnimation {
                id: resize
                target: popup
                property: "preferredWidth"
                duration: 90
                easing.type: Easing.OutCubic
            }

            Loader {
                id: usage
                width: pages.contentWidth(popup.detailWidth, popup.detailMargin)
                anchors.horizontalCenter: parent.horizontalCenter
                visible: popup.details && status === Loader.Ready
                asynchronous: !popup.details
                active: popup.visible && popup.detailIndex >= 0
                sourceComponent: UsagePanel {
                    maximumHeight: popup.availableHeight
                    windows: root.availableWindows
                    activity: CodexService.activity
                    now: root.now
                    selected: Math.max(0, popup.detailIndex)
                    onWindowSelected: index => popup.detailIndex = index
                    onBack: popup.leaveDetails()
                }
            }

            UsageOverview {
                id: overview
                width: pages.contentWidth(popup.overviewWidth, popup.overviewMargin)
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !popup.details
                windows: root.availableWindows
                now: root.now
                expiryLevel: root.expiryLevel
                opened: popup.visible && !popup.details
                onPrepareDetails: index => popup.detailIndex = index
                onShowDetails: index => {
                    popup.detailIndex = index;
                    popup.details = true;
                }
            }
        }
    }
}
