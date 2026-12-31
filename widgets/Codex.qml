pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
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
    onWindowsChanged: root.now = new Date()
    readonly property real drop: root.windows.some(w => w?.windowDurationMins === 300) ? History.barDrop(CodexService.quotaHistory[300] ?? [], root.now.getTime()) : 0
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

    function remaining(window) {
        return window ? `${100 - window.usedPercent}%` : "--";
    }

    function meterLevel(window): int {
        return window?.usedPercent >= 90 ? 2 : window?.usedPercent >= 75 ? 1 : 0;
    }

    function windowLabel(window) {
        const minutes = window.windowDurationMins;
        return ({
                300: "5-hour",
                10080: "Weekly"
            })[minutes] ?? (minutes == null ? "--" : `${minutes}m`);
    }

    function resetFraction(window: var): real {
        if (window?.resetsAt == null || !(window.windowDurationMins > 0))
            return -1;
        const remaining = window.resetsAt * 1000 - root.now.getTime();
        return Math.max(0, Math.min(1, remaining / (window.windowDurationMins * 60000)));
    }

    function resetText(window) {
        if (window.resetsAt == null)
            return "Resets: --";
        const resetAt = new Date(window.resetsAt * 1000);
        const remainingMs = resetAt.getTime() - root.now.getTime();
        const format = resetAt.toDateString() === root.now.toDateString() ? ClockService.timeFormat : ClockService.dateTimeFormat;
        const time = Qt.formatDateTime(resetAt, window.usedPercent >= 100 || remainingMs <= 60000 ? format + ":ss" : format);
        if (remainingMs <= 0)
            return `Reset pending · ${time}`;
        if (remainingMs <= 60000)
            return `Resets in ${Math.ceil(remainingMs / 1000)}s · ${time}`;
        const totalMinutes = Math.ceil(remainingMs / 60000);
        const days = Math.floor(totalMinutes / 1440);
        const hours = Math.floor(totalMinutes % 1440 / 60);
        const minutes = totalMinutes % 60;
        const parts = [];
        if (days > 0)
            parts.push(`${days}d`);
        if (hours > 0)
            parts.push(`${hours}h`);
        if (minutes > 0)
            parts.push(`${minutes}m`);
        return `Resets in ${parts.slice(0, 2).join(" ")} · ${time}`;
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
                model: root.windows

                delegate: ProgressBar {
                    required property var modelData

                    implicitWidth: 36
                    implicitHeight: 2
                    opacity: modelData ? 1 : 0.4
                    value: modelData ? 1 - modelData.usedPercent / 100 : 0
                    level: root.meterLevel(modelData)
                    tickPosition: root.resetFraction(modelData)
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
        readonly property bool details: detailIndex >= 0
        preferredWidth: details ? 480 : 320
        contentMargin: details ? 12 : 6
        onVisibleChanged: {
            if (visible) {
                detailIndex = -1;
                root.now = new Date();
                CodexService.refresh();
            }
        }

        Item {
            implicitHeight: popup.details ? usage.implicitHeight : overview.implicitHeight

            Loader {
                id: usage
                width: parent.width
                active: popup.details && PopupHost.activePopup === popup
                sourceComponent: UsagePanel {
                    maximumHeight: popup.availableHeight
                    windows: root.windows.filter(Boolean)
                    history: CodexService.quotaHistory
                    activity: CodexService.activity
                    now: root.now
                    selected: Math.max(0, popup.detailIndex)
                    onBack: popup.detailIndex = -1
                }
            }

            Flickable {
                id: overview
                width: parent.width
                visible: !popup.details
                spacing: 4

                ColumnLayout {
                    id: accountInfo
                    Layout.leftMargin: 10
                    Layout.rightMargin: 10
                    Layout.topMargin: 8
                    Layout.bottomMargin: 6
                    readonly property string type: ({
                            chatgpt: "ChatGPT",
                            apiKey: "API key",
                            amazonBedrock: "Amazon Bedrock"
                        })[CodexService.account?.type] ?? ""
                    visible: CodexService.account != null || CodexService.provider != null
                    spacing: 6

                    RowLayout {
                        Text {
                            id: accountHeading
                            Layout.fillWidth: true
                            text: CodexService.account?.email ?? CodexService.provider?.name ?? accountMode.text
                            elide: Text.ElideRight
                            font.pixelSize: 12
                            color: Theme.textPrimary
                        }

                        WrapperRectangle {
                            visible: plan.text !== ""
                            radius: 4
                            color: Theme.selectedBackground
                            margin: 2
                            leftMargin: 6
                            rightMargin: 6
                            Text {
                                id: plan
                                text: (CodexService.account?.planType ?? "").replace(/_/g, " ")
                                font.capitalization: Font.Capitalize
                                font.pixelSize: 12
                                color: Theme.accent
                            }
                        }
                    }

                    Text {
                        id: accountMode
                        visible: text !== "" && text !== accountHeading.text && (CodexService.account?.type !== "chatgpt" || CodexService.provider != null)
                        text: CodexService.account?.email && CodexService.provider ? CodexService.provider.name : accountInfo.type
                        font.pixelSize: 12
                        color: Theme.textSecondary
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: text !== ""
                        text: CodexService.provider?.address ?? ""
                        wrapMode: Text.WrapAnywhere
                        font.pixelSize: 12
                        color: Theme.textSecondary
                    }
                }

                Separator {
                    Layout.leftMargin: 10
                    Layout.rightMargin: 10
                    visible: (CodexService.account != null || CodexService.provider != null) && (root.waiting || root.windows.some(Boolean))
                }

                Repeater {
                    model: CodexService.waiting

                    delegate: RowLayout {
                        id: waitingThread
                        Layout.leftMargin: 10
                        Layout.rightMargin: 10
                        Layout.topMargin: 4
                        Layout.bottomMargin: 4
                        required property var modelData

                        spacing: 8
                        Text {
                            Layout.fillWidth: true
                            text: waitingThread.modelData.title
                            elide: Text.ElideRight
                            font.pixelSize: 12
                            color: Theme.textPrimary
                        }
                        Text {
                            text: "Waiting for " + waitingThread.modelData.reasons.join(" & ")
                            font.pixelSize: 12
                            color: Theme.warning
                        }
                    }
                }

                Separator {
                    Layout.leftMargin: 10
                    Layout.rightMargin: 10
                    visible: root.waiting && root.windows.some(Boolean)
                }

                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    Layout.leftMargin: 10
                    Layout.rightMargin: 10
                    text: CodexService.error
                    color: Theme.warning
                    wrapMode: Text.Wrap
                }

                Repeater {
                    model: root.windows.filter(Boolean)

                    delegate: UsageRow {
                        id: detail
                        required property int index
                        required property var modelData

                        text: `${root.windowLabel(modelData)} limit`
                        valueText: `${root.remaining(modelData)} left`
                        valueColor: modelData.usedPercent >= 100 ? Theme.critical : Theme.textSecondary
                        onClicked: popup.detailIndex = index

                        ProgressBar {
                            value: 1 - detail.modelData.usedPercent / 100
                            level: root.meterLevel(detail.modelData)
                            segments: detail.modelData.windowDurationMins === 10080 ? 7 : 1
                            tickPosition: root.resetFraction(detail.modelData)
                            tickOverhang: 3
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.resetText(detail.modelData)
                            font.pixelSize: 12
                            color: Theme.textSecondary
                            wrapMode: Text.Wrap
                        }
                    }
                }

                Separator {
                    Layout.leftMargin: 10
                    Layout.rightMargin: 10
                    visible: resetSection.visible && root.windows.some(Boolean)
                }

                ResetCreditsSection {
                    id: resetSection
                    now: root.now
                    expiryLevel: root.expiryLevel
                    opened: popup.visible && !popup.details
                }

                RefreshControl {
                    Layout.alignment: Qt.AlignRight
                    Layout.rightMargin: 4
                    updatedAt: CodexService.updatedAt
                    refreshing: CodexService.refreshing
                    enabled: CodexService.connected
                    onRefreshRequested: CodexService.refresh(true)
                }
            }
        }
    }
}
