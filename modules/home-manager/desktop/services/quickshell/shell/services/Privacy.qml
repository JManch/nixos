pragma Singleton

import Quickshell
import Quickshell.Services.Pipewire

// Which applications can hear us, see us or see the screen
Singleton {
    id: root

    // Regardless of whether it's muted. Recordings of what we hear come from a sink.
    readonly property Access microphone: Access {
        readonly property PwNode device: used[0]?.source ?? null
        readonly property bool muted: device?.audio?.muted ?? false

        sources: Pipewire.nodes.values.filter(n => n.audio && !n.isStream && !n.isSink)
        active: used.length > 0
        description: `${subject} using the microphone${muted ? " but it's muted" : ""}`
    }

    // Only knows about applications that use PipeWire rather than opening the device
    readonly property Access camera: Access {
        sources: root.videoSources.filter(n => !root.isScreen(n))
        active: used.length > 0
        description: `${subject} using the camera`
    }

    // Applications have to use the desktop portal, which creates a video source for as long
    // as it's being shared
    readonly property Access screen: Access {
        sources: root.videoSources.filter(n => root.isScreen(n))
        active: sources.length > 0
        description: subject ? `${subject} sharing the screen` : "The screen is being shared"
    }

    readonly property list<PwNode> videoSources: Pipewire.nodes.values.filter(n => n.type === PwNodeType.VideoSource)

    component Access: Scope {
        id: access

        required property list<PwNode> sources
        required property bool active
        required property string description

        readonly property list<PwLinkGroup> links: Pipewire.linkGroups.values.filter(l => sources.includes(l.source))
        readonly property list<PwLinkGroup> used: links.filter(l => l.target?.ready && root.isApplication(l.target.properties))
        readonly property list<string> applications: [...new Set(used.map(l => root.name(l.target)))]
        readonly property string subject: applications.length > 0 ? `${applications.join(" and ")} ${applications.length > 1 ? "are" : "is"}` : ""

        // Their properties are only available when tracked
        PwObjectTracker {
            objects: [...access.sources, ...access.links.map(l => l.target)]
        }
    }

    function isScreen(node: PwNode): bool {
        return node.name.includes("xdg-desktop-portal");
    }

    // Not volume meters, filters like noise suppression or our dictation
    function isApplication(properties: var): bool {
        return properties["stream.monitor"] !== "true" && !properties["node.link-group"] && !/voxtype/i.test(`${properties["application.name"]} ${properties["node.name"]}`);
    }

    function name(node: PwNode): string {
        const name = node.properties["application.name"] || Audio.describe(node);
        const alsa = name.match(/^PipeWire ALSA \[(.*)\]$/)?.[1];
        // Applications based on chromium usually don't change the name
        const binary = programName(alsa ?? node.properties["application.process.binary"] ?? "");
        return binary && (alsa || (/^chromium/i.test(name) && !/^electron/i.test(binary))) ? binary : programName(name);
    }

    // Wrappers add to the name of the binary
    function programName(binary: string): string {
        const name = binary.replace(/^\.|-wrapped$/g, "");
        return name.charAt(0).toUpperCase() + name.slice(1);
    }
}
