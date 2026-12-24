pragma Singleton

import Quickshell
import Quickshell.Services.Pipewire

// Whether an app such as Discord or OBS is capturing the screen. They have to use the
// desktop portal, which creates a video source for as long as it's being shared.
Singleton {
    readonly property bool active: Pipewire.nodes.values.some(n => n.type === PwNodeType.VideoSource && n.name.includes("xdg-desktop-portal"))
}
