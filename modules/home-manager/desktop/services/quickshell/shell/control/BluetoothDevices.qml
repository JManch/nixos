import QtQuick
import Quickshell.Bluetooth
import qs.components
import qs.services

// Paired devices and settings, shown when the button is expanded
Column {
    id: root

    required property BluetoothButton bluetooth

    signal manage

    function deviceIcon(name: string): string {
        const icons = { "audio": "󰋋", "input-mouse": "󰍽", "input-keyboard": "󰌌", "input-gaming": "󰊴", "phone": "󰄜", "computer": "󰌢" };
        return icons[Object.keys(icons).find(k => name.startsWith(k))] ?? "󰂯";
    }

    spacing: 4

    StyledText {
        visible: root.bluetooth.devices.length === 0
        width: parent.width
        height: 32
        horizontalAlignment: Text.AlignHCenter
        color: Theme.muted
        font.pixelSize: 13
        text: "No paired devices"
    }

    Repeater {
        model: root.bluetooth.devices

        delegate: MenuEntry {
            required property BluetoothDevice modelData

            width: parent.width
            interactive: root.bluetooth.on
            selected: modelData.connected
            icon: root.deviceIcon(modelData.icon)
            iconColor: Theme.muted
            label: modelData.name
            trailing: root.bluetooth.describe(modelData)
            onTriggered: modelData.connected ? modelData.disconnect() : modelData.connect()
        }
    }

    Row {
        width: parent.width
        spacing: 8

        Button {
            width: (parent.width - parent.spacing) / 2
            implicitHeight: 32
            label: root.bluetooth.on ? "Turn off" : "Turn on"
            onClicked: root.bluetooth.adapter.enabled = !root.bluetooth.on
        }

        Button {
            width: (parent.width - parent.spacing) / 2
            implicitHeight: 32
            label: "Manage"
            onClicked: root.manage()
        }
    }
}
