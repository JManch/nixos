pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland

// The bar is hidden and slides over windows when it's needed, unless it's pinned. Then it
// stays visible and takes up space.
Singleton {
    id: root

    // Both by monitor
    property var pinned: ({})
    property var peeking: ({})
    // Shows the bar on the focused monitor for as long as the key is held
    property bool held: false
    // Menus attached to the bar, which shouldn't disappear from underneath them
    property int openMenus: 0

    // Used to pause polling when nobody can see the result. The locker pauses
    // notifications so that doubles as our "is locked" state.
    readonly property bool anyVisible: !Notifs.paused && Quickshell.screens.some(s => isVisible(s.name))

    // Whether the bar on the focused monitor isn't always visible. Maximised windows don't
    // cover it.
    readonly property bool unpinned: fullscreen || !isPinned(Panels.focusedScreen)
    readonly property bool fullscreen: hasFullscreen(Hyprland.focusedMonitor?.activeWorkspace ?? null)

    // Unlike the property of the workspace, this doesn't include maximised windows
    function hasFullscreen(workspace: HyprlandWorkspace): bool {
        return workspace?.toplevels.values.some(t => t.wayland?.fullscreen) ?? false;
    }

    function isPinned(monitor: string): bool {
        return pinned[monitor] ?? false;
    }

    function isVisible(monitor: string): bool {
        return isPinned(monitor) || (peeking[monitor] ?? false);
    }

    function setPeeking(monitor: string, value: bool): void {
        peeking = Object.assign({}, peeking, { [monitor]: value });
    }

    function setPinned(monitor: string, value: bool): void {
        pinned = Object.assign({}, pinned, { [monitor]: value });
    }

    // Unpin whilst on certain workspaces
    Instantiator {
        model: Hyprland.monitors

        delegate: QtObject {
            required property HyprlandMonitor modelData
            readonly property string workspace: modelData.activeWorkspace?.name ?? ""
            readonly property bool autoHide: Config.bar.autoHideWorkspaces.includes(workspace)
            property bool wasPinned: false

            onAutoHideChanged: {
                if (autoHide)
                    wasPinned = root.isPinned(modelData.name);
                root.setPinned(modelData.name, !autoHide && wasPinned);
            }
        }
    }
}
