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
            readonly property real left: Math.max(root.bar.sideMargin, Math.min(root.bar.width - root.bar.sideMargin - root.drawerWidth, root.center - root.drawerWidth / 2))

            screen: root.bar.screen
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            implicitWidth: root.drawerWidth
            implicitHeight: root.maxHeight

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "shell-drawer"

            anchors {
                top: !Config.bar.bottom
                bottom: Config.bar.bottom
                left: root.target !== null
                right: root.alignRight
            }

            margins {
                top: root.bar.extent
                bottom: root.bar.extent
                left: window.left
                right: root.bar.sideMargin
            }

            mask: Region {
                item: root.passive ? null : panel
            }

            HyprlandFocusGrab {
                active: root.dismissable && root.open
                windows: [window]
                onCleared: root.dismissed()
            }

            Rectangle {
                id: panel

                property real progress: 0

                readonly property real cornerNear: 0
                readonly property real cornerFar: Theme.radius

                x: root.target ? Math.max(0, Math.min(parent.width - width, root.center - window.left - width / 2)) : (parent.width - width) / 2
                width: contentLoader.width
                height: Math.min(contentLoader.implicitHeight, root.maxHeight)
                y: Config.bar.bottom ? parent.height - height * progress : height * (progress - 1)
                color: Theme.background
                clip: true

                topLeftRadius: Config.bar.bottom ? cornerFar : cornerNear
                topRightRadius: topLeftRadius
                bottomLeftRadius: Config.bar.bottom ? cornerNear : cornerFar
                bottomRightRadius: bottomLeftRadius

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
                    y: Config.bar.bottom ? parent.height - height : 0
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
