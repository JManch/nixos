import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.services

// A panel that slides out from the edge of the bar, used for everything that opens
// from it. The window only exists whilst the drawer is open. The surface has a fixed
// size so that animating the panel never has to resize it. Content with an implicit
// width can be narrower than the drawer.
Scope {
    id: root

    required property bool open
    // Item in the bar to open next to. Otherwise it opens in the center of the bar, or
    // on the right.
    property Item target: null
    property bool alignRight: false
    property var bar: target?.QsWindow.window ?? null
    property int drawerWidth: 400
    property int maxHeight: 400
    // Clicks pass through
    property bool passive: false
    // Emit dismissed when clicking elsewhere
    property bool dismissable: false
    readonly property bool hovered: loader.item?.hovered ?? false
    readonly property var window: loader.item

    signal dismissed
    // Emitted by the content once there's no reason to keep it open
    signal finished

    readonly property bool isMenu: open && !passive

    onIsMenuChanged: BarState.openMenus += isMenu ? 1 : -1
    Component.onDestruction: {
        if (isMenu)
            BarState.openMenus--;
    }

    // Horizontal center of the target
    property real center: 0

    default property Component content

    onOpenChanged: {
        if (open && target)
            center = target.mapToItem(null, target.width / 2, 0).x;
    }

    // Keep the window alive for the closing animation
    Linger {
        id: linger

        source: root.open
    }

    LazyLoader {
        id: loader

        active: linger.active

        PanelWindow {
            id: window

            readonly property bool hovered: hover.hovered
            // Stay on the screen if the target is close to the edge
            readonly property int shadow: root.bar.floating ? Theme.shadow : 0
            readonly property real left: Math.max(root.bar.margin, Math.min(root.bar.width - root.bar.margin - root.drawerWidth, root.center - root.drawerWidth / 2))

            screen: root.bar.screen
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            implicitWidth: root.drawerWidth + 2 * shadow
            implicitHeight: root.maxHeight + shadow

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "shell-drawer"

            anchors {
                bottom: true
                left: root.target !== null
                right: root.alignRight
            }

            margins {
                bottom: root.bar.extent
                left: window.left - shadow
                right: root.bar.margin - shadow
            }

            mask: Region {
                item: root.passive ? null : panel
            }

            HyprlandFocusGrab {
                active: root.dismissable && root.open
                windows: [window]
                onCleared: root.dismissed()
            }

            WindowShadow {
                visible: window.shadow > 0
                anchors.fill: panel
                opacity: panel.progress
            }

            WindowShape {
                id: panel

                property real progress: 0

                x: window.shadow + (root.target ? Math.max(0, Math.min(root.drawerWidth - width, root.center - window.left - width / 2)) : (root.drawerWidth - width) / 2)
                width: contentLoader.width
                height: Math.min(contentLoader.implicitHeight, root.maxHeight)
                y: parent.height - height * progress
                clip: true

                topLeftRadius: Theme.radius
                topRightRadius: Theme.radius

                Component.onCompleted: progress = Qt.binding(() => root.open && contentLoader.implicitHeight > 0 ? 1 : 0)

                Behavior on progress {
                    NumberAnimation {
                        duration: Theme.normal
                        easing.type: Easing.OutCubic
                    }
                }

                Behavior on width {
                    enabled: panel.progress === 1

                    NumberAnimation {
                        duration: Theme.fast
                        easing.type: Easing.OutCubic
                    }
                }

                Behavior on height {
                    enabled: panel.progress === 1

                    NumberAnimation {
                        duration: Theme.fast
                        easing.type: Easing.OutCubic
                    }
                }

                HoverHandler {
                    id: hover
                }

                Loader {
                    id: contentLoader

                    // Stay attached to the bar whilst the panel changes size
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    width: implicitWidth || root.drawerWidth
                    sourceComponent: root.content

                    Connections {
                        target: contentLoader.item
                        ignoreUnknownSignals: true

                        function onFinished(): void {
                            root.finished();
                        }
                    }
                }
            }
        }
    }
}
