import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.components
import qs.services

// Everything shown in the bar
Item {
    id: root

    required property string monitor
    // Where the left side has to end
    readonly property real centerStart: center.start - left.spacing
    readonly property bool hostnameHovered: hostnameMouse.containsMouse
    readonly property int edge: Config.bar.float ? 5 : Theme.gap

    signal hostnameClicked

    AudioWave {
        anchors.fill: parent
    }

    Row {
        id: left

        x: root.edge
        height: parent.height
        spacing: 17

        Workspaces {
            id: workspaces

            anchors.verticalCenter: parent.verticalCenter
            monitor: root.monitor
            maxWidth: Math.max(0, root.centerStart - left.x - (submap.visible ? submap.width + left.spacing : 0))
        }

        Submap {
            id: submap
        }

        // Gets the space that the workspaces don't need
        NowPlaying {
            maxWidth: Math.min(450, workspaces.maxWidth - (workspaces.visible ? workspaces.width + left.spacing : 0))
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
        PrivacyIcons {
            spacing: right.spacing
        }

        SystemStats {
            visible: Config.bar.systemStats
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

        Battery {}

        BarItem {
            readonly property string speeds: Wifi.downloadSpeed > 0 ? ` ↓${Wifi.downloadSpeed} ↑${Wifi.uploadSpeed}Mb/s` : ""

            visible: Wifi.available && (Wifi.enabled || !Config.devices.hideDisabledWifi)
            dimmed: !Wifi.enabled
            icon: Wifi.icon
            text: Wifi.connected ? `${Wifi.strength}%` : ""
            tooltip: Wifi.connected ? `${Wifi.ssid} ${Wifi.frequency}GHz${speeds}` : Wifi.enabled ? "Disconnected" : "Wi-Fi off"
            onClicked: Config.run(Config.commands.wifiManager)
            onRightClicked: Wifi.toggle()
            onHoveredChanged: {
                if (hovered)
                    Wifi.refresh();
            }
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
