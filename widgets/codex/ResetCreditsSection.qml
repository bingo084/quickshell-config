pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import qs.components
import qs.config
import qs.services
import "Credits.mjs" as Credits

ColumnLayout {
    id: resetSection
    required property date now
    required property int expiryLevel
    required property bool opened
    property bool expanded: false
    property string selectedId
    readonly property bool canReset: CodexService.connected && !CodexService.refreshing && !CodexService.resetting
    readonly property var groups: {
        const groups = new Map();
        for (const credit of CodexService.availableResetCredits) {
            const title = credit.title ?? "";
            if (!groups.has(title))
                groups.set(title, []);
            groups.get(title).push(credit);
        }
        return Array.from(groups, ([title, credits]) => ({
                    title,
                    credits
                }));
    }
    visible: CodexService.resetCredits != null
    spacing: 4

    onOpenedChanged: {
        if (!opened) {
            selectedId = "";
            CodexService.resetResult = null;
        }
    }

    Connections {
        target: CodexService
        function onResetResultChanged() {
            if (CodexService.resetResult?.outcome)
                resetSection.selectedId = "";
        }
    }

    UsageRow {
        text: "Usage limit resets"
        valueText: `${CodexService.resetCredits?.availableCount ?? 0} available`
        valueColor: Theme.levelColor(resetSection.expiryLevel, Theme.textSecondary)
        expanded: resetSection.expanded
        opacity: 1
        enabled: CodexService.availableResetCredits.length > 0
        onClicked: resetSection.expanded = !resetSection.expanded
    }

    Repeater {
        model: resetSection.groups

        delegate: ColumnLayout {
            id: creditGroup
            required property var modelData

            visible: resetSection.expanded
            spacing: 0
            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 10
                Layout.rightMargin: 10
                Layout.topMargin: 4
                Layout.bottomMargin: 2
                visible: text !== ""
                text: creditGroup.modelData.title
                font.pixelSize: 12
                font.weight: Font.Medium
                color: Theme.textPrimary
                wrapMode: Text.Wrap
            }

            Repeater {
                model: creditGroup.modelData.credits

                delegate: ColumnLayout {
                    id: creditRow
                    required property var modelData
                    readonly property int expiryLevel: Credits.expiryLevel(modelData, resetSection.now)
                    readonly property bool confirming: resetSection.selectedId === modelData.id

                    spacing: 6

                    UsageRow {
                        text: creditRow.modelData.expiresAt == null ? "No expiration" : "Expires " + Qt.formatDateTime(new Date(creditRow.modelData.expiresAt * 1000), ClockService.dateTimeFormat)
                        font.pixelSize: 12
                        font.weight: Font.Normal
                        labelColor: Theme.levelColor(creditRow.expiryLevel, Theme.textSecondary)
                        expanded: creditRow.confirming
                        enabled: !CodexService.resetting
                        onClicked: {
                            if (!creditRow.confirming)
                                CodexService.resetResult = null;
                            resetSection.selectedId = creditRow.confirming ? "" : creditRow.modelData.id;
                        }
                    }

                    WrapperRectangle {
                        Layout.fillWidth: true
                        visible: creditRow.confirming
                        margin: 12
                        radius: 5
                        color: Theme.controlBackground

                        ColumnLayout {
                            spacing: 8
                            Text {
                                text: "Use this reset?"
                                color: Theme.textPrimary
                            }
                            Text {
                                Layout.fillWidth: true
                                visible: text !== ""
                                text: creditRow.modelData.description ?? ""
                                wrapMode: Text.Wrap
                                font.pixelSize: 12
                                color: Theme.textSecondary
                            }
                            RowLayout {
                                Layout.fillWidth: false
                                Layout.alignment: Qt.AlignRight
                                spacing: 6
                                uniformCellSizes: true
                                Button {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: implicitWidth
                                    text: "Cancel"
                                    enabled: !CodexService.resetting
                                    onClicked: resetSection.selectedId = ""
                                }
                                Button {
                                    id: resetButton
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: Math.ceil(resetLabelMetrics.advanceWidth) + leftPadding + rightPadding
                                    text: CodexService.resetting ? "Resetting…" : "Use reset"
                                    variant: Button.Accent
                                    enabled: resetSection.canReset
                                    onClicked: CodexService.useReset(creditRow.modelData.id)

                                    TextMetrics {
                                        id: resetLabelMetrics
                                        font: resetButton.font
                                        text: "Resetting…"
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Text {
        Layout.fillWidth: true
        Layout.leftMargin: 10
        Layout.rightMargin: 10
        visible: CodexService.resetResult != null
        text: CodexService.resetResult?.error ?? ({
                reset: "Usage limits reset.",
                alreadyRedeemed: "This reset was already used. Usage limits refreshed.",
                nothingToReset: "No usage limit is eligible for a reset right now.",
                noCredit: "No reset credits are available."
            })[CodexService.resetResult?.outcome] ?? ""
        wrapMode: Text.Wrap
        font.pixelSize: 12
        color: CodexService.resetResult?.error || CodexService.resetResult?.outcome === "noCredit" ? Theme.warning : Theme.textSecondary
    }
}
