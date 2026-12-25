pragma Singleton

import Quickshell
import Quickshell.Services.Pipewire

// Which applications have a microphone open, regardless of whether it's muted
Singleton {
    id: root

    // Connections from any microphone. Recordings of what we hear come from a sink.
    readonly property list<PwLinkGroup> links: Pipewire.linkGroups.values.filter(l => l.source?.audio && !l.source.isStream && !l.source.isSink)
    readonly property list<PwLinkGroup> used: links.filter(l => l.target?.ready && isApplication(l.target.properties))

    readonly property bool active: used.length > 0
    readonly property PwNode device: used[0]?.source ?? null
    readonly property bool muted: device?.audio?.muted ?? false
    readonly property list<string> applications: [...new Set(used.map(l => name(l.target)))]
    readonly property string description: active ? `${applications.join(" and ")} ${applications.length > 1 ? "are" : "is"} using the microphone${muted ? " but it's muted" : ""}` : ""

    // Not volume meters, filters like noise suppression or our dictation
    function isApplication(properties: var): bool {
        return properties["stream.monitor"] !== "true" && !properties["node.link-group"] && !/voxtype/i.test(`${properties["application.name"]} ${properties["node.name"]}`);
    }

    function name(node: PwNode): string {
        const name = node.properties["application.name"] || Audio.describe(node);
        const alsa = name.match(/^PipeWire ALSA \[(.*)\]$/)?.[1];
        // Applications based on chromium usually don't change the name
        const binary = programName(alsa ?? node.properties["application.process.binary"] ?? "");
        return binary && (alsa || (/^chromium/i.test(name) && !/^electron/i.test(binary))) ? binary : name;
    }

    // Wrappers add to the name of the binary
    function programName(binary: string): string {
        const name = binary.replace(/^\.|-wrapped$/g, "");
        return name.charAt(0).toUpperCase() + name.slice(1);
    }

    // Their properties are only available when tracked
    PwObjectTracker {
        objects: [...root.links.map(l => l.source), ...root.links.map(l => l.target)]
    }
}
