import QtQuick
import Quickshell.Hyprland
import qs.components
import qs.services

// Name of the active submap. Stands out because most binds stop working.
Rectangle {
    id: root

    property string name

    anchors.verticalCenter: parent?.verticalCenter
    visible: name !== ""
    implicitWidth: label.implicitWidth + 20
    implicitHeight: 32
    radius: Theme.radiusSmall
    color: Theme.purple

    StyledText {
        id: label

        anchors.centerIn: parent
        color: Theme.background
        font.weight: Font.Bold
        text: root.name
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "submap")
                root.name = event.data.slice(0, 8);
        }
    }
}
