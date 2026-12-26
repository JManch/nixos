import QtQuick
import qs.services

// What applications currently have access to
Row {
    id: root

    height: parent?.height ?? 0
    visible: Privacy.active

    BarItem {
        icon: Privacy.screen.active ? "󱒃" : ""
        iconColor: Theme.red
        tooltip: Privacy.screen.description
    }

    BarItem {
        icon: Privacy.camera.active ? "󰕧" : ""
        iconColor: Theme.red
        tooltip: Privacy.camera.description
    }

    BarItem {
        icon: Privacy.microphone.active ? Audio.micIcon(Privacy.microphone.muted) : ""
        iconColor: Privacy.microphone.muted ? Theme.muted : Theme.red
        tooltip: Privacy.microphone.description
        onClicked: Audio.toggleMute(Privacy.microphone.device)
    }
}
