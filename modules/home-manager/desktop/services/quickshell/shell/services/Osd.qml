pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.UPower

// Brief feedback for something the user just did. Anything that happens by itself and
// may need attention should be a notification instead.
Singleton {
    id: root

    property bool visible: false
    property string icon
    property string label
    // Describes the new state or value
    property string status
    // From 0 to 1, negative if there isn't a level to show
    property real level: -1
    // "on", "off", which is grayed out, or "alert" for failures
    property string tone

    function show(icon: string, label: string, status: string, level: real, tone: string): void {
        // Locking mutes devices
        if (Notifs.paused)
            return;
        root.icon = icon;
        root.label = label;
        root.status = status;
        root.level = level;
        root.tone = tone;
        visible = true;
        timeout.restart();
    }

    function showStatus(icon: string, label: string, status: string, tone: string): void {
        show(icon, label, status, -1, tone);
    }

    function showSwitch(icon: string, label: string, on: bool): void {
        showStatus(icon, label, on ? "On" : "Off", on ? "on" : "off");
    }

    function showLevel(icon: string, label: string, status: string, level: real): void {
        show(icon, label, status, Math.max(0, Math.min(1, level)), "on");
    }

    function showBrightness(percent: int): void {
        showLevel(["󰃞", "󰃟", "󰃠"][Math.min(2, Math.floor(percent * 3 / 100))], "Brightness", `${percent}%`, percent / 100);
    }

    // The audio panel already shows the volume
    function showSink(): void {
        if (!Panels.audioOpen)
            show(Audio.sinkIcon, Audio.describe(Audio.sink), Audio.muted ? "Muted" : `${Math.round(Audio.volume * 100)}%`, Audio.volume, Audio.muted ? "off" : "on");
    }

    function showSource(): void {
        if (!Panels.audioOpen)
            show(Audio.sourceIcon, Audio.describe(Audio.source), Audio.sourceMuted ? "Muted" : `${Math.round(Audio.sourceVolume * 100)}%`, Audio.sourceVolume, Audio.sourceMuted ? "off" : "on");
    }

    Timer {
        id: timeout

        interval: 1500
        onTriggered: root.visible = false
    }

    // Changing device also changes the volume but we don't want to show that. Services
    // take a moment to report the initial state of a device.
    Timer {
        id: settle

        interval: 1000
        running: true
    }

    Connections {
        target: Audio

        function onSinkChanged(): void {
            settle.restart();
        }
        function onSourceChanged(): void {
            settle.restart();
        }
        function onVolumeChanged(): void {
            if (!settle.running)
                root.showSink();
        }
        function onMutedChanged(): void {
            if (!settle.running)
                root.showSink();
        }
        function onSourceMutedChanged(): void {
            if (!settle.running)
                root.showSource();
        }
    }

    Connections {
        target: Config.devices.battery ? UPower : null

        function onOnBatteryChanged(): void {
            const percentage = UPower.displayDevice.percentage;
            if (!UPower.onBattery && !settle.running)
                root.showLevel("󰂄", "Charging", `${Math.round(percentage * 100)}%`, percentage);
        }
    }

    Connections {
        target: Config.devices.bluetooth ? Bluetooth : null

        function onDefaultAdapterChanged(): void {
            settle.restart();
        }
    }

    Connections {
        target: Config.devices.bluetooth ? Bluetooth.defaultAdapter : null

        function onEnabledChanged(): void {
            const on = Bluetooth.defaultAdapter.enabled;
            // The control center already shows it
            if (!settle.running && !Panels.controlOpen)
                root.showSwitch(on ? "󰂯" : "󰂲", "Bluetooth", on);
        }
    }
}
