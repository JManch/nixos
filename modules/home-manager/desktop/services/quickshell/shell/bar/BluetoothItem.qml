import QtQuick
import Quickshell.Bluetooth
import qs.components
import qs.services

// Click for devices and right click to turn on or off
BarItem {
    id: root

    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter
    readonly property var connected: Bluetooth.devices.values.filter(d => d.connected)

    visible: Config.devices.bluetooth && adapter !== null
    dimmed: !(adapter?.enabled ?? false)
    icon: dimmed ? "󰂲" : connected.length ? "󰂱" : "󰂯"
    text: connected.length ? `${connected.length}` : ""
    tooltip: dimmed ? "Bluetooth off" : connected.length ? connected.map(d => d.name + (d.batteryAvailable ? ` ${Math.round(d.battery * 100)}%` : "")).join("\n") : (adapter?.name ?? "")
    onClicked: {
        // Devices can only connect whilst it is on
        adapter.enabled = true;
        menu.toggle();
    }
    onRightClicked: adapter.enabled = !adapter.enabled
    onVisibleChanged: {
        if (!visible)
            menu.open = false;
    }

    MenuDrawer {
        id: menu

        target: root
        drawerWidth: 320
        maxHeight: 600

        BluetoothMenu {}
    }
}
