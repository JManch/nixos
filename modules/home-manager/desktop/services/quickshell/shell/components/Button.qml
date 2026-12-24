import QtQuick
import qs.services

// Icon with an optional label. Highlighted when active.
Rectangle {
    id: root

    property string icon
    property string label
    property bool active: false
    property color iconColor: active ? Theme.background : Theme.text

    signal clicked
    signal rightClicked

    implicitHeight: 40
    implicitWidth: 20 + (icon ? iconLabel.implicitWidth : 0) + (label ? labelText.implicitWidth : 0) + (icon && label ? row.spacing : 0)
    radius: Theme.radiusSmall
    color: active ? Theme.accent : mouse.containsMouse ? Theme.surfaceHover : Theme.surface

    Behavior on color {
        ColorAnimation {
            duration: Theme.fast
        }
    }

    Row {
        id: row

        readonly property real available: root.width - 20

        anchors.centerIn: parent
        spacing: 8

        StyledText {
            id: iconLabel

            anchors.verticalCenter: parent.verticalCenter
            visible: root.icon !== ""
            color: root.iconColor
            font.pixelSize: 17
            text: root.icon
        }

        StyledText {
            id: labelText

            anchors.verticalCenter: parent.verticalCenter
            visible: root.label !== ""
            width: Math.min(implicitWidth, row.available - (iconLabel.visible ? iconLabel.width + row.spacing : 0))
            elide: Text.ElideRight
            color: root.active ? Theme.background : Theme.text
            font.pixelSize: 13
            text: root.label
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: event => event.button === Qt.RightButton ? root.rightClicked() : root.clicked()
    }
}
