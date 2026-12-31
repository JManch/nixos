import QtQuick
import Quickshell.Bluetooth
import qs.components
import qs.services

// Shows what's connected. Click for devices and right click to turn on or off.
Button {
    id: root

    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter
    readonly property bool available: Config.devices.bluetooth && adapter !== null
    readonly property bool on: adapter?.enabled ?? false
    readonly property var devices: Bluetooth.devices.values.filter(d => d.paired).sort((a, b) => b.connected - a.connected || a.name.localeCompare(b.name))
    readonly property var connected: devices.filter(d => d.connected)
    property bool expanded: false

    function describe(device: BluetoothDevice): string {
        if (device.state === BluetoothDeviceState.Connecting)
            return "Connecting";
        if (device.state === BluetoothDeviceState.Disconnecting)
            return "Disconnecting";
        if (!device.connected)
            return "";
        return device.batteryAvailable ? `${Math.round(device.battery * 100)}%` : "Connected";
    }

    visible: available
    icon: !root.on ? "󰂲" : root.connected.length ? "󰂱" : "󰂯"
    label: {
        if (!root.on)
            return "Bluetooth off";
        if (root.connected.length !== 1)
            return root.connected.length ? `${root.connected.length} devices` : "Bluetooth";
        const device = root.connected[0];
        return device.batteryAvailable ? `${device.name} ${root.describe(device)}` : device.name;
    }
    onClicked: root.expanded = !root.expanded
    onRightClicked: root.adapter.enabled = !root.on
}
