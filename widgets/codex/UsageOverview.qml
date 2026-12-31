pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import qs.components
import qs.config
import qs.services
import "../../services/QuotaHistory.mjs" as History

Flickable {
    id: root
    required property var windows
    required property date now
    required property int expiryLevel
    required property bool opened
    readonly property bool waiting: CodexService.waiting.length > 0
    readonly property bool hasAccount: CodexService.account != null || CodexService.provider != null
    signal showDetails(int index)
    signal prepareDetails(int index)

    spacing: 4

    function resetText(window) {
        if (window?.resetsAt == null)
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
        visible: root.hasAccount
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
        visible: root.hasAccount && (root.waiting || root.windows.length > 0)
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
        visible: root.waiting && root.windows.length > 0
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
        model: root.windows.length

        delegate: UsageRow {
            id: detail
            required property int index
            readonly property var quota: root.windows[index]

            text: `${History.windowLabel(quota?.windowDurationMins)} limit`
            valueText: quota ? `${100 - quota.usedPercent}% left` : "-- left"
            valueColor: quota?.usedPercent >= 100 ? Theme.critical : Theme.textSecondary
            onPressed: root.prepareDetails(index)
            onClicked: root.showDetails(index)

            Timer {
                interval: 60
                running: root.opened && detail.hovered
                onTriggered: root.prepareDetails(detail.index)
            }

            QuotaMeter {
                quota: detail.quota
                now: root.now
                segments: detail.quota?.windowDurationMins === 10080 ? 7 : 1
                tickOverhang: 3
            }

            Text {
                Layout.fillWidth: true
                text: root.resetText(detail.quota)
                font.pixelSize: 12
                color: Theme.textSecondary
                wrapMode: Text.Wrap
            }
        }
    }

    Separator {
        Layout.leftMargin: 10
        Layout.rightMargin: 10
        visible: resetSection.visible && root.windows.length > 0
    }

    ResetCreditsSection {
        id: resetSection
        now: root.now
        expiryLevel: root.expiryLevel
        opened: root.opened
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
