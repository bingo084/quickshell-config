pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Widgets

Rectangle {
    id: root
    color: "#181a1d"
    required property bool checking
    required property bool authenticated
    required property string prompt
    required property string errorMessage
    required property string homePath
    required property string userName
    signal submitted(string response)
    signal edited
    property bool greeter: false
    property bool capsLock: false
    property bool showingPassword
    property real passwordReveal: showingPassword ? 1 : 0
    property real appearance: 0
    property real completion: authenticated ? 1 : 0
    property real rejectOffset

    Component.onCompleted: {
        appearance = 1;
        password.forceActiveFocus();
    }
    onCheckingChanged: {
        if (checking)
            password.clear();
    }
    onErrorMessageChanged: {
        if (errorMessage.length && showingPassword)
            rejected.restart();
    }

    function reveal() {
        showingPassword = true;
        password.forceActiveFocus();
    }

    function submit() {
        if (checking || authenticated || !password.length)
            return;
        submitted(password.text);
        password.clear();
    }

    // Read the keyboard LEDs on entry and after the compositor processes Caps Lock.
    Process {
        id: caps
        command: ["/bin/sh", "-c", "grep -qs '^1$' /sys/class/leds/*::capslock/brightness"]
        running: true
        onExited: code => root.capsLock = code === 0
    }
    Timer {
        id: refreshCaps
        interval: 80
        onTriggered: caps.running = true
    }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape && power.pending) {
            power.reset();
            event.accepted = true;
        }
        if (event.key === Qt.Key_CapsLock)
            refreshCaps.restart();
        if (root.greeter && (event.key === Qt.Key_MonBrightnessUp || event.key === Qt.Key_MonBrightnessDown)) {
            Quickshell.execDetached(["brightnessctl", "-c", "backlight", "-e4", "-n2", "set",
                event.key === Qt.Key_MonBrightnessUp ? "1%+" : "1%-"]);
            event.accepted = true;
        }
    }

    SystemClock {
        id: clock
        // The clock timer pauses during suspend. Tick every second so the lock
        // screen refreshes promptly after wake, even though it only shows minutes.
        precision: SystemClock.Seconds
    }

    AuthWallpaper {
        anchors.fill: parent
        wallpaperSource: root.homePath + "/.cache/wallpaper.jpg"
        clockArea: Qt.rect(clockGroup.x, clockGroup.y, clockGroup.width, clockGroup.height)
        authArea: Qt.rect(authLayout.x, authLayout.y, authLayout.width, authLayout.height)
        completion: root.completion
        opacity: root.appearance
    }

    component ShadowedText: Text {
        layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software && GraphicsInfo.api !== GraphicsInfo.Unknown
        style: layer.enabled ? Text.Normal : Text.Raised
        styleColor: "#99000000"
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#d0000000"
            blurMax: 8
            shadowBlur: 0.28
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 2
        }
    }

    Behavior on appearance {
        NumberAnimation { duration: 310; easing.type: Easing.OutCubic }
    }
    Behavior on passwordReveal {
        NumberAnimation { duration: 260; easing.type: Easing.InOutSine }
    }
    Behavior on completion {
        NumberAnimation { duration: 240; easing.type: Easing.InOutSine }
    }

    SequentialAnimation {
        id: rejected
        NumberAnimation { target: root; property: "rejectOffset"; to: -5; duration: 45 }
        NumberAnimation { target: root; property: "rejectOffset"; to: 4; duration: 75 }
        NumberAnimation { target: root; property: "rejectOffset"; to: 0; duration: 65; easing.type: Easing.OutCubic }
    }

    MouseArea {
        anchors.fill: parent
        enabled: !root.showingPassword
        onClicked: root.reveal()
    }

    ShadowedText {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 24
        readonly property var battery: UPower.displayDevice
        visible: battery.ready && battery.isPresent
        opacity: root.appearance * (1 - root.completion)
        text: (battery.state === UPowerDeviceState.Charging ? "⚡ " : "") + Math.round(battery.percentage * 100) + "%"
        color: "white"
        font.pixelSize: 14
    }

    PowerActions {
        id: power
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 24
        opacity: root.appearance * (1 - root.completion)
        enabled: !root.checking && !root.authenticated
        onFinished: password.forceActiveFocus()
        onSuspending: password.clear()
    }

    Column {
        id: clockGroup
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.height * 0.136
        spacing: -Math.round(clockTime.font.pixelSize * 0.26)
        opacity: root.appearance * (1 - root.completion)
        transform: Translate { y: 8 * (1 - root.appearance) - 6 * root.completion }

        ShadowedText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDate(clock.date, "dddd, MMMM d")
            font.pixelSize: 16
            font.weight: Font.Medium
            color: "#f6f7f8"
        }
        ShadowedText {
            id: clockTime
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(clock.date, "HH:mm")
            font.pixelSize: Math.max(64, Math.min(120, root.height * 0.156))
            font.weight: Font.Normal
            font.letterSpacing: -2
            color: "#fafafa"
        }
    }

    ColumnLayout {
        id: authLayout
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.max(26, root.height * 0.11)
        width: 256
        spacing: 8
        opacity: root.appearance

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 8
            opacity: 1 - root.completion
            ClippingRectangle {
                implicitWidth: 32
                implicitHeight: 32
                radius: width / 2
                color: "transparent"
                visible: avatar.status === Image.Ready
                Image {
                    id: avatar
                    anchors.fill: parent
                    source: root.homePath + "/.face"
                    sourceSize: Qt.size(96, 96)
                    fillMode: Image.PreserveAspectCrop
                }
            }
            ShadowedText {
                text: root.userName
                font.pixelSize: 15
                font.weight: Font.Medium
                color: "#fafafa"
            }
        }

        Item {
            Layout.fillWidth: true
            implicitHeight: 42

            Rectangle {
                anchors.fill: parent
                opacity: root.passwordReveal * (1 - root.completion)
                transform: Translate {
                    x: root.rejectOffset
                    y: 10 * (1 - root.passwordReveal) - 6 * root.completion
                }
                radius: 10
                color: root.errorMessage.length > 0 ? "#79a9534f" : "#92242b33"
                border.color: root.errorMessage.length > 0 ? "#e0ffb0a8" : password.activeFocus ? "#aaffffff" : "#52ffffff"
                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on border.color { ColorAnimation { duration: 140 } }

                Controls.TextField {
                    id: password
                    anchors.left: parent.left
                    anchors.right: unlock.left
                    anchors.verticalCenter: parent.verticalCenter
                    height: parent.height - 2
                    leftPadding: 13
                    rightPadding: 8
                    focus: true
                    readOnly: root.checking || root.authenticated
                    echoMode: TextInput.Password
                    placeholderText: root.prompt
                    color: "white"
                    placeholderTextColor: "#d0edf0f4"
                    font.pixelSize: 14
                    background: Item {}
                    onAccepted: root.showingPassword ? root.submit() : root.reveal()
                    onTextEdited: {
                        if (power.pending)
                            power.reset();
                        root.edited();
                        root.reveal();
                    }
                    KeyNavigation.tab: root.showingPassword ? null : revealButton
                    Keys.priority: Keys.AfterItem
                    Keys.onPressed: event => {
                        if (event.key !== Qt.Key_Tab && event.key !== Qt.Key_Backtab && event.key !== Qt.Key_MonBrightnessUp && event.key !== Qt.Key_MonBrightnessDown)
                            root.reveal();
                    }
                }

                Controls.Button {
                    id: unlock
                    anchors.right: parent.right
                    anchors.rightMargin: 5
                    anchors.verticalCenter: parent.verticalCenter
                    width: 32
                    height: 32
                    padding: 8
                    display: Controls.AbstractButton.IconOnly
                    text: root.greeter ? "Log in" : "Unlock"
                    enabled: root.showingPassword && !root.authenticated && !root.checking && password.length > 0
                    palette.buttonText: "white"
                    icon.color: "white"
                    icon.width: 16
                    icon.height: 16
                    icon.name: root.checking ? "" : "go-next-symbolic"
                    onClicked: root.submit()
                    background: Rectangle {
                        radius: 7
                        color: unlock.down ? "#4dffffff" : unlock.hovered ? "#43ffffff" : "#25ffffff"
                        border.color: unlock.visualFocus ? "#dbffffff" : "transparent"
                        opacity: unlock.enabled ? 1 : 0.45
                    }
                    Controls.BusyIndicator {
                        anchors.centerIn: parent
                        width: 17
                        height: 17
                        padding: 0
                        running: root.checking
                        palette.dark: "#f1f2f3"
                    }
                }
            }
        }

        ShadowedText {
            id: authFeedback
            Layout.alignment: Qt.AlignHCenter
            Layout.minimumHeight: fontMetrics.height
            FontMetrics { id: fontMetrics; font: authFeedback.font }
            opacity: root.passwordReveal * (1 - root.completion)
            text: root.checking ? "Checking…" : root.errorMessage || (root.capsLock ? "⇪ Caps Lock" : "")
            font.pixelSize: 12
            color: root.errorMessage.length > 0 ? "#ffd1c9" : "#e8eaec"
        }
    }

    Controls.Button {
        id: revealButton
        anchors.horizontalCenter: authLayout.horizontalCenter
        anchors.top: authLayout.top
        anchors.topMargin: -6
        anchors.bottom: authLayout.bottom
        anchors.bottomMargin: authFeedback.height + authLayout.spacing + 3
        width: 176
        opacity: root.appearance * Math.max(0, 1 - 2 * root.passwordReveal)
        visible: opacity > 0
        enabled: !root.showingPassword
        hoverEnabled: true
        padding: 0
        text: "Enter password"
        font.pixelSize: 13
        onClicked: root.reveal()
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        contentItem: ShadowedText {
            text: revealButton.text
            font: revealButton.font
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignBottom
            bottomPadding: 10
            color: revealButton.hovered || revealButton.visualFocus ? "#ffffff" : "#eef0f2"
        }
        background: Rectangle {
            radius: 9
            color: "transparent"
            border.color: revealButton.visualFocus ? "#aaffffff" : "transparent"
        }
    }
}
