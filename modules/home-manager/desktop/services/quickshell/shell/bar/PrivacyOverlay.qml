import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.components
import qs.services

// In the corner of the screen whilst the bar is hidden. Nobody should have to look for the
// bar to know that they are being watched.
LazyLoader {
    id: root

    required property var bar

    active: bar.hidden && Privacy.active

    PanelWindow {
        screen: root.bar.screen
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        implicitWidth: icons.implicitWidth + 2 * icons.spacing
        implicitHeight: 26

        // Underneath fullscreen windows, unlike activities
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "shell-privacy"

        anchors {
            bottom: true
            right: true
        }

        // Click through
        mask: Region {}

        WindowShape {
            anchors.fill: parent
            topLeftRadius: Theme.radius

            PrivacyIcons {
                id: icons

                anchors.horizontalCenter: parent.horizontalCenter
                iconSize: 14
                spacing: 12
            }
        }
    }
}
