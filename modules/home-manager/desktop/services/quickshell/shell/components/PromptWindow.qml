import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// Covers the center of the bar with a field and expands a panel from it. This is a
// separate window because surfaces underneath a fullscreen window don't get drawn, so
// the bar would never be able to raise itself above one. Takes the keyboard whilst open.
PanelWindow {
    id: root

    required property var bar
    required property bool open
    required property int fieldWidth
    required property int panelHeight
    // Fixed size so that the animations never have to resize the window
    property int maxPanelHeight: panelHeight
    property alias field: background.data
    property alias panel: expansion.data

    property real progress: 0

    screen: bar.screen
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    implicitHeight: bar.extent + maxPanelHeight

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors {
        top: !Config.bar.bottom
        bottom: Config.bar.bottom
        left: true
        right: true
    }

    mask: Region {
        item: root.open ? background : null

        Region {
            item: root.open ? expansion : null
        }
    }

    Component.onCompleted: progress = Qt.binding(() => root.open ? 1 : 0)

    Behavior on progress {
        NumberAnimation {
            duration: Theme.normal
            easing.type: Easing.OutCubic
        }
    }

    Rectangle {
        id: background

        readonly property int restingY: Config.bar.bottom ? parent.height - height - root.bar.margin : root.bar.margin

        anchors.horizontalCenter: parent.horizontalCenter
        width: root.fieldWidth
        height: Config.bar.height
        color: Theme.background
        // The other corners are attached to the panel
        bottomLeftRadius: Config.bar.bottom ? Config.bar.radius : 0
        bottomRightRadius: bottomLeftRadius
        topLeftRadius: Config.bar.bottom ? 0 : Config.bar.radius
        topRightRadius: topLeftRadius
        // Fade over the clock if it's there, otherwise slide in from the edge
        y: restingY + (root.bar.hidden ? (1 - root.progress) * root.bar.extent * (Config.bar.bottom ? 1 : -1) : 0)
        opacity: root.bar.hidden ? 1 : root.progress
    }

    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        y: Config.bar.bottom ? 0 : root.bar.extent
        width: root.fieldWidth
        height: root.maxPanelHeight
        clip: true

        Rectangle {
            id: expansion

            width: parent.width
            height: root.panelHeight
            y: Config.bar.bottom ? parent.height - height * root.progress : height * (root.progress - 1)
            color: Theme.background
            topLeftRadius: Config.bar.bottom ? Theme.radius : 0
            topRightRadius: topLeftRadius
            bottomLeftRadius: Config.bar.bottom ? 0 : Theme.radius
            bottomRightRadius: bottomLeftRadius

            Behavior on height {
                enabled: root.progress === 1

                NumberAnimation {
                    duration: Theme.fast
                    easing.type: Easing.OutCubic
                }
            }
        }
    }
}
