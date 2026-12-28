//@ pragma Env QT_IM_MODULES = compose
//@ pragma IconTheme MoreWaita
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Greetd

ShellRoot {
    id: root
    readonly property string userName: "bingo"
    property string pendingResponse
    property string errorMessage
    property string prompt
    property bool authenticated

    Component.onCompleted: {
        Quickshell.watchFiles = false;
        if (!Greetd.available) {
            console.error("Start the greeter through greetd");
            Qt.callLater(Qt.quit);
        }
    }

    function submit(response: string) {
        errorMessage = "";
        if (prompt) {
            prompt = "";
            Greetd.respond(response);
        } else if (Greetd.state === GreetdState.Inactive) {
            pendingResponse = response;
            Greetd.createSession(userName);
        }
    }

    function fail(message: string) {
        finish.stop();
        pendingResponse = "";
        prompt = "";
        authenticated = false;
        errorMessage = message;
    }

    Connections {
        target: Greetd
        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (!responseRequired) {
                if (error)
                    root.errorMessage = message;
                return;
            }
            const response = root.pendingResponse;
            root.pendingResponse = "";
            if (response && !echoResponse)
                Greetd.respond(response);
            else
                root.prompt = message || "Password";
        }
        function onAuthFailure(message) {
            root.fail("Authentication failed");
        }
        function onError(error) {
            root.fail("Login unavailable");
        }
        function onReadyToLaunch() {
            root.pendingResponse = "";
            root.authenticated = true;
            finish.start();
        }
    }

    Timer {
        id: finish
        interval: 240
        onTriggered: Greetd.launch(["systemd-cat", "-t", "niri-session", "niri-session"])
    }

    FloatingWindow {
        visible: Greetd.available
        color: "#181a1d"
        AuthScreen {
            anchors.fill: parent
            greeter: true
            userName: root.userName
            homePath: "/home/" + userName
            checking: !root.authenticated && !root.prompt && Greetd.state !== GreetdState.Inactive
            authenticated: root.authenticated
            errorMessage: root.errorMessage
            prompt: root.prompt || "Password"
            onSubmitted: response => root.submit(response)
            onEdited: root.errorMessage = ""
        }
    }
}
