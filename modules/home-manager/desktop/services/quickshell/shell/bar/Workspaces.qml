import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.components
import qs.services

// Scrolls to the active workspace if there isn't enough space for all of them
Item {
    id: root

    required property string monitor
    required property real maxWidth
    property var activeCell: null

    implicitWidth: Math.min(row.implicitWidth, maxWidth)
    height: 32
    visible: row.implicitWidth > 0
    clip: row.implicitWidth > width

    // Slides between workspaces. Only outlined if another monitor is focused.
    Rectangle {
        visible: root.activeCell !== null
        x: row.x + slide
        width: root.activeCell?.width ?? 0
        height: parent.height
        radius: Theme.radiusSmall
        color: Qt.alpha(Theme.accent, root.activeCell?.focused ? 1 : 0)
        border.width: Theme.border
        border.color: Theme.accent

        property real slide: root.activeCell?.x ?? 0

        Behavior on slide {
            NumberAnimation {
                duration: Theme.normal
                easing.type: Easing.OutCubic
            }
        }

        Behavior on width {
            NumberAnimation {
                duration: Theme.normal
                easing.type: Easing.OutCubic
            }
        }

        Behavior on color {
            ColorAnimation {
                duration: Theme.normal
            }
        }
    }

    Row {
        id: row

        readonly property real activeCenter: root.activeCell ? root.activeCell.x + root.activeCell.width / 2 : 0

        // Keeps the active workspace in the middle without leaving gaps at the ends
        x: Math.min(0, Math.max(root.width - implicitWidth, root.width / 2 - activeCenter))
        height: parent.height
        spacing: 2

        Behavior on x {
            NumberAnimation {
                duration: Theme.normal
                easing.type: Easing.OutCubic
            }
        }

        Repeater {
            model: ScriptModel {
                // Named workspaces go after numbered ones
                values: Hyprland.workspaces.values
                    .filter(w => w.monitor?.name === root.monitor && !w.name.startsWith("special"))
                    .sort((a, b) => (Number(a.name) || 9999) - (Number(b.name) || 9999) || a.name.localeCompare(b.name))
            }

            delegate: Item {
                id: cell

                required property HyprlandWorkspace modelData
                readonly property bool active: modelData.active
                readonly property bool focused: modelData.focused

                function updateActive(): void {
                    if (active)
                        root.activeCell = cell;
                }

                // Only fade at an edge if there's more past it
                readonly property real fadeLeft: row.x < 0 ? fade(row.x + x) : 1
                readonly property real fadeRight: row.x + row.width > root.width ? fade(root.width - row.x - x - width) : 1

                // Fades out over the last bit before the edge, where distance is negative
                // if it's cut off
                function fade(distance: real): real {
                    return Math.max(0, Math.min(1, (distance + width) / (width + 50)));
                }

                width: label.implicitWidth + 24
                height: parent.height
                opacity: active ? 1 : Math.min(fadeLeft, fadeRight)
                onActiveChanged: updateActive()
                Component.onCompleted: updateActive()

                StyledText {
                    id: label

                    anchors.centerIn: parent
                    color: cell.focused ? Theme.background : cell.active ? Theme.text : Theme.muted
                    font.weight: cell.focused ? Font.Black : Font.Medium
                    text: Config.bar.workspaceIcons[cell.modelData.name] ?? cell.modelData.name

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.normal
                        }
                    }
                }

                // Has a fullscreen window
                Rectangle {
                    anchors {
                        horizontalCenter: parent.horizontalCenter
                        bottom: parent.bottom
                        bottomMargin: 3
                    }
                    visible: BarState.hasFullscreen(cell.modelData)
                    width: 12
                    height: 2
                    radius: 1
                    color: label.color
                }

                TapHandler {
                    // Not by name because ours have an ID, which creates another workspace.
                    // Those without one have a negative ID that would count as relative.
                    onTapped: {
                        const { id, name } = cell.modelData;
                        Hyprland.dispatch(`hl.dsp.focus({ workspace = ${id > 0 ? id : `"name:${name}"`} })`);
                    }
                }

                HoverHandler {
                    id: hover

                    onHoveredChanged: {
                        if (hovered)
                            previewDelay.restart();
                        else
                            previewDelay.stop();
                        preview.open = false;
                    }
                }

                Timer {
                    id: previewDelay

                    interval: 300
                    onTriggered: preview.open = cell.modelData.toplevels.values.length > 0
                }

                Drawer {
                    id: preview

                    open: false
                    target: cell
                    passive: true
                    maxHeight: 80

                    WorkspacePreview {
                        workspace: cell.modelData
                    }
                }
            }
        }
    }

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => scroll.handle(event)
    }

    ScrollSteps {
        id: scroll

        distance: 200
        onStep: up => Hyprland.dispatch(`hl.dsp.focus({ workspace = "${up ? "m-1" : "m+1"}" })`)
    }
}
