import QtQuick
import Quickshell.Services.UPower
import qs.components
import qs.config

Item {
    id: root
    required property UPowerDevice device

    readonly property bool available: device.ready && (device.type !== UPowerDeviceType.Battery || device.isPresent)
    readonly property bool charging: device.state === UPowerDeviceState.Charging || device.state === UPowerDeviceState.PendingCharge
    readonly property real fraction: Math.max(0, Math.min(1, device.percentage))
    readonly property color fillColor: {
        if (charging || device.state === UPowerDeviceState.FullyCharged)
            return Theme.dark ? "#66cc92" : "#36895a";
        return fraction <= 0.20 ? Theme.critical : Theme.textPrimary;
    }
    readonly property color outlineColor: fraction === 0 ? fillColor : Qt.alpha(Theme.textPrimary, 0.8)

    implicitWidth: 20
    implicitHeight: implicitWidth
    onChargingChanged: battery.requestPaint()
    onFractionChanged: battery.requestPaint()
    onFillColorChanged: battery.requestPaint()
    onOutlineColorChanged: battery.requestPaint()

    Canvas {
        id: battery
        anchors.fill: parent
        visible: root.available
        onVisibleChanged: if (visible)
            requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            const top = Math.round(height * 0.22);
            const bodyWidth = width - 2;
            const bodyHeight = height - 2 * top;
            ctx.clearRect(0, 0, width, height);
            ctx.strokeStyle = root.outlineColor;
            ctx.lineWidth = 1;
            ctx.beginPath();
            ctx.roundedRect(0.5, top + 0.5, bodyWidth - 1, bodyHeight - 1, 2.5, 2.5);
            ctx.stroke();

            ctx.fillStyle = root.outlineColor;
            ctx.beginPath();
            ctx.roundedRect(bodyWidth, (height - 4) / 2, 2, 4, 1, 1);
            ctx.fill();

            if (root.fraction > 0) {
                const fillWidth = (bodyWidth - 4) * root.fraction;
                ctx.fillStyle = root.fillColor;
                ctx.beginPath();
                ctx.roundedRect(2, top + 2, fillWidth, bodyHeight - 4, Math.min(1.5, fillWidth / 2), 1.5);
                ctx.fill();
            }

            if (root.charging) {
                const x = bodyWidth / 2;
                const y = height / 2;
                const boltHalfHeight = bodyHeight / 2 - 1.4;
                ctx.beginPath();
                ctx.moveTo(x + 1.8, y - boltHalfHeight);
                ctx.lineTo(x - 3.5, y + 0.8);
                ctx.lineTo(x - 0.7, y + 0.8);
                ctx.lineTo(x - 1.8, y + boltHalfHeight);
                ctx.lineTo(x + 3.5, y - 1.1);
                ctx.lineTo(x + 0.7, y - 1.1);
                ctx.closePath();
                ctx.save();
                ctx.globalCompositeOperation = "destination-out";
                ctx.strokeStyle = "black";
                ctx.lineWidth = 2;
                ctx.lineJoin = "round";
                ctx.stroke();
                ctx.restore();
                ctx.fillStyle = Theme.textPrimary;
                ctx.fill();
            }
        }
    }

    Icon {
        anchors.centerIn: parent
        implicitSize: root.implicitWidth
        visible: !root.available
        color: "transparent"
        name: visible ? root.device.iconName || "battery-missing-symbolic" : ""
    }
}
