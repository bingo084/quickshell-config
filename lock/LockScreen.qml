pragma ComponentBehavior: Bound

import QtCore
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
    signal submitted(string response)
    signal edited
    readonly property string homePath: StandardPaths.writableLocation(StandardPaths.HomeLocation)
    property bool capsLock: false
    property bool showingPassword
    property real passwordReveal: showingPassword ? 1 : 0
    property real appearance: 0
    property real controlsAppearance: 0
    readonly property real controlsOffset: 10 * (1 - controlsAppearance)
    property real completion: authenticated ? 1 : 0
    property real rejectOffset

    FileView {
        path: root.homePath + "/.config/quickshell/config/colors.json"
        blockLoading: true
        onLoaded: {
            try {
                root.color = JSON.parse(text()).surface_container_dark ?? root.color;
            } catch (error) {
                // Matugen may be rewriting the palette during startup.
            }
        }
    }

    Component.onCompleted: password.forceActiveFocus()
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
    }

    SystemClock {
        id: clock
        // The clock timer pauses during suspend. Tick every second so the lock
        // screen refreshes promptly after wake, even though it only shows minutes.
        precision: SystemClock.Seconds
    }

    Image {
        anchors.fill: parent
        sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
        fillMode: Image.PreserveAspectCrop
        // Set the source once the target size is known to avoid a second decode.
        Component.onCompleted: source = root.homePath + "/.cache/wallpaper/current.jpg"
    }

    ParallelAnimation {
        running: true
        NumberAnimation { target: root; property: "appearance"; to: 1; duration: 340; easing.type: Easing.OutCubic }
        SequentialAnimation {
            PauseAnimation { duration: 65 }
            NumberAnimation { target: root; property: "controlsAppearance"; to: 1; duration: 320; easing.type: Easing.OutCubic }
        }
    }

    component ShadowedText: Text {
        style: Text.Raised
        styleColor: "#80000000"
        layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software && GraphicsInfo.api !== GraphicsInfo.Unknown
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#ce000000"
            blurMax: 12
            shadowBlur: 0.65
            shadowVerticalOffset: 0.5
        }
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
        font.pixelSize: 16
    }

    PowerActions {
        id: power
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 24
        anchors.bottomMargin: 24 - root.controlsOffset
        opacity: root.controlsAppearance * (1 - root.completion)
        enabled: !root.checking && !root.authenticated
        onFinished: password.forceActiveFocus()
        onSuspending: password.clear()
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(root.height * 0.12)
        spacing: -11
        opacity: root.appearance * (1 - root.completion)
        transform: Translate { y: 8 * (1 - root.appearance) - 6 * root.completion }

        ShadowedText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDate(clock.date, "dddd, MMMM d")
            font.pixelSize: 20
            font.weight: Font.Medium
            color: "#f6f7f8"
        }
        ShadowedText {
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
        anchors.bottomMargin: Math.max(26, Math.round(root.height * 0.05)) - root.controlsOffset
        width: 256
        spacing: 8
        opacity: root.controlsAppearance

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 8
            opacity: 1 - root.completion
            ClippingRectangle {
                implicitWidth: 36
                implicitHeight: 36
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
                text: Quickshell.env("USER")
                font.pixelSize: 18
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
                    x: root.rejectOffset + 9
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
                    font.pixelSize: 16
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
                        if (event.key !== Qt.Key_Tab && event.key !== Qt.Key_Backtab)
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
                    text: "Unlock"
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
            font.pixelSize: 14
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
        opacity: root.controlsAppearance * Math.max(0, 1 - 2 * root.passwordReveal)
        visible: opacity > 0
        enabled: !root.showingPassword
        hoverEnabled: true
        padding: 0
        text: "Enter password"
        font.pixelSize: 15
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
