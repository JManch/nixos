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
    readonly property int sideMargin: margin

    screen: modelData
    color: "transparent"
    implicitHeight: extent + Config.bar.curve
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

    Rectangle {
        id: background

        readonly property int hiddenOffset: Config.bar.bottom ? root.height : -root.height
        property real offset: root.hidden ? hiddenOffset : 0

        x: root.sideMargin
        y: (Config.bar.bottom ? Config.bar.curve : root.margin) + offset
        width: parent.width - 2 * root.sideMargin
        // Nothing gets rendered once off-screen
        visible: offset !== hiddenOffset
        height: Config.bar.height
        color: Theme.background
        // Square off the corner that the control center is attached to
        radius: Config.bar.radius
        topRightRadius: root.controlOpen && Config.bar.bottom ? 0 : radius
        bottomRightRadius: root.controlOpen && !Config.bar.bottom ? 0 : radius

        Behavior on offset {
            NumberAnimation {
                duration: Theme.normal
                easing.type: Easing.OutCubic
            }
        }

        BarCorner {}

        BarCorner {
            anchors.right: parent.right
            mirrored: true
        }

        ChargeRipple {
            anchors.fill: parent
            origin: content.batteryPosition
            surface: background
        }

        BarContent {
            id: content

            anchors.fill: parent
            monitor: root.monitor
            promptWidth: launcher.open ? launcher.fieldWidth : auth.open ? auth.fieldWidth : 0
            onHostnameClicked: Panels.togglePinnedControl(root.monitor)
        }
    }

    Launcher {
        id: launcher

        bar: root
        maxWidth: content.centerSpace
    }

    AuthPrompt {
        id: auth

        bar: root
        maxWidth: content.centerSpace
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
