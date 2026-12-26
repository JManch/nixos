import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.components
import qs.services

// Search field with a list of results
Scope {
    id: root

    required property ShellScreen screen
    readonly property bool open: Panels.launcher === screen.name

    Linger {
        id: linger

        source: root.open
    }

    LazyLoader {
        active: linger.active

        CenteredPanel {
            id: window

            screen: root.screen
            open: root.open
            panelWidth: searchField.windows ? maxWidth : 520
            panelHeight: searchField.height + list.implicitHeight
            maxWidth: 900
            maxHeight: searchField.height + searchField.heightOf(12)

            WlrLayershell.namespace: "shell-launcher"

            // Close when clicking elsewhere. Hyprland ends any existing grab when a layer
            // takes exclusive keyboard focus so this has to wait until we have it.
            HyprlandFocusGrab {
                active: root.open && searchField.focused
                windows: [window]
                onCleared: Panels.closeLauncher()
            }

            SearchField {
                id: searchField

                width: parent.width
                height: 48
                open: root.open
            }

            ResultList {
                id: list

                anchors {
                    top: searchField.bottom
                    bottom: parent.bottom
                    left: parent.left
                    right: parent.right
                }
                clip: true
                search: searchField
            }
        }
    }
}
