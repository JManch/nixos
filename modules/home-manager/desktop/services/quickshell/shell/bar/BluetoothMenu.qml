import QtQuick
import Quickshell.Bluetooth
import qs.components
import qs.services

// Connect to and disconnect from paired devices
Item {
    id: root

    readonly property int padding: 16
    readonly property var devices: Bluetooth.devices.values.filter(d => d.paired).sort((a, b) => b.connected - a.connected || a.name.localeCompare(b.name))

    signal finished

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

    implicitHeight: column.implicitHeight + 2 * padding

    Column {
        id: column

        x: root.padding
        y: root.padding
        width: parent.width - 2 * root.padding
        spacing: 4

        StyledText {
            visible: root.devices.length === 0
            height: 32
            color: Theme.muted
            font.pixelSize: 13
            text: "No paired devices"
        }

        Repeater {
            model: root.devices

            delegate: MenuEntry {
                required property BluetoothDevice modelData

                width: column.width
                selected: modelData.connected
                icon: root.deviceIcon(modelData.icon)
                iconColor: Theme.muted
                label: modelData.name
                trailing: root.describe(modelData)
                onTriggered: modelData.connected ? modelData.disconnect() : modelData.connect()
            }
        }

        // Gap between the devices and button
        Item {
            width: 1
            height: 8
        }

        Button {
            width: parent.width
            implicitHeight: 36
            icon: "󰂰"
            label: "Manage devices"
            onClicked: {
                Config.run(Config.commands.bluetoothManager);
                root.finished();
            }
        }
    }
}
