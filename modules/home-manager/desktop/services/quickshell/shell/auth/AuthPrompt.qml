import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.components
import qs.services

// Asks for a password. Doesn't close when clicking elsewhere because that would cancel
// the request.
Scope {
    id: root

    required property ShellScreen screen
    readonly property bool open: Auth.active && Auth.monitor === screen.name

    Linger {
        id: linger

        source: root.open
    }

    LazyLoader {
        active: linger.active

        CenteredPanel {
            screen: root.screen
            open: root.open
            panelWidth: 520
            panelHeight: details.implicitHeight + field.height + details.padding
            maxHeight: 400

            WlrLayershell.namespace: "shell-auth"

            AuthDetails {
                id: details

                width: parent.width
            }

            Rectangle {
                id: field

                anchors {
                    bottom: parent.bottom
                    left: parent.left
                    right: parent.right
                    margins: details.padding
                }
                height: 44
                radius: Theme.radiusSmall
                color: Theme.surface

                PasswordField {
                    anchors.fill: parent
                }
            }
        }
    }
}
