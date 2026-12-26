import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// Panel slightly above the center of the screen that takes the keyboard whilst it's open
PanelWindow {
    id: root

    required property bool open
    required property int panelWidth
    required property int panelHeight
    // Fixed size so that the animations never have to resize the window
    property int maxWidth: panelWidth
    property int maxHeight: panelHeight
    default property alias content: panel.data

    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: Math.min(maxWidth, screen.width - 2 * Theme.gap)
    implicitHeight: maxHeight

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors.top: true
    // The top stays in place regardless of the height
    margins.top: Math.max(0, Math.min(screen.height / 4, screen.height - implicitHeight - Theme.gap))

    mask: Region {
        item: root.open ? panel : null
    }

    WindowShape {
        id: panel

        anchors.horizontalCenter: parent.horizontalCenter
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
