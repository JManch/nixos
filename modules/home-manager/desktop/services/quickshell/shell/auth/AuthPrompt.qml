import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.components
import qs.services

// Asks for a password. Doesn't close when clicking elsewhere because that would cancel
// the request.
Scope {
    id: root

    required property var bar
    // Space available without covering other parts of the bar
    required property real maxWidth
    readonly property bool open: Auth.active && Auth.monitor === bar.monitor
    property int fieldWidth

    onOpenChanged: {
        if (open)
            fieldWidth = Math.max(360, Math.min(maxWidth, 520));
    }

    Linger {
        id: linger

        source: root.open
    }

    LazyLoader {
        active: linger.active

        PromptWindow {
            bar: root.bar
            open: root.open
            fieldWidth: root.fieldWidth
            panelHeight: details.implicitHeight
            maxPanelHeight: 400

            WlrLayershell.namespace: "shell-auth"

            field: PasswordField {
                anchors.fill: parent
            }

            panel: AuthDetails {
                id: details

                width: parent.width
            }
        }
    }
}
