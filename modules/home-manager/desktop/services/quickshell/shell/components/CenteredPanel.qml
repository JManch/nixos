import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// Panel in the middle of the screen that takes the keyboard whilst it's open
PanelWindow {
    id: root

    required property bool open
    required property int panelWidth
    required property int panelHeight
    // Otherwise it's slightly above the center and the top stays in place regardless of the
    // height
    property bool centered: false
    // Fixed size so that the animations never have to resize the window
    property int maxWidth: panelWidth
    property int maxHeight: panelHeight
    default property alias content: panel.data

    color: "transparent"
    // Centered in the space that isn't taken by the bar
    exclusiveZone: 0
    implicitWidth: Math.min(maxWidth, screen.width - 2 * Theme.gap)
    implicitHeight: maxHeight

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors.top: !centered
    margins.top: centered ? 0 : Math.max(0, Math.min(screen.height / 4, screen.height - implicitHeight - Theme.gap))

    mask: Region {
        item: root.open ? panel : null
    }

    WindowShape {
        id: panel

        anchors.horizontalCenter: parent.horizontalCenter
        y: root.centered ? (parent.height - height) / 2 : 0
        width: Math.min(parent.width, root.panelWidth)
        height: root.panelHeight
        radius: Theme.radius
        border: Theme.border
        opacity: 0

        Component.onCompleted: opacity = Qt.binding(() => root.open ? 1 : 0)

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.fast
            }
        }

        Behavior on height {
            enabled: panel.opacity === 1

            NumberAnimation {
                duration: Theme.fast
                easing.type: Easing.OutCubic
            }
        }
    }
}
