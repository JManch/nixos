import QtQuick
import qs.components
import qs.services

// Number of tasks with a status, displayed on either side of the center. Click to go to
// the oldest one.
Item {
    id: root

    required property string status
    required property color color
    // Which side of the center it's on. The gap goes on the side closest to it.
    property bool before: false
    // Whether there's enough space
    required property bool fits
    readonly property int count: Tasks[status]
    readonly property bool active: count > 0
    readonly property int gap: 17
    // Keeps the last text whilst fading out
    property string shownText

    implicitWidth: content.width + gap
    width: active ? implicitWidth : 0
    height: parent.height

    Behavior on width {
        NumberAnimation {
            duration: Theme.normal
            easing.type: Easing.OutCubic
        }
    }

    Binding on shownText {
        when: root.active
        value: `${root.count} ${root.status}`
        restoreMode: Binding.RestoreNone
    }

    Row {
        id: content

        x: root.before ? root.width - width - root.gap : root.gap
        height: parent.height
        spacing: 7
        opacity: root.active && root.fits ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.normal
            }
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 8
            height: 8
            radius: 4
            color: root.color
        }

        StyledText {
            height: parent.height
            color: Theme.muted
            font.pixelSize: 13
            text: root.shownText
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: content
        enabled: content.visible
        hoverEnabled: true
        onClicked: {
            tasks.close();
            Tasks.open(Tasks.list(root.status)[0]);
        }
    }

    HoverDrawer {
        id: tasks

        target: content
        targetHovered: mouse.containsMouse
        drawerWidth: 360

        TaskList {
            status: root.status
        }
    }
}
