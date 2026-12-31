pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config

Button {
    id: root
    default property alias details: body.data
    property string valueText
    property color valueColor: Theme.textSecondary
    property color labelColor: Theme.textPrimary
    property bool expanded: false

    Layout.fillWidth: true
    horizontalPadding: 10
    verticalPadding: 8
    radius: 6
    hoverEnabled: true
    font.weight: Font.Medium

    contentItem: ColumnLayout {
        id: body
        spacing: 7

        RowLayout {
            spacing: 7
            Text {
                Layout.fillWidth: true
                text: root.text
                font: root.font
                color: root.labelColor
                elide: Text.ElideRight
            }
            Text {
                visible: text !== ""
                text: root.valueText
                color: root.valueColor
                font.pixelSize: 12
            }
            Text {
                visible: root.enabled
                text: "›"
                rotation: root.expanded ? 90 : 0
                font.pixelSize: 17
                color: Theme.textSecondary
            }
        }
    }
}
