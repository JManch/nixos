import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.components
import qs.services

// Search field with a list of results, slightly above the center of the screen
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

        PanelWindow {
            id: window

            readonly property int fieldHeight: 48

            screen: root.screen
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            // Fixed size so that the animations never have to resize the window
            implicitWidth: Math.min(900, root.screen.width - 2 * Theme.gap)
            implicitHeight: fieldHeight + searchField.heightOf(12)

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "shell-launcher"
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            anchors.top: true
            // The field stays in place regardless of how many results there are
            margins.top: Math.max(0, Math.min(root.screen.height / 4, root.screen.height - implicitHeight - Theme.gap))

            mask: Region {
                item: root.open ? panel : null
            }

            // Close when clicking elsewhere. Hyprland ends any existing grab when a layer
            // takes exclusive keyboard focus so this has to wait until we have it.
            HyprlandFocusGrab {
                active: root.open && searchField.focused
                windows: [window]
                onCleared: Panels.closeLauncher()
            }

            WindowShape {
                id: panel

                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width, searchField.windows ? 900 : 520)
                height: window.fieldHeight + list.implicitHeight
                radius: Theme.radius
                border: Theme.border
                opacity: 0
                // Otherwise the border shows through the background
                layer.enabled: opacity < 1

                Component.onCompleted: opacity = Qt.binding(() => root.open ? 1 : 0)

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.fast
                    }
                }

                Behavior on height {
                    enabled: panel.opacity === 1

                    NumberAnimation {
                        duration: Theme.fast
                        easing.type: Easing.OutCubic
                    }
                }

                SearchField {
                    id: searchField

                    width: parent.width
                    height: window.fieldHeight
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
}
