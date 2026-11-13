#!/usr/bin/env python3
"""Forward logind session events and coordinate the sleep delay over stdio."""

import json
import os
import signal
import sys
import time

import gi

gi.require_version("Gio", "2.0")
gi.require_version("GLibUnix", "2.0")
from gi.repository import Gio, GLib, GLibUnix


DESTINATION = "org.freedesktop.login1"
MANAGER_PATH = "/org/freedesktop/login1"
MANAGER_INTERFACE = "org.freedesktop.login1.Manager"
SESSION_INTERFACE = "org.freedesktop.login1.Session"


class SessionMonitor:
    def __init__(self):
        self.loop = GLib.MainLoop()
        self.bus = Gio.bus_get_sync(Gio.BusType.SYSTEM)
        self.manager = self.proxy(MANAGER_PATH, MANAGER_INTERFACE)
        session_path = self.manager.call_sync(
            "GetSession", GLib.Variant("(s)", (os.environ.get("XDG_SESSION_ID") or "auto",)),
            Gio.DBusCallFlags.NONE, 5000, None,
        ).unpack()[0]
        self.session = self.proxy(session_path, SESSION_INTERFACE)
        self.owner = self.manager.get_name_owner()
        self.sleeping = self.manager.get_cached_property("PreparingForSleep").unpack()
        self.sleep_clock = self.suspend_offset() if self.sleeping else None
        self.manage_sleep = False
        self.delay_fd = None
        self.last_snapshot = None
        self.buffer = b""
        self.exit_code = 0
        self.manager.connect("g-properties-changed", self.properties_changed)
        self.session.connect("g-properties-changed", self.properties_changed)
        self.manager.connect("g-signal", self.manager_signal)
        self.session.connect("g-signal", self.session_signal)
        self.manager.connect("notify::g-name-owner", self.owner_changed)
        self.bus.connect("closed", lambda *_: self.fail("System bus disconnected"))
        os.set_blocking(sys.stdin.fileno(), False)
        GLib.io_add_watch(sys.stdin.fileno(), GLib.IOCondition.IN | GLib.IOCondition.HUP, self.read)
        for signum in (signal.SIGINT, signal.SIGTERM):
            GLibUnix.signal_add(GLib.PRIORITY_DEFAULT, signum, self.stop)

    def proxy(self, path, interface):
        return Gio.DBusProxy.new_sync(
            self.bus, Gio.DBusProxyFlags.DO_NOT_AUTO_START, None,
            DESTINATION, path, interface, None,
        )

    def emit(self, event, **values):
        print(json.dumps({"event": event, **values}), flush=True)

    def publish(self):
        inhibited = set()
        for name in ("BlockInhibited", "BlockWeakInhibited"):
            value = self.manager.get_cached_property(name)
            if value is not None:
                inhibited.update(filter(None, value.unpack().split(":")))
        snapshot = {
            "locked": self.session.get_cached_property("LockedHint").unpack(),
            "sleeping": self.sleeping,
            "inhibited": sorted(inhibited),
            "sleepDelay": self.delay_fd is not None,
        }
        if snapshot != self.last_snapshot:
            self.emit("state", **snapshot)
            self.last_snapshot = snapshot

    def properties_changed(self, *_):
        self.publish()

    def manager_signal(self, proxy, sender, name, parameters):
        if name != "PrepareForSleep":
            return
        self.sleeping = parameters.unpack()[0]
        try:
            if self.sleeping:
                self.sleep_clock = self.suspend_offset()
            if not self.sleeping and self.manage_sleep:
                self.hold_delay()
            self.publish()
            if not self.sleeping:
                slept = self.sleep_clock is not None and self.suspend_offset()[0] > self.sleep_clock[1]
                self.sleep_clock = None
                self.emit("resumed", slept=slept)
        except (GLib.Error, OSError) as error:
            self.fail(error)

    @staticmethod
    def suspend_offset():
        # Bound the clock offset so scheduling between reads cannot look like sleep.
        before = time.monotonic_ns()
        boot = time.clock_gettime_ns(time.CLOCK_BOOTTIME)
        after = time.monotonic_ns()
        return boot - after, boot - before

    def session_signal(self, proxy, sender, name, parameters):
        if name == "Lock":
            self.emit("lock")

    def owner_changed(self, *_):
        if self.manager.get_name_owner() != self.owner:
            self.fail("Logind service changed")

    def hold_delay(self):
        if self.delay_fd is not None:
            return
        result, descriptors = self.manager.call_with_unix_fd_list_sync(
            "Inhibit", GLib.Variant("(ssss)", ("sleep", "Quickshell", "Lock before sleep", "delay")),
            Gio.DBusCallFlags.NONE, 5000, None, None,
        )
        self.delay_fd = descriptors.get(result.unpack()[0])

    def release_delay(self):
        if self.delay_fd is not None:
            os.close(self.delay_fd)
            self.delay_fd = None

    def read(self, fd, condition):
        chunk = os.read(fd, 4096)
        if not chunk:
            return self.stop()
        self.buffer += chunk
        while b"\n" in self.buffer:
            line, self.buffer = self.buffer.split(b"\n", 1)
            try:
                action = json.loads(line)["action"]
                if action == "enable-delay":
                    self.manage_sleep = True
                    if not self.sleeping:
                        self.hold_delay()
                elif action == "sleep-ready" and self.sleeping:
                    self.release_delay()
                self.publish()
            except (GLib.Error, OSError, ValueError, KeyError, TypeError) as error:
                self.fail(error)
                return False
        return True

    def fail(self, error):
        print(f"Session monitor: {error}", file=sys.stderr, flush=True)
        self.exit_code = 1
        self.stop()

    def stop(self):
        self.loop.quit()
        return False

    def run(self):
        try:
            self.publish()
            self.loop.run()
        finally:
            self.release_delay()
        return self.exit_code


if __name__ == "__main__":
    try:
        sys.exit(SessionMonitor().run())
    except (GLib.Error, OSError) as error:
        print(f"Session monitor: {error}", file=sys.stderr)
        sys.exit(1)
