import QtQuick
import Quickshell.Hyprland
import qs.components
import qs.services

// Icons of the windows in a workspace
Item {
    id: root

    required property HyprlandWorkspace workspace

    // Class names are only known after a refresh
    Component.onCompleted: Hyprland.refreshToplevels()

    implicitWidth: row.implicitWidth + 28
    implicitHeight: 48

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 10

        Repeater {
            model: root.workspace?.toplevels ?? null

            delegate: AppIcon {
                required property HyprlandToplevel modelData

                implicitSize: 24
                icon: Apps.windowIcon(modelData)
            }
        }
    }
}
