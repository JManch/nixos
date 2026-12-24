import QtQuick
import qs.services

// Only the icon of an activity, for when something more important has the center
Rectangle {
    id: root

    required property var activity

    signal peek

    implicitWidth: 40
    implicitHeight: 32
    radius: Theme.radiusSmall
    color: activity.quiet ? "transparent" : activity.color

    StyledText {
        anchors.centerIn: parent
        height: parent.height
        color: root.activity.quiet ? Theme.muted : Theme.background
        font.pixelSize: 17
        text: root.activity.icon
    }

    ActivityArea {
        anchors.fill: parent
        activity: root.activity
        onPeek: root.peek()
    }
}
