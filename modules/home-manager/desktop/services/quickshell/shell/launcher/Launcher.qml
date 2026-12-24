import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.components
import qs.services

// Search field with a list of results
Scope {
    id: root

    required property var bar
    // Space available without covering other parts of the bar
    required property real maxWidth
    readonly property bool open: Panels.launcher === bar.monitor
    // Only updated on open, otherwise it would move as the stats in the bar change width
    property int fieldWidth

    function updateWidth(): void {
        fieldWidth = Math.max(360, Math.min(maxWidth, Panels.launcherMode === "windows" ? 900 : 520));
    }

    onOpenChanged: {
        if (open)
            updateWidth();
    }

    Connections {
        target: Panels

        function onLauncherModeChanged(): void {
            root.updateWidth();
        }
    }

    Linger {
        id: linger

        source: root.open
    }

    LazyLoader {
        active: linger.active

        PromptWindow {
            id: window

            bar: root.bar
            open: root.open
            fieldWidth: root.fieldWidth
            panelHeight: list.implicitHeight
            maxPanelHeight: searchField.listHeight

            WlrLayershell.namespace: "shell-launcher"

            // Close when clicking elsewhere. Hyprland ends any existing grab when a layer
            // takes exclusive keyboard focus so this has to wait until we have it.
            HyprlandFocusGrab {
                active: root.open && searchField.focused
                windows: [window]
                onCleared: Panels.closeLauncher()
            }

            field: SearchField {
                id: searchField

                anchors.fill: parent
                open: root.open
            }

            panel: ResultList {
                id: list

                anchors.fill: parent
                clip: true
                search: searchField
            }
        }
    }
}
