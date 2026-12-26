pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland

// Which monitor, if any, the launcher and control center are open on. Only one
// of each can be open at a time.
Singleton {
    id: root

    // Screen name or an empty string if closed
    property string launcher
    // Either "apps" or "overview"
    property string launcherMode: "apps"

    property string control
    property bool controlPinned
    // Whether the volume popup is open
    property bool audioOpen: false
    readonly property bool controlOpen: control !== ""

    readonly property string focusedScreen: Hyprland.focusedMonitor?.name ?? Quickshell.screens[0]?.name ?? ""

    function toggleLauncher(mode: string): void {
        // Both need the keyboard
        if (Auth.active)
            return;
        if (launcher !== "" && launcherMode === mode) {
            launcher = "";
            return;
        }
        closeControl();
        launcherMode = mode;
        launcher = focusedScreen;
    }

    function closeLauncher(): void {
        launcher = "";
    }

    // Opened deliberately rather than by hovering, so it stays open until dismissed
    function togglePinnedControl(monitor: string): void {
        if (control === monitor && controlPinned) {
            closeControl();
            return;
        }
        closeLauncher();
        control = monitor;
        controlPinned = true;
    }

    function closeControl(): void {
        control = "";
        controlPinned = false;
    }
}
