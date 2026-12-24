import QtQuick
import Quickshell.Services.Mpris
import qs.components
import qs.services

Rectangle {
    id: root

    // Prefer whatever is playing
    readonly property MprisPlayer player: Mpris.players.values.find(p => p.isPlaying) ?? Mpris.players.values[0] ?? null

    visible: player !== null
    implicitHeight: 72
    radius: Theme.radiusSmall
    color: Theme.surface

    Image {
        id: art

        x: 8
        anchors.verticalCenter: parent.verticalCenter
        visible: status === Image.Ready
        width: visible ? 56 : 0
        height: 56
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(112, 112)
        source: root.player?.trackArtUrl ?? ""
    }

    Column {
        anchors {
            left: art.right
            leftMargin: art.visible ? 12 : 4
            right: controls.left
            rightMargin: 8
            verticalCenter: parent.verticalCenter
        }
        spacing: 4

        StyledText {
            width: parent.width
            elide: Text.ElideRight
            font.pixelSize: 14
            text: root.player?.trackTitle || (root.player?.identity ?? "")
        }

        StyledText {
            width: parent.width
            elide: Text.ElideRight
            color: Theme.muted
            font.pixelSize: 12
            text: root.player?.trackArtist ?? ""
        }
    }

    Row {
        id: controls

        anchors {
            right: parent.right
            rightMargin: 8
            verticalCenter: parent.verticalCenter
        }

        Button {
            enabled: root.player?.canGoPrevious ?? false
            icon: "󰒮"
            onClicked: root.player.previous()
        }

        Button {
            enabled: root.player?.canTogglePlaying ?? false
            icon: root.player?.isPlaying ? "󰏤" : "󰐊"
            onClicked: root.player.togglePlaying()
        }

        Button {
            enabled: root.player?.canGoNext ?? false
            icon: "󰒭"
            onClicked: root.player.next()
        }
    }
}
