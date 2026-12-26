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
        bottom: true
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

    // Not on top of the bar
    Item {
        anchors {
            fill: parent
            bottomMargin: root.bar.hidden ? 0 : root.bar.extent
        }
        visible: root.bar.floating
        clip: true

        WindowShadow {
            x: background.x
            y: root.maxPanelHeight - expansion.height
            width: root.fieldWidth
            height: expansion.height + (root.bar.hidden ? Config.bar.height : 0)
            opacity: root.progress
        }
    }

    WindowShape {
        id: background

        anchors.horizontalCenter: parent.horizontalCenter
        width: root.fieldWidth
        height: Config.bar.height
        // The other corners are attached to the panel
        bottomLeftRadius: root.bar.radius
        bottomRightRadius: root.bar.radius
        // Fade over the clock if it's there, otherwise slide in from the edge
        y: root.maxPanelHeight + (root.bar.hidden ? (1 - root.progress) * root.bar.extent : 0)
        opacity: root.bar.hidden ? 1 : root.progress
    }

    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.fieldWidth
        height: root.maxPanelHeight
        clip: true

        WindowShape {
            id: expansion

            width: parent.width
            height: root.panelHeight
            y: parent.height - height * root.progress
            topLeftRadius: Theme.radius
            topRightRadius: Theme.radius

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
