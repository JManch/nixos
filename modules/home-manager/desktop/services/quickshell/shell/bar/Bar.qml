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
    readonly property bool pinned: BarState.isPinned(monitor)
    readonly property bool hidden: !BarState.isVisible(monitor)
    // Slides over windows instead of taking up space
    readonly property bool peeking: hoverIntent.active || (BarState.held && Panels.focusedScreen === monitor) || controlOpen
    readonly property bool launcherOpen: Panels.launcher === monitor
    readonly property bool controlOpen: Panels.control === monitor

    // Floats when it's above windows, otherwise it's attached to the edge of the screen
    property bool floating: true
    // Far enough inside of windows to keep their borders and corners visible
    readonly property int margin: floating ? 3 * Theme.gap : 0
    readonly property int radius: floating ? Theme.radius : 0
    // Radius of the curves between the bar and the screen edges. Follows the corners of
    // windows with an even gap.
    readonly property int curve: floating ? 0 : Theme.radius + Theme.gap
    // Space for the curves or shadow
    readonly property int overhang: floating ? Theme.shadow : curve
    // Space taken from the edge of the screen, for anything attached to the bar
    readonly property int extent: Config.bar.height + margin

    screen: modelData
    color: "transparent"
    implicitHeight: extent + overhang
    // The surface always stays mapped. Changing the zone in a single step means
    // tiled windows only get resized once.
    exclusiveZone: pinned ? extent : 0

    function updateGaps(): void {
        if (Config.commands.setSingleWindowGaps)
            Quickshell.execDetached([Config.commands.setSingleWindowGaps, monitor, String(pinned)]);
    }

    onPinnedChanged: updateGaps()
    Component.onCompleted: updateGaps()

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "configreloaded")
                root.updateGaps();
        }
    }

    onPeekingChanged: BarState.setPeeking(monitor, peeking)

    anchors {
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "shell-bar"

    // Clicks pass through when the bar is hidden
    mask: Region {
        item: root.hidden ? null : background

        Region {
            item: edge
        }
    }

    // Keeps its shape until it's out of sight
    Binding {
        root.floating: !root.pinned
        when: !root.hidden || !background.visible
        restoreMode: Binding.RestoreNone
    }

    HoverIntent {
        id: hoverIntent

        source: edgeHover.hovered || barHover.hovered
        drawer: BarState.openMenus > 0
    }

    Item {
        id: edge

        anchors.bottom: parent.bottom
        width: parent.width
        // Includes the gap below the bar so that it doesn't hide from there
        height: root.hidden ? 1 : Math.max(1, root.margin)

        HoverHandler {
            id: edgeHover
        }
    }

    HyprlandFocusGrab {
        active: root.controlOpen && Panels.controlPinned
        windows: [root, ...(controlDrawer.window ? [controlDrawer.window] : [])]
        onCleared: Panels.closeControl()
    }

    WindowShadow {
        visible: root.floating && background.visible
        anchors.fill: background
    }

    WindowShape {
        id: background

        // Far enough for either shape
        readonly property int hiddenOffset: Config.bar.height + 3 * Theme.gap + Theme.shadow
        property real offset: root.hidden ? hiddenOffset : 0

        x: root.margin
        y: root.overhang + offset
        width: parent.width - 2 * root.margin
        // Nothing gets rendered once off-screen
        visible: offset !== hiddenOffset
        height: Config.bar.height
        // Square off the corner that the control center is attached to
        radius: root.radius
        topRightRadius: root.controlOpen ? 0 : radius

        Behavior on offset {
            NumberAnimation {
                duration: Theme.normal
                easing.type: Easing.OutCubic
            }
        }

        HoverHandler {
            id: barHover
        }

        BarCorner {
            radius: root.curve
        }

        BarCorner {
            radius: root.curve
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
            floating: root.floating
            promptWidth: auth.open ? auth.fieldWidth : 0
            onHostnameClicked: Panels.togglePinnedControl(root.monitor)
        }
    }

    Launcher {
        screen: root.screen
    }

    AuthPrompt {
        id: auth

        bar: root
        maxWidth: content.centerSpace
    }

    ActivityOverlay {
        bar: root
    }

    PrivacyOverlay {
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
