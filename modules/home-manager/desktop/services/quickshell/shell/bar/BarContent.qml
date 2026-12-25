import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.components
import qs.services

// Everything shown in the bar when it isn't being used as a search field
Item {
    id: root

    required property string monitor
    // The launcher and password prompt cover the center whilst they're open
    property real promptWidth: 0
    // How wide something in the center can be without covering the right side
    readonly property real centerSpace: 2 * (right.x - width / 2 - right.spacing)
    readonly property real batteryPosition: right.x + battery.x + battery.width / 2
    // Where the left side has to end
    readonly property real centerStart: Math.min(center.start, (width - promptWidth) / 2) - left.spacing
    readonly property bool hostnameHovered: hostnameMouse.containsMouse
    readonly property int edge: Config.bar.float ? 5 : Theme.gap

    signal hostnameClicked

    Row {
        id: left

        x: root.edge
        height: parent.height
        spacing: 17

        Workspaces {
            anchors.verticalCenter: parent.verticalCenter
            monitor: root.monitor
            maxWidth: Math.max(0, root.centerStart - left.x - (submap.visible ? submap.width + left.spacing : 0))
        }

        Submap {
            id: submap
        }
    }

    Center {
        id: center

        anchors.fill: parent
        end: right.x - right.spacing
    }

    Row {
        id: right

        anchors {
            right: hostname.left
            rightMargin: 17
        }
        height: parent.height
        spacing: 17

        // They come and go so nothing else moves if they are first
        BarItem {
            icon: Privacy.screen.active ? "󱒃" : ""
            iconColor: Theme.red
            tooltip: Privacy.screen.description
        }

        BarItem {
            icon: Privacy.camera.active ? "󰕧" : ""
            iconColor: Theme.red
            tooltip: Privacy.camera.description
        }

        BarItem {
            icon: Privacy.microphone.active ? Audio.micIcon(Privacy.microphone.muted) : ""
            iconColor: Privacy.microphone.muted ? Theme.muted : Theme.red
            tooltip: Privacy.microphone.description
            onClicked: Audio.toggleMute(Privacy.microphone.device)
        }

        SystemStats {
            visible: !Config.laptop
            height: parent.height
            spacing: right.spacing
        }

        Repeater {
            model: Indicators.names
            delegate: IndicatorItem {}
        }

        BarItem {
            id: volume

            visible: Audio.sink !== null
            icon: Audio.sinkIcon
            text: `${String(Math.round(Audio.volume * 100)).padStart(2)}%`
            tooltip: Audio.describe(Audio.sink)
            onClicked: audioMenu.toggle()
            onRightClicked: Audio.toggleMute(Audio.sink)
            onScrolled: up => Audio.setVolume(Audio.sink, Audio.volume + (up ? 0.02 : -0.02))

            MenuDrawer {
                id: audioMenu

                target: volume
                drawerWidth: 340
                maxHeight: 700

                AudioMenu {}
            }
        }

        Battery {
            id: battery
        }

        BarItem {
            visible: Wifi.available && (Wifi.enabled || !Config.devices.hideDisabledWifi)
            dimmed: !Wifi.enabled
            icon: Wifi.icon
            text: Wifi.connected ? `${Wifi.strength}%` : ""
            tooltip: Wifi.connected ? `${Wifi.ssid} ${Wifi.frequency}GHz` : Wifi.enabled ? "Disconnected" : "Wi-Fi off"
            onClicked: Config.run(Config.commands.wifiManager)
            onRightClicked: Wifi.toggle()
        }

        Repeater {
            model: ScriptModel {
                values: SystemTray.items.values.filter(i => !Tasks.trayItems.includes(i))
            }
            delegate: TrayItem {}
        }

        BarItem {
            icon: Notifs.dnd ? "󰂛" : ""
            tooltip: "Do not disturb"
            onClicked: Notifs.dnd = false
        }
    }

    Rectangle {
        id: hostname

        anchors {
            right: parent.right
            rightMargin: root.edge
            verticalCenter: parent.verticalCenter
        }
        width: hostnameLabel.implicitWidth + 14
        height: 32
        radius: Theme.radiusSmall
        color: Theme.accent

        StyledText {
            id: hostnameLabel

            anchors.centerIn: parent
            color: Theme.background
            text: Config.hostname.toUpperCase()
        }

        MouseArea {
            id: hostnameMouse

            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.hostnameClicked()
        }
    }
}
