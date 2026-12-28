pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Quickshell.Networking only supports NetworkManager and we use iwd. Connection
// changes are event driven. Signal strength has no events so
// that is refreshed infrequently whilst a bar is visible.
Singleton {
    id: root

    readonly property var device: Config.devices.wifi
    readonly property bool available: device !== null

    property bool enabled: true
    property string ssid
    property string frequency
    // Speeds of the link in Mb/s, 0 if unknown
    property int downloadSpeed
    property int uploadSpeed
    property int strength
    readonly property bool connected: ssid !== ""
    readonly property string icon: !connected ? "󰤮" : ["󰤯", "󰤟", "󰤢", "󰤥", "󰤨"][Math.min(4, Math.floor(strength / 20))]

    function refresh(): void {
        if (!available)
            return;
        flags.reload();
        link.running = true;
    }

    function toggle(): void {
        toggleProcess.command = [Config.commands.iwctl, "device", device, "set-property", "Powered", enabled ? "off" : "on"];
        toggleProcess.running = true;
    }

    Process {
        id: toggleProcess

        onExited: root.refresh()
    }

    // The interface going up or down, such as with `rfkill`
    Process {
        running: root.available
        command: [Config.commands.ip, "monitor", "link", "dev", root.device]
        stdout: SplitParser {
            onRead: debounce.restart()
        }
    }

    Process {
        running: root.available
        command: [Config.commands.iw, "event"]
        stdout: SplitParser {
            onRead: line => {
                if (/connected|roam|interface/.test(line))
                    debounce.restart();
            }
        }
    }

    Timer {
        id: debounce

        interval: 500
        onTriggered: root.refresh()
    }

    Timer {
        interval: 60000
        running: root.available && BarState.anyVisible
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    // IFF_UP is unset when iwd powers off the device
    FileView {
        id: flags

        path: root.available ? `/sys/class/net/${root.device}/flags` : ""
        printErrors: false
        onLoaded: root.enabled = (parseInt(text(), 16) & 1) === 1
        onLoadFailed: root.enabled = false
    }

    Process {
        id: link

        command: [Config.commands.iw, "dev", root.device, "link"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.ssid = text.match(/^\s*SSID: (.*)$/m)?.[1] ?? "";
                root.frequency = (Number(text.match(/^\s*freq: ([\d.]+)/m)?.[1] ?? 0) / 1000).toFixed(1);
                const bitrate = direction => Math.round(Number(text.match(new RegExp(`^\\s*${direction} bitrate: ([\\d.]+)`, "m"))?.[1] ?? 0));
                root.downloadSpeed = bitrate("rx");
                root.uploadSpeed = bitrate("tx");
                const signal = Number(text.match(/^\s*signal: (-?\d+)/m)?.[1] ?? -90);
                // Same scale as NetworkManager, 30% is the noise floor
                root.strength = Math.round(120 + Math.max(-90, Math.min(-20, signal)));
            }
        }
    }
}
