import QtQuick
import Quickshell
import qs.services

Scope {
    id: root
    property var displayTasks: Promise.resolve()
    property var locking: null

    Component.onCompleted: {
        if (SessionService.ready)
            SessionService.enableSleepDelay();
    }

    PersistentProperties {
        id: state
        reloadableId: "idle-actions"
        property real brightness: -1
        property string device

        onLoaded: {
            if (brightness >= 0)
                root.enqueueDisplay(() => root.undim()).catch(root.reportError);
        }
    }

    function reportError(error) {
        console.warn("Idle:", error.message);
    }

    function enqueueDisplay(work): var {
        const task = displayTasks.then(work);
        displayTasks = task.catch(() => {});
        return task;
    }

    function dim(): var {
        if (state.brightness >= 0 || !BrightnessService.available)
            return Promise.resolve();
        state.device = BrightnessService.device;
        state.brightness = BrightnessService.current;
        return CommandService.run(["brightnessctl", "-d", state.device, "set", String(Math.min(state.brightness, 10))]);
    }

    function undim(): var {
        if (state.brightness < 0)
            return Promise.resolve();
        return CommandService.run(["brightnessctl", "-d", state.device, "set", String(state.brightness)]).then(() => state.brightness = -1);
    }

    function dpmsOff(): var {
        return CommandService.run(["niri", "msg", "action", "power-off-monitors"]);
    }

    function dpmsOn(): var {
        return CommandService.run(["niri", "msg", "action", "power-on-monitors"]).then(() => undim());
    }

    function lock(): var {
        if (!SessionService.ready)
            return Promise.reject(new Error("Session state is unavailable"));
        if (SessionService.locked)
            return Promise.resolve();
        if (locking)
            return locking.promise;
        const request = {};
        request.promise = new Promise((resolve, reject) => {
            request.resolve = resolve;
            request.reject = reject;
        });
        locking = request;
        lockTimeout.restart();
        // Let the locker survive a restart of the Bar's systemd service.
        Quickshell.execDetached(["niri", "msg", "action", "spawn", "--", "qs", "--no-duplicate", "--path", Quickshell.shellPath("lock/shell.qml")]);
        return request.promise;
    }

    function finishLock(error = null) {
        if (!locking)
            return;
        const request = locking;
        locking = null;
        lockTimeout.stop();
        if (error)
            request.reject(error);
        else
            request.resolve();
    }

    function execute(action: int, isCurrent): var {
        const current = () => !isCurrent || (isCurrent() && IdleService.idleAllowed && !IdleService.isStopped(action));
        const turnsOffDisplay = action === IdleService.DisplayOff || IdleService.times[IdleService.DisplayOff] === IdleService.times[action];
        const display = turnsOffDisplay ? enqueueDisplay(() => {
            if (!current())
                return;
            return dpmsOff().then(() => {
                if (current())
                    IdleService.complete(IdleService.DisplayOff);
            });
        }) : Promise.resolve();
        return display.then(() => {
            if (action < IdleService.Lock || !current())
                return;
            return lock();
        }).then(() => {
            if (action !== IdleService.Sleep || !current())
                return;
            if (!SessionService.locked || !SessionService.sleepDelay || SessionService.inhibited.includes("sleep"))
                return;
            return CommandService.run(["systemctl", "suspend"]);
        });
    }

    Connections {
        target: IdleService

        function onDimRequested(dimmed: bool) {
            root.enqueueDisplay(() => dimmed ? root.dim() : root.undim()).catch(root.reportError);
        }

        function onActionRequested(action: int, isCurrent: var) {
            root.execute(action, isCurrent).catch(root.reportError);
        }

        function onResumed() {
            root.enqueueDisplay(() => root.dpmsOn()).catch(root.reportError);
        }
    }

    Connections {
        target: SessionService

        function onReadyChanged() {
            if (SessionService.ready)
                SessionService.enableSleepDelay();
            else
                root.finishLock(new Error("Session monitor disconnected"));
        }

        function onLockRequested() {
            root.lock().catch(root.reportError);
        }

        function onLockedChanged() {
            if (SessionService.locked) {
                IdleService.complete(IdleService.Lock);
                root.finishLock();
            }
        }

        function onSleepingChanged() {
            if (SessionService.sleeping)
                root.lock().then(() => SessionService.sleepReady()).catch(root.reportError);
        }

        function onResumed(slept: bool) {
            if (slept)
                IdleService.complete(IdleService.Sleep);
            root.enqueueDisplay(() => root.dpmsOn()).catch(root.reportError);
        }
    }

    Timer {
        id: lockTimeout
        interval: 10000
        onTriggered: root.finishLock(new Error("Timed out waiting for the session to lock"))
    }
}
