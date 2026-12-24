import QtQuick
import Quickshell.Services.UPower
import qs.services

BarItem {
    readonly property UPowerDevice device: UPower.displayDevice
    readonly property int percentage: Math.round(device.percentage * 100)
    // Updates as soon as the charger is plugged in, unlike the state of the battery
    readonly property bool pluggedIn: !UPower.onBattery
    readonly property string status: {
        const seconds = pluggedIn ? device.timeToFull : device.timeToEmpty;
        if (seconds > 0)
            return `${pluggedIn ? "Full" : "Empty"} in ${Format.duration(seconds)}`;
        if (!pluggedIn)
            return "On battery";
        return ({
                [UPowerDeviceState.Charging]: "Charging",
                [UPowerDeviceState.FullyCharged]: "Fully charged"
            })[device.state] ?? "Not charging";
    }

    visible: Config.devices.battery && device.ready && device.isPresent
    icon: pluggedIn ? "󰂄" : ["󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"][Math.min(9, Math.floor(percentage / 10))]
    iconColor: !pluggedIn && percentage <= 15 ? Theme.red : Theme.muted
    text: `${percentage}%`
    tooltip: status + (Math.abs(device.changeRate) >= 0.1 ? ` · ${Math.abs(device.changeRate).toFixed(1)}W` : "")
    onClicked: Config.run(Config.commands.systemMonitor)
}
