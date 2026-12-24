//@ pragma ShellId shell
//@ pragma StateDir $BASE/quickshell
//@ pragma NativeTextRendering

import QtQuick
import Quickshell
import Quickshell.Io
import qs.bar
import qs.notifications
import qs.services

ShellRoot {
    // The installed config only changes on rebuild, which restarts the service
    Component.onCompleted: Quickshell.watchFiles = Quickshell.env("QS_CONFIG") !== null

    Variants {
        model: Quickshell.screens

        Bar {}
    }

    Popups {}
    BatteryWarnings {}
    OsdWindow {}

    // qs -c shell ipc call <target> <function> [args]

    IpcHandler {
        target: "bar"

        function toggle(): void {
            BarState.setHidden(Panels.focusedScreen, !BarState.isHidden(Panels.focusedScreen));
        }
    }

    IpcHandler {
        target: "launcher"

        function apps(): void {
            Panels.toggleLauncher("apps");
        }

        function windows(): void {
            Panels.toggleLauncher("windows");
        }
    }

    IpcHandler {
        target: "control"

        function toggle(): void {
            Panels.togglePinnedControl(Panels.focusedScreen);
        }
    }

    IpcHandler {
        target: "pomodoro"

        function toggle(): void {
            Pomodoro.toggle();
        }

        function skip(): void {
            Pomodoro.skip();
        }

        function stop(): void {
            Pomodoro.stop();
        }
    }

    IpcHandler {
        target: "theme"

        function set(mode: string): void {
            Theme.set(mode);
        }
    }

    IpcHandler {
        target: "notifs"

        function pause(): void {
            Notifs.paused = true;
        }

        function resume(): void {
            Notifs.paused = false;
        }

        function dnd(): bool {
            return Notifs.dnd = !Notifs.dnd;
        }
    }

    IpcHandler {
        target: "osd"

        function brightness(percent: int): void {
            Brightness.refresh();
            Osd.showBrightness(percent);
        }

        function volume(): void {
            Osd.showSink();
        }

        // Tone is one of "on", "off" or "alert"
        function status(icon: string, title: string, status: string, tone: string): void {
            Osd.showStatus(icon, title, status, tone);
        }

        function level(icon: string, title: string, status: string, percent: int): void {
            Osd.showLevel(icon, title, status, percent / 100);
        }
    }

    IpcHandler {
        target: "shell"

        // Force an update of "brightness", "wifi", "stats" or the name of an indicator
        function refresh(element: string): string {
            if (element === "brightness")
                Brightness.refresh();
            else if (element === "wifi")
                Wifi.refresh();
            else if (element === "stats")
                SysStats.refresh();
            else if (!Indicators.refresh(element))
                return `Unknown element: ${element}`;
            return "ok";
        }
    }
}
