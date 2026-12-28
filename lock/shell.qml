//@ pragma Env QT_IM_MODULES = compose
//@ pragma IconTheme MoreWaita
pragma ComponentBehavior: Bound

import QtCore
import QtQuick
import Quickshell
import Quickshell.Services.Pam
import Quickshell.Wayland

ShellRoot {
    id: root
    property string pendingResponse
    property string errorMessage
    property bool authenticated
    readonly property bool checking: pam.active && !pam.responseRequired

    function submit(response: string) {
        if (!lock.secure || authenticated || checking || !response.length)
            return;
        errorMessage = "";
        if (pam.responseRequired) {
            pam.respond(response);
        } else {
            pendingResponse = response;
            if (!pam.start()) {
                pendingResponse = "";
                errorMessage = "Authentication unavailable";
            }
        }
    }

    Component.onCompleted: {
        Quickshell.watchFiles = false;
        lock.locked = true;
    }

    PamContext {
        id: pam
        // The password-login stack also unlocks the GNOME login keyring.
        config: "login"

        onPamMessage: {
            if (responseRequired && root.pendingResponse.length) {
                respond(root.pendingResponse);
                root.pendingResponse = "";
            }
        }

        onCompleted: result => {
            root.pendingResponse = "";
            if (result === PamResult.Success) {
                root.authenticated = true;
                finish.start();
            } else {
                root.errorMessage = result === PamResult.Failed ? "Incorrect password" : result === PamResult.MaxTries ? "Too many attempts" : "Authentication unavailable";
            }
        }
    }

    Timer {
        id: finish
        interval: 240
        onTriggered: {
            lock.locked = false;
            Qt.quit();
        }
    }

    WlSessionLock {
        id: lock

        WlSessionLockSurface {
            AuthScreen {
                userName: Quickshell.env("USER")
                homePath: StandardPaths.writableLocation(StandardPaths.HomeLocation)
                anchors.fill: parent
                checking: root.checking
                authenticated: root.authenticated
                errorMessage: root.errorMessage
                prompt: pam.responseRequired ? pam.message : "Password"
                onSubmitted: response => root.submit(response)
                onEdited: root.errorMessage = ""
            }
        }
    }
}
