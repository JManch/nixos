import QtQuick
import Quickshell.Services.Mpris
import qs.components
import qs.services

// Current track. Click to pause and right click to skip.
Item {
    id: root

    required property real maxWidth
    readonly property MprisPlayer player: Media.player
    readonly property bool playing: player?.isPlaying ?? false
    readonly property string title: player?.trackTitle ?? ""
    readonly property string album: player?.trackAlbum ?? ""
    // Singles usually have the same name as their album
    readonly property string detail: album.toLowerCase() === title.toLowerCase() ? player?.trackArtist ?? "" : album

    // Not worth showing if there's only space for a few letters
    visible: title !== "" && maxWidth >= 100
    height: parent?.height ?? 0
    implicitWidth: row.width

    Row {
        id: row

        height: parent.height
        spacing: 7
        opacity: root.playing ? 1 : 0.4

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.fast
            }
        }

        StyledText {
            id: icon

            height: parent.height
            color: Theme.muted
            font.pixelSize: 16
            text: root.playing ? "󰎇" : "󰏤"
        }

        StyledText {
            height: parent.height
            width: Math.min(implicitWidth, root.maxWidth - icon.width - row.spacing)
            elide: Text.ElideRight
            font.weight: Font.Normal
            text: root.detail ? `${root.title} – ${root.detail}` : root.title
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: event => {
            if (event.button === Qt.RightButton) {
                if (root.player.canGoNext)
                    root.player.next();
            } else if (root.player.canTogglePlaying) {
                root.player.togglePlaying();
            }
        }
    }
}
