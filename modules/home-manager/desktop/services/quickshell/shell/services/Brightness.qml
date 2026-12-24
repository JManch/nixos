pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Sysfs does not support inotify so whatever modifies the brightness is expected
// to notify us with `qs ipc call osd brightness`
Singleton {
    id: root

    readonly property bool available: Config.devices.backlight !== null
    readonly property string directory: available ? `/sys/class/backlight/${Config.devices.backlight}` : ""

    property int current
    property int maximum: 1
    readonly property real value: current / maximum
    // Perceived brightness is roughly logarithmic so sliders should use this.
    // Matches the exponent used in our brightness keybinds.
    readonly property real perceived: Math.pow(value, 1 / 4)

    function refresh(): void {
        if (available)
            brightness.reload();
    }

    function icon(value: real): string {
        return ["󰃞", "󰃟", "󰃠"][Math.min(2, Math.floor(value * 3))];
    }

    function setPerceived(value: real): void {
        // Never go completely black
        const target = Math.max(1, Math.round(Math.pow(value, 4) * maximum));
        if (target === current)
            return;
        current = target;
        setter.running = true;
    }

    // Avoid spawning a process for every mouse event whilst dragging
    Timer {
        id: setter

        interval: 30
        onTriggered: Quickshell.execDetached([Config.commands.brightnessctl, "--quiet", "set", `${root.current}`])
    }

    FileView {
        path: root.available ? `${root.directory}/max_brightness` : ""
        onLoaded: root.maximum = Number(text())
    }

    FileView {
        id: brightness

        path: root.available ? `${root.directory}/brightness` : ""
        onLoaded: root.current = Number(text())
    }
}
