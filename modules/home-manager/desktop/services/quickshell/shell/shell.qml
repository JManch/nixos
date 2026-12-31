//@ pragma ShellId shell
//@ pragma StateDir $BASE/quickshell
//@ pragma NativeTextRendering

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.background
import qs.bar
import qs.notifications
import qs.services

ShellRoot {
    // The installed config only changes on rebuild, which restarts the service
    Component.onCompleted: Quickshell.watchFiles = Quickshell.env("QS_CONFIG") !== null

    Variants {
        model: Quickshell.screens

        Background {}
    }

    Variants {
        model: Quickshell.screens

        Bar {}
    }

    Popups {}
    BatteryWarnings {}
    OsdWindow {}

    GlobalShortcut {
        appid: "shell"
        name: "announcement-or-previous-workspace"
        description: "Go to the task that is being announced or the previous workspace"
        onPressed: {
            if (Tasks.announcing)
                Tasks.openAnnouncement();
            else
                Hyprland.dispatch(`hl.dsp.focus({ workspace = "previous_per_monitor" })`);
        }
    }

    GlobalShortcut {
        appid: "shell"
        name: "dismiss-announcement"
        description: "Dismiss the task that is being announced"
        onPressed: {
            if (Tasks.announcing)
                Tasks.announceNext();
        }
    }

    GlobalShortcut {
        appid: "shell"
        name: "dictate"
        description: "Hold or tap to dictate"
        onPressed: Dictation.press()
        onReleased: Dictation.release()
    }

    GlobalShortcut {
        appid: "shell"
        name: "dictation-copy"
        description: "Copy the last dictation"
        onPressed: Dictation.copyLast()
    }

    GlobalShortcut {
        appid: "shell"
        name: "dictation-toggle-cpu"
        description: "Switch between using the GPU and CPU for dictation"
        onPressed: Dictation.toggleCpu()
    }

    // qs -c shell ipc call <target> <function> [args]

    IpcHandler {
        target: "bar"

        function toggle(): void {
            BarState.setHidden(Panels.focusedScreen, !BarState.isHidden(Panels.focusedScreen));
        }
    }

    IpcHandler {
        target: "dictation"

        function cancel(): void {
            Dictation.cancel();
        }
    }

    IpcHandler {
        target: "launcher"

        function apps(): void {
            // The same key closes the overview
            if (Panels.launcher !== "")
                Panels.closeLauncher();
            else
                Panels.toggleLauncher("apps");
        }

        function overview(): void {
            Panels.toggleLauncher("overview");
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
        target: "visualiser"

        function toggle(): void {
            Visualiser.toggle();
        }
    }

    IpcHandler {
        target: "wallpaper"

        function randomise(): void {
            Wallpaper.randomise();
        }

        function reset(): void {
            Wallpaper.reset();
        }
    }

    IpcHandler {
        target: "notifs"

        function pause(): void {
            Notifs.paused = true;
        }

        function resume(): void {
            Notifs.resume();
        }

        function dnd(): bool {
            return Notifs.dnd = !Notifs.dnd;
        }
    }

    IpcHandler {
        target: "osd"

        function brightness(percent: int): void {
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

        // Force an update of "wifi", "stats" or the name of an indicator
        function refresh(element: string): string {
            if (element === "wifi")
                Wifi.refresh();
            else if (element === "stats")
                SysStats.refresh();
            else if (!Indicators.refresh(element))
                return `Unknown element: ${element}`;
            return "ok";
        }
    }
}
