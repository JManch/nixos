import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.services

// Warns once at each level whilst running on battery
Scope {
    id: root

    readonly property UPowerDevice device: UPower.displayDevice
    readonly property bool active: Config.devices.battery && device.ready && device.isPresent
    readonly property int percentage: Math.round(device.percentage * 100)
    readonly property list<int> levels: [15, 10, 5]
    // Lowest level we have already warned about
    property int warned: 100

    function check(): void {
        if (!active)
            return;
        if (!UPower.onBattery) {
            warned = 100;
            Notifs.dismissKey("battery");
            return;
        }
        const level = levels.filter(l => percentage <= l && l < warned).pop();
        if (level === undefined)
            return;
        warned = level;
        Quickshell.execDetached([
            Config.commands.notifySend,
            "--app-name", "Battery",
            "--urgency", "critical",
            // Critical notifications never expire by default
            "--expire-time", "10000",
            // Replaces the previous warning
            "--hint", "string:x-canonical-private-synchronous:battery",
            level === levels[levels.length - 1] ? "Battery critical" : "Battery low",
            `${percentage}% remaining`,
        ]);
    }

    onActiveChanged: check()
    onPercentageChanged: check()

    Connections {
        target: UPower

        function onOnBatteryChanged(): void {
            root.check();
        }
    }
}
