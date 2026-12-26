import QtQuick
import Quickshell.Bluetooth
import qs.components
import qs.services

// Shows what's connected. Click for devices and right click to turn on or off.
Column {
    id: root

    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter
    readonly property bool on: adapter?.enabled ?? false
    readonly property var devices: Bluetooth.devices.values.filter(d => d.paired).sort((a, b) => b.connected - a.connected || a.name.localeCompare(b.name))
    readonly property var connected: devices.filter(d => d.connected)
    property bool expanded: false

    signal manage

    function deviceIcon(name: string): string {
        const icons = { "audio": "󰋋", "input-mouse": "󰍽", "input-keyboard": "󰌌", "input-gaming": "󰊴", "phone": "󰄜", "computer": "󰌢" };
        return icons[Object.keys(icons).find(k => name.startsWith(k))] ?? "󰂯";
    }

    function describe(device: BluetoothDevice): string {
        if (device.state === BluetoothDeviceState.Connecting)
            return "Connecting";
        if (device.state === BluetoothDeviceState.Disconnecting)
            return "Disconnecting";
        if (!device.connected)
            return "";
        return device.batteryAvailable ? `${Math.round(device.battery * 100)}%` : "Connected";
    }

    visible: Config.devices.bluetooth && adapter !== null
    spacing: 8

    component Devices: Column {
        width: parent.width
        spacing: 4

        StyledText {
            visible: root.devices.length === 0
            width: parent.width
            height: 32
            horizontalAlignment: Text.AlignHCenter
            color: Theme.muted
            font.pixelSize: 13
            text: "No paired devices"
        }

        Repeater {
            model: root.devices

            delegate: MenuEntry {
                required property BluetoothDevice modelData

                width: parent.width
                interactive: root.on
                selected: modelData.connected
                icon: root.deviceIcon(modelData.icon)
                iconColor: Theme.muted
                label: modelData.name
                trailing: root.describe(modelData)
                onTriggered: modelData.connected ? modelData.disconnect() : modelData.connect()
            }
        }

        Row {
            width: parent.width
            spacing: 8

            Button {
                width: (parent.width - parent.spacing) / 2
                implicitHeight: 32
                label: root.on ? "Turn off" : "Turn on"
                onClicked: root.adapter.enabled = !root.on
            }

            Button {
                width: (parent.width - parent.spacing) / 2
                implicitHeight: 32
                label: "Manage"
                onClicked: root.manage()
            }
        }
    }

    // The panel grows away from the bar, so this keeps the button under the pointer
    Loader {
        width: parent.width
        visible: active
        active: root.expanded && Config.bar.bottom
        sourceComponent: Devices {}
    }

    Button {
        width: parent.width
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

    Loader {
        width: parent.width
        visible: active
        active: root.expanded && !Config.bar.bottom
        sourceComponent: Devices {}
    }
}
