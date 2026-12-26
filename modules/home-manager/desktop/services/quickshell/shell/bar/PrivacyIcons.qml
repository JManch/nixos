import QtQuick
import qs.services

// What applications currently have access to
Row {
    id: root

    property int iconSize: 16

    height: parent?.height ?? 0
    visible: Privacy.active

    BarItem {
        iconSize: root.iconSize
        icon: Privacy.screen.active ? "󱒃" : ""
        iconColor: Theme.red
        tooltip: Privacy.screen.description
    }

    BarItem {
        iconSize: root.iconSize
        icon: Privacy.camera.active ? "󰕧" : ""
        iconColor: Theme.red
        tooltip: Privacy.camera.description
    }

    BarItem {
        iconSize: root.iconSize
        icon: Privacy.microphone.active ? Audio.micIcon(Privacy.microphone.muted) : ""
        iconColor: Privacy.microphone.muted ? Theme.muted : Theme.red
        tooltip: Privacy.microphone.description
        onClicked: Audio.toggleMute(Privacy.microphone.device)
    }
}
