import QtQuick
import qs.services

// Clickable row for popups
Rectangle {
    id: root

    property string icon
    property color iconColor: Theme.accent
    property string label
    property string trailing
    property bool interactive: true
    property bool selected: false

    signal triggered

    // Enough to show everything with some space before the trailing text
    implicitWidth: iconLabel.x + iconLabel.width + mainLabel.implicitWidth + (trailing ? trailingLabel.implicitWidth + 24 : 0) + 10
    height: 32
    radius: Theme.radiusSmall
    color: mouse.containsMouse && interactive ? Theme.surfaceHover : selected ? Theme.surface : "transparent"

    StyledText {
        id: iconLabel

        x: 10
        anchors.verticalCenter: parent.verticalCenter
        visible: root.icon !== ""
        width: visible ? 24 : 0
        color: root.iconColor
        text: root.icon
    }

    StyledText {
        id: mainLabel

        anchors {
            left: iconLabel.right
            right: trailingLabel.left
            rightMargin: 8
            verticalCenter: parent.verticalCenter
        }
        elide: Text.ElideRight
        color: root.interactive ? Theme.text : Theme.muted
        font.pixelSize: 13
        text: root.label
    }

    StyledText {
        id: trailingLabel

        anchors {
            right: parent.right
            rightMargin: 10
            verticalCenter: parent.verticalCenter
        }
        color: Theme.muted
        font.pixelSize: 13
        text: root.trailing
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        enabled: root.interactive
        onClicked: root.triggered()
    }
}
