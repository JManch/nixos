pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

Singleton {
    id: root

    readonly property PwNode sink: resolve(Pipewire.defaultAudioSink, true)
    // The default source can resolve to a sink monitor if no sources exist. Quickshell
    // also does not support controlling virtual sources, in which case audio is null.
    readonly property PwNode source: {
        const node = resolve(Pipewire.defaultAudioSource, false);
        return node && !node.isSink && node.audio ? node : null;
    }

    // Devices that can be selected as the default
    readonly property list<PwNode> sinks: devices(true)
    readonly property list<PwNode> sources: devices(false)

    // Applications that are playing something
    readonly property list<PwNode> streams: Pipewire.nodes.values.filter(n => n.audio && n.isStream && n.isSink && !resolve(n, true))

    readonly property real volume: sink?.audio?.volume ?? 0
    readonly property bool muted: sink?.audio?.muted ?? true
    readonly property string sinkIcon: icon(volume, muted)

    readonly property real sourceVolume: source?.audio?.volume ?? 0
    readonly property bool sourceMuted: source?.audio?.muted ?? true
    readonly property string sourceIcon: micIcon(sourceMuted)

    function icon(volume: real, muted: bool): string {
        return muted ? "󰖁" : volume < 0.33 ? "󰖀" : "󰕾";
    }

    function micIcon(muted: bool): string {
        return muted ? "󰍭" : "󰍬";
    }

    // Filters, such as speaker enhancements, consist of a device and a stream that can
    // have the same name. Quickshell looks up the defaults by name so it might find the
    // wrong one.
    function resolve(node: PwNode, isSink: bool): PwNode {
        return node?.isStream ? Pipewire.nodes.values.find(n => n.name === node.name && !n.isStream && n.isSink === isSink) ?? null : node;
    }

    function devices(sinks: bool): list<PwNode> {
        return Pipewire.nodes.values
            .filter(n => n.audio && !n.isStream && n.isSink === sinks)
            .sort((a, b) => describe(a).localeCompare(describe(b)));
    }

    function describe(node: PwNode): string {
        return node ? (node.description || node.nickname || node.name) : "No device";
    }

    function describeStream(node: PwNode): string {
        const name = node.properties["application.name"] || describe(node);
        const media = node.properties["media.name"];
        return media && media !== name ? `${name} · ${media}` : name;
    }

    function setVolume(node: PwNode, volume: real): void {
        if (node?.audio)
            node.audio.volume = Math.max(0, Math.min(1, volume));
    }

    function toggleMute(node: PwNode): void {
        if (node?.audio)
            node.audio.muted = !node.audio.muted;
    }

    // Volume and mute are only available on tracked nodes
    PwObjectTracker {
        objects: [root.sink, root.source]
    }
}
