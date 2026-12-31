pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// Levels of the audio that is playing. Off until toggled because it constantly redraws.
Singleton {
    id: root

    property bool enabled: false
    // From the lowest to the highest frequency, between 0 and 1
    property list<real> levels

    // Otherwise it would mostly react to whatever is loudest, such as voices in a call, or
    // miss music that isn't playing on the default device
    readonly property PwNode stream: Media.player ? findStream(Media.player.trackTitle, Media.player.identity) : null
    // Everything on the default device if we don't know which one belongs to the player
    readonly property string target: stream?.properties["object.serial"] ?? ""

    function toggle(): void {
        enabled = !enabled;
    }

    // Players don't tell us which stream is theirs. The title goes first because browsers
    // can have several, and music players often use mpv.
    function findStream(title: string, player: string): PwNode {
        const find = matches => Audio.streams.find(s => s.ready && matches(s.properties));
        const contains = (a, b) => Boolean(a && b) && a.toLowerCase().includes(b.toLowerCase());
        return find(p => contains(p["media.name"], title))
            ?? find(p => contains(player, p["application.name"]) || contains(p["application.name"], player))
            ?? find(p => p["application.name"] === "mpv")
            ?? find(p => p["media.role"] === "Music")
            ?? null;
    }

    // Properties are only available on tracked nodes
    PwObjectTracker {
        objects: root.enabled ? Audio.streams : []
    }

    // Started again whenever the target changes
    Variants {
        model: root.enabled && BarState.anyVisible ? [root.target] : []

        Process {
            required property string modelData

            running: true
            command: Config.commands.visualiser
            environment: modelData ? { PIPEWIRE_NODE: modelData } : {}
            stdout: SplitParser {
                // Raises the quiet ones, which would hardly be visible
                onRead: line => root.levels = line.split(";").filter(v => v !== "").map(v => Math.pow(Number(v) / 1000, 0.7))
            }
        }
    }
}
