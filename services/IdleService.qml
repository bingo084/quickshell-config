pragma ComponentBehavior: Bound
pragma Singleton

import QtQml
import QtQml.Models
import Quickshell
import Quickshell.Wayland
import qs.services

Singleton {
    id: root
    enum Action {
        DisplayOff,
        Lock,
        Sleep
    }

    signal dimRequested(dim: bool)
    signal actionRequested(action: int, isCurrent: var)
    signal resumed

    // Minutes since the last activity, in action order.
    readonly property list<int> defaults: [10, 15, 20]
    readonly property int maximumMinutes: 480
    readonly property list<int> times: state.times
    readonly property int stopAt: state.stopAt
    readonly property int delayed: times.findIndex((time, index) => time > defaults[index])
    readonly property bool modified: stopAt >= 0 || times.some((time, index) => time !== defaults[index])
    readonly property bool idleAllowed: SessionService.ready && SessionService.sleepDelay && !SessionService.sleeping && !SessionService.inhibited.includes("idle")
    property bool awaitingInput

    PersistentProperties {
        id: state
        reloadableId: "idle"
        property list<int> times: root.defaults.slice()
        property int stopAt: -1
        property int completed: -1
    }

    function isStopped(action: int): bool {
        return stopAt >= 0 && action >= stopAt;
    }

    function minimumMinutes(action: int): int {
        return action > 0 ? times[action - 1] : 1;
    }

    function setTime(action: int, minutes: int) {
        const next = times.slice();
        next[action] = Math.max(minimumMinutes(action), Math.min(maximumMinutes, minutes));
        for (let index = action + 1; index < next.length; index++)
            next[index] = Math.max(next[index], next[index - 1]);
        state.times = next;
        state.completed = -1;
        if (stopAt === action)
            state.stopAt = -1;
    }

    function toggleNever(action: int) {
        state.stopAt = stopAt === action ? -1 : action;
        state.completed = -1;
    }

    function cycleNever() {
        if (stopAt === IdleService.DisplayOff) {
            restore();
            return;
        }
        toggleNever(stopAt < 0 ? IdleService.Sleep : stopAt - 1);
    }

    function restore() {
        state.times = defaults.slice();
        state.stopAt = -1;
        state.completed = -1;
    }

    function requestAction(action: int, isCurrent = null) {
        awaitingInput = true;
        actionRequested(action, isCurrent);
    }

    function complete(action: int) {
        state.completed = Math.max(state.completed, action);
    }

    function resume() {
        awaitingInput = false;
        resumed();
        if (state.completed < 0)
            return;
        const next = times.map((time, index) => index <= state.completed ? defaults[index] : time);
        for (let index = 1; index < next.length; index++)
            next[index] = Math.max(next[index], next[index - 1]);
        state.times = next;
        if (stopAt >= 0 && stopAt <= state.completed)
            state.stopAt = -1;
        state.completed = -1;
    }

    Instantiator {
        model: root.idleAllowed && !root.isStopped(IdleService.DisplayOff) ? [root.times[IdleService.DisplayOff] * 60 - 30] : []

        IdleMonitor {
            required property int modelData

            timeout: modelData
            onIsIdleChanged: root.dimRequested(isIdle)
            Component.onDestruction: {
                if (isIdle)
                    root.dimRequested(false);
            }
        }
    }

    Instantiator {
        model: root.idleAllowed ? root.times.map(minutes => minutes * 60) : []

        IdleMonitor {
            required property int index
            required property int modelData
            property var request: null

            enabled: !root.isStopped(index) && (index !== IdleService.Sleep || !SessionService.inhibited.includes("sleep"))
            timeout: modelData
            onIsIdleChanged: {
                if (request)
                    request.active = false;
                if (isIdle) {
                    const pending = {
                        active: true
                    };
                    request = pending;
                    root.requestAction(index, () => pending.active);
                }
            }
            Component.onDestruction: {
                if (request)
                    request.active = false;
            }
        }
    }

    IdleMonitor {
        enabled: state.completed >= 0 || root.awaitingInput
        respectInhibitors: false
        onIsIdleChanged: {
            if (enabled && !isIdle)
                root.resume();
        }
    }
}
