import QtQuick
import QtQuick.Effects

Item {
    property alias text: label.text
    implicitWidth: label.implicitWidth
    implicitHeight: label.implicitHeight

    // Fade into the wallpaper around the painted text, including elided names.
    RectangularShadow {
        anchors.verticalCenter: label.verticalCenter
        width: label.contentWidth
        height: label.height * 0.55
        radius: height / 2
        blur: 22
        color: "#30000000"
    }

    Text {
        id: label
        width: parent.width
        anchors.verticalCenter: parent.verticalCenter
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: "white"
        elide: Text.ElideRight
        style: Text.Outline
        styleColor: "#48000000"
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#a6000000"
            blurMax: 8
            shadowBlur: 0.45
            shadowVerticalOffset: 1
        }
    }
}
