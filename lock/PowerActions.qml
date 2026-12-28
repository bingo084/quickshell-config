pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import Quickshell.Io

Column {
    id: root
    spacing: 8
    property string pending
    property string failure
    property bool canSuspend
    signal finished
    signal suspending

    function reset() {
        pending = "";
        failure = "";
        timeout.stop();
        finished();
    }

    function request(action: string) {
        if (power.running)
            return;
        if (action !== "suspend" && pending !== action) {
            failure = "";
            pending = action;
            timeout.restart();
            return;
        }
        reset();
        if (action === "suspend")
            suspending();
        power.command = ["systemctl", "--no-ask-password", action];
        power.running = true;
    }

    onEnabledChanged: if (!enabled)
        reset()
    Process {
        command: ["busctl", "call", "org.freedesktop.login1", "/org/freedesktop/login1", "org.freedesktop.login1.Manager", "CanSuspend"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.canSuspend = text.trim() === 's "yes"'
        }
    }
    Timer {
        id: timeout
        interval: 4000
        onTriggered: root.reset()
    }
    Process {
        id: power
        onExited: code => {
            if (code !== 0) {
                root.failure = "Power action unavailable";
                timeout.restart();
            }
        }
    }

    Text {
        anchors.right: parent.right
        color: "white"
        style: Text.Raised
        styleColor: "black"
        font.pixelSize: 13
        text: root.failure || (root.pending ? (root.pending === "reboot" ? "Restart?" : "Power off?") + "  Press again to confirm" : "")
    }
    Row {
        anchors.right: parent.right
        spacing: 8
        Repeater {
            model: [
                {action: "suspend", label: "Sleep", icon: "weather-clear-night-symbolic"},
                {action: "reboot", label: "Restart", icon: "system-reboot-symbolic"},
                {action: "poweroff", label: "Power off", icon: "system-shutdown-symbolic"}
            ]
            Controls.Button {
                id: button
                required property var modelData
                width: 40
                height: 40
                visible: modelData.action !== "suspend" || root.canSuspend
                enabled: !power.running
                text: modelData.label
                display: Controls.AbstractButton.IconOnly
                icon.name: modelData.icon
                icon.color: "white"
                icon.width: 18
                icon.height: 18
                focusPolicy: Qt.TabFocus
                onClicked: root.request(modelData.action)
                background: Rectangle {
                    radius: width / 2
                    color: root.pending === button.modelData.action ? "#c0ad4040" : button.hovered || button.down ? "#99565a60" : "#80242b33"
                    border.color: button.visualFocus ? "white" : "#40ffffff"
                }
            }
        }
    }
}
