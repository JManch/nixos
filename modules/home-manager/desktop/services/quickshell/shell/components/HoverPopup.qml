import QtQuick
import Quickshell
import qs.services

// Tooltip for items that aren't in the bar
Scope {
    id: root

    required property Item target
    required property bool targetHovered
    property bool open: false

    default property Component content

    onTargetHoveredChanged: open = false

    Timer {
        interval: 500
        running: root.targetHovered
        onTriggered: root.open = true
    }

    Linger {
        id: linger

        source: root.open
    }

    LazyLoader {
        active: linger.active

        PopupWindow {
            color: "transparent"
            visible: true
            implicitWidth: loader.implicitWidth
            implicitHeight: loader.implicitHeight

            anchor {
                item: root.target
                edges: Edges.Top
                gravity: Edges.Top
                adjustment: PopupAdjustment.FlipY | PopupAdjustment.SlideX
                margins {
                    top: -8
                    bottom: -8
                }
            }

            // Click through
            mask: Region {}

            Rectangle {
                id: panel

                anchors.fill: parent
                radius: Theme.radius
                color: Theme.background
                border.width: Theme.border
                border.color: Theme.surfaceHover
                opacity: 0

                Component.onCompleted: opacity = Qt.binding(() => root.open ? 1 : 0)

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.fast
                    }
                }

                Loader {
                    id: loader

                    sourceComponent: root.content
                }
            }
        }
    }
}
