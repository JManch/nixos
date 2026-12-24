import QtQuick
import qs.components
import qs.services

// What the password is for
Item {
    id: root

    readonly property int padding: 16

    implicitHeight: Math.max(tile.height, column.implicitHeight) + 2 * padding

    Rectangle {
        id: tile

        x: root.padding
        y: root.padding
        width: 44
        height: 44
        radius: 12
        color: Qt.alpha(Theme.accent, 0.16)

        StyledText {
            anchors.centerIn: parent
            color: Theme.accent
            font.pixelSize: 22
            text: "󰒃"
        }
    }

    Column {
        id: column

        anchors {
            left: tile.right
            right: parent.right
            leftMargin: 14
            rightMargin: root.padding
        }
        y: root.padding
        spacing: 5

        StyledText {
            width: parent.width
            wrapMode: Text.Wrap
            // Comes from applications
            textFormat: Text.PlainText
            maximumLineCount: 8
            elide: Text.ElideRight
            lineHeight: 1.1
            font.pixelSize: 14
            text: Auth.message
        }

        StyledText {
            width: parent.width
            elide: Text.ElideMiddle
            textFormat: Text.PlainText
            color: Theme.muted
            font.pixelSize: 12
            text: Auth.action
        }
    }
}
