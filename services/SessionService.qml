pragma Singleton

import Quickshell
import Quickshell.Io
import qs.components

Singleton {
    id: root
    property var snapshot: null
    readonly property bool ready: snapshot !== null
    readonly property bool locked: snapshot?.locked ?? false
    readonly property bool sleeping: snapshot?.sleeping ?? false
    readonly property list<string> inhibited: snapshot?.inhibited ?? ["idle", "sleep"]
    readonly property bool sleepDelay: snapshot?.sleepDelay ?? false
    signal lockRequested
    signal resumed(slept: bool)

    function enableSleepDelay() {
        monitor.write(JSON.stringify({
            action: "enable-delay"
        }) + "\n");
    }

    function sleepReady() {
        monitor.write(JSON.stringify({
            action: "sleep-ready"
        }) + "\n");
    }

    Process {
        id: monitor
        command: ["python", Quickshell.shellPath("scripts/session-monitor.py")]
        running: true
        autoRestart: true
        stdinEnabled: true
        onRunningChanged: {
            if (!running)
                root.snapshot = null;
        }
        stdout: SplitParser {
            onRead: line => {
                const message = JSON.parse(line);
                switch (message.event) {
                case "state":
                    root.snapshot = message;
                    break;
                case "lock":
                    root.lockRequested();
                    break;
                case "resumed":
                    root.resumed(message.slept);
                    break;
                }
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn(line)
        }
    }
}
