pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland

// Tracks which monitors have their bar hidden
Singleton {
    id: root

    property var hidden: ({})

    // Used to pause polling when nobody can see the result. The locker pauses
    // notifications so that doubles as our "is locked" state.
    readonly property bool anyVisible: !Notifs.paused && Quickshell.screens.some(s => !isHidden(s.name))

    // Whether the bar on the focused monitor can't be seen. Maximised windows don't cover it.
    readonly property bool covered: isHidden(Panels.focusedScreen) || hasFullscreen(Hyprland.focusedMonitor?.activeWorkspace ?? null)

    // Unlike the property of the workspace, this doesn't include maximised windows
    function hasFullscreen(workspace: HyprlandWorkspace): bool {
        return workspace?.toplevels.values.some(t => t.wayland?.fullscreen) ?? false;
    }

    function isHidden(monitor: string): bool {
        return hidden[monitor] ?? false;
    }

    function setHidden(monitor: string, value: bool): void {
        if (isHidden(monitor) !== value)
            hidden = Object.assign({}, hidden, { [monitor]: value });
    }

    // Auto hide/show the bar as the active workspace of each monitor changes
    Instantiator {
        model: Hyprland.monitors

        delegate: QtObject {
            required property HyprlandMonitor modelData
            readonly property string workspace: modelData.activeWorkspace?.name ?? ""
            property string previous

            onWorkspaceChanged: {
                if (workspace === "")
                    return;
                const autoHide = Config.bar.autoHideWorkspaces;
                if (autoHide.includes(workspace))
                    root.setHidden(modelData.name, true);
                else if (autoHide.includes(previous))
                    root.setHidden(modelData.name, false);
                previous = workspace;
            }
        }
    }
}
