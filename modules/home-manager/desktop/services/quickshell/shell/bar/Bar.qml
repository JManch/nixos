import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.auth
import qs.components
import qs.control
import qs.launcher
import qs.services

PanelWindow {
    id: root

    required property ShellScreen modelData
    readonly property string monitor: modelData.name
    readonly property bool hidden: BarState.isHidden(monitor)
    readonly property bool launcherOpen: Panels.launcher === monitor
    readonly property bool controlOpen: Panels.control === monitor

    // Space taken from the edge of the screen, for anything attached to the bar
    readonly property int margin: Config.bar.float ? Theme.gap : 0
    readonly property int extent: Config.bar.height + margin
    // Radius of the curves between the bar and the screen edges. Follows the corners of
    // windows with an even gap.
    readonly property int curve: Config.bar.float ? 0 : Theme.radius + Theme.gap

    screen: modelData
    color: "transparent"
    implicitHeight: extent + curve
    // The surface always stays mapped. Changing the zone in a single step means
    // tiled windows only get resized once.
    exclusiveZone: hidden ? 0 : extent

    anchors {
        top: !Config.bar.bottom
        bottom: Config.bar.bottom
        left: true
        right: true
    }

    WlrLayershell.namespace: "shell-bar"

    // Clicks pass through when the bar is hidden
    mask: Region {
        item: root.hidden ? null : background
    }

    HyprlandFocusGrab {
        active: root.controlOpen && Panels.controlPinned
        windows: [root, ...(controlDrawer.window ? [controlDrawer.window] : [])]
        onCleared: Panels.closeControl()
    }

    WindowShape {
        id: background

        readonly property int hiddenOffset: Config.bar.bottom ? root.height : -root.height
        property real offset: root.hidden ? hiddenOffset : 0

        x: root.margin
        y: (Config.bar.bottom ? root.curve : root.margin) + offset
        width: parent.width - 2 * root.margin
        // Nothing gets rendered once off-screen
        visible: offset !== hiddenOffset
        height: Config.bar.height
        // Square off the corner that the control center is attached to
        radius: Config.bar.float ? Theme.radius : 0
        topRightRadius: root.controlOpen && Config.bar.bottom ? 0 : radius
        bottomRightRadius: root.controlOpen && !Config.bar.bottom ? 0 : radius

        Behavior on offset {
            NumberAnimation {
                duration: Theme.normal
                easing.type: Easing.OutCubic
            }
        }

        BarCorner {
            radius: root.curve
        }

        BarCorner {
            radius: root.curve
            anchors.right: parent.right
            mirrored: true
        }

        BarContent {
            id: content

            anchors.fill: parent
            monitor: root.monitor
            onHostnameClicked: Panels.togglePinnedControl(root.monitor)
        }
    }

    Launcher {
        screen: root.screen
    }

    AuthPrompt {
        screen: root.screen
    }

    ActivityOverlay {
        bar: root
    }

    // Hovering the hostname shows the control center
    HoverIntent {
        source: content.hostnameHovered
        drawer: controlDrawer.hovered
        onActiveChanged: {
            if (active && !root.launcherOpen)
                Panels.control = root.monitor;
            else if (root.controlOpen && !Panels.controlPinned)
                Panels.closeControl();
        }
    }

    Drawer {
        id: controlDrawer

        bar: root
        open: root.controlOpen
        alignRight: true
        drawerWidth: 400
        maxHeight: Math.min(960, root.screen.height - root.extent - 40)

        ControlCenter {
            monitor: root.monitor
            maxHeight: controlDrawer.maxHeight
        }
    }
}
