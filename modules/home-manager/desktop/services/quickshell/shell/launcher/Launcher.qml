import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.components
import qs.services

// Search field with a list of apps or an overview of all workspaces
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
            panelWidth: searchField.overview ? overview.implicitWidth : 520
            panelHeight: searchField.height + (searchField.overview ? overview : list).implicitHeight
            maxWidth: root.screen.width * 0.85
            maxHeight: root.screen.height * (centered ? 0.85 : 0.7)
            centered: searchField.overview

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

            // Not loaded otherwise because it takes pictures of all windows
            Loader {
                id: overview

                anchors.top: searchField.bottom
                active: searchField.overview
                sourceComponent: WindowOverview {
                    search: searchField
                    screen: root.screen
                    maxWidth: window.maxWidth
                    maxHeight: window.maxHeight - searchField.height
                }
            }

            ResultList {
                id: list

                visible: !searchField.overview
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
