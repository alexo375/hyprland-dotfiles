#!/usr/bin/env python3
"""Lightweight D-Bus notification daemon that forwards notifications to Waybar island."""

import json
import os
import re
import signal
import subprocess
import time

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

SHM_NOTIFY_FILE = "/dev/shm/waybar_notification.json"
SHM_ACTIVE_FILE = "/dev/shm/waybar_notification_active"

IGNORE_SUMMARY_RE = re.compile(r"^(Brightness|Volume|Muted|Mic Muted|Mic Unmuted)")
IGNORE_APP_RE = re.compile(r"^(Media|playerctl|Bluetooth|bluetooth|blueman.*)$")
IGNORE_AGY_RE = re.compile(r"(antigravity|agy)", re.IGNORECASE)

URGENCY_MAP = {0: "Low", 1: "Normal", 2: "Critical"}


class NotificationDaemon(dbus.service.Object):
    """Implements org.freedesktop.Notifications to feed Waybar center_status.py."""

    def __init__(self, bus: dbus.SessionBus, object_path: str) -> None:
        super().__init__(bus, object_path)
        self._next_id = 1

    @dbus.service.method(
        "org.freedesktop.Notifications",
        in_signature="susssasa{sv}i",
        out_signature="u",
    )
    def Notify(
        self,
        app_name: str,
        replaces_id: int,
        app_icon: str,
        summary: str,
        body: str,
        actions: list,
        hints: dict,
        expire_timeout: int,
    ) -> int:
        nid = int(replaces_id) if replaces_id else self._next_id
        if not replaces_id:
            self._next_id += 1

        app = str(app_name)
        sum_text = str(summary)
        body_text = str(body)

        if (
            IGNORE_SUMMARY_RE.match(sum_text)
            or IGNORE_APP_RE.match(app)
            or IGNORE_AGY_RE.search(app)
            or IGNORE_AGY_RE.search(sum_text)
        ):
            return nid

        urgency_val = int(hints.get("urgency", 1)) if "urgency" in hints else 1
        urgency = URGENCY_MAP.get(urgency_val, "Normal")

        data = {
            "app": app,
            "summary": sum_text.replace("\n", " "),
            "body": body_text,
            "urgency": urgency,
            "id": str(nid),
            "timestamp": time.time(),
        }

        with open(SHM_NOTIFY_FILE, "w", encoding="utf-8") as f:
            json.dump(data, f)

        with open(SHM_ACTIVE_FILE, "a", encoding="utf-8"):
            os.utime(SHM_ACTIVE_FILE, None)

        subprocess.run(
            ["pkill", "-SIGUSR1", "-f", "center_status.py"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
        return nid

    @dbus.service.method("org.freedesktop.Notifications", in_signature="u", out_signature="")
    def CloseNotification(self, id: int) -> None:
        return None

    @dbus.service.method("org.freedesktop.Notifications", in_signature="", out_signature="as")
    def GetCapabilities(self) -> list[str]:
        return ["body", "body-markup"]

    @dbus.service.method("org.freedesktop.Notifications", in_signature="", out_signature="ssss")
    def GetServerInformation(self) -> tuple[str, str, str, str]:
        return ("waybar-notify-daemon", "hyprland-dotfiles", "1.0", "1.2")


def main() -> None:
    signal.signal(signal.SIGINT, signal.SIG_DFL)
    signal.signal(signal.SIGTERM, signal.SIG_DFL)

    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    bus = dbus.SessionBus()
    _bus_name = dbus.service.BusName(
        "org.freedesktop.Notifications",
        bus,
        allow_replacement=True,
        replace_existing=True,
    )
    _daemon = NotificationDaemon(bus, "/org/freedesktop/Notifications")

    GLib.MainLoop().run()


if __name__ == "__main__":
    main()
