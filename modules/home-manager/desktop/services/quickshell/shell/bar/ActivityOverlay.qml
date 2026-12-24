import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.components
import qs.services

// Shows important activities in the same position as the bar when the bar is hidden or
// could be covered by a fullscreen window. Maximised windows also count as fullscreen
// but then it covers the identical pill in the bar.
LazyLoader {
    id: root

    required property var bar
    readonly property HyprlandWorkspace workspace: Hyprland.monitorFor(bar.screen)?.activeWorkspace ?? null

    active: (Activities.current?.overlay ?? false) && (bar.hidden || (workspace?.hasFullscreen ?? false))

    PanelWindow {
        screen: root.bar.screen
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        // Leaves enough space for the pill to change size
        implicitWidth: 400
        implicitHeight: root.bar.extent

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "shell-activity"

        anchors {
            top: !Config.bar.bottom
            bottom: Config.bar.bottom
        }

        // Click through apart from the pill
        mask: Region {
            item: pill
        }

        ActivityPill {
            id: pill

            activity: Activities.current

            anchors.horizontalCenter: parent.horizontalCenter
            y: (Config.bar.bottom ? 0 : root.bar.margin) + (Config.bar.height - height) / 2
        }
    }
}
