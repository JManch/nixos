import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.components
import qs.services

// Picture of a window from when the overview was opened or it last changed size
Item {
    id: root

    required property var overview
    // Null for a moment if it moved to a workspace that didn't exist
    required property var cell
    readonly property real factor: cell?.factor ?? 0
    required property HyprlandToplevel window
    readonly property var details: window?.lastIpcObject ?? {}
    readonly property bool selected: overview.search.selected?.id === window?.address
    readonly property bool matches: !overview.search.searching || overview.search.results.some(r => r.id === window?.address)
    readonly property bool dragging: overview.dragged?.window === window

    x: ((details.at?.[0] ?? 0) - (cell?.monitor?.x ?? 0)) * factor
    y: ((details.at?.[1] ?? 0) - (cell?.monitor?.y ?? 0)) * factor
    width: (details.size?.[0] ?? 0) * factor
    height: (details.size?.[1] ?? 0) * factor
    z: details.floating ? 1 : 0
    opacity: dragging ? 0.3 : matches ? 1 : 0.2

    // Moving windows changes the size of others. Capturing them fails until their animation has
    // finished, which also stops live captures, so try again until it succeeds.
    readonly property string size: `${details.size}`
    property int attempts: 0
    property int latest: 0
    // Last one that has finished
    property int captured: 0

    onSizeChanged: attempts = 15

    Timer {
        interval: 200
        running: root.attempts > 0
        repeat: true
        onTriggered: {
            root.attempts--;
            root.latest++;
        }
    }

    Behavior on opacity {
        NumberAnimation {
            duration: Theme.fast
        }
    }

    Item {
        id: picture

        anchors.fill: parent
        clip: true

        Rectangle {
            anchors.fill: parent
            radius: 4
            color: Theme.background
        }

        Repeater {
            // Keep the previous one until it can be replaced
            model: ScriptModel {
                values: root.captured === root.latest ? [root.latest] : [root.captured, root.latest]
            }

            delegate: ScreencopyView {
                required property int modelData
                // Not stretched to the size of the window because the picture could be from
                // before it changed
                readonly property real factor: root.factor / (root.cell?.monitor?.scale ?? 1)

                width: sourceSize.width * factor
                height: sourceSize.height * factor
                captureSource: root.window?.wayland ?? null
                onHasContentChanged: {
                    if (!hasContent)
                        return;
                    root.captured = modelData;
                    // Applications may still need a moment to adapt
                    if (Math.abs(height - root.height) < 2 && Math.abs(width - root.width) < 2)
                        root.attempts = Math.min(root.attempts, 2);
                }
                // Text is unreadable without because it gets a lot smaller
                layer.enabled: true
                layer.mipmap: true
                layer.smooth: true
                layer.textureSize: Qt.size(3 * width, 3 * height)
            }
        }

        AppIcon {
            anchors.centerIn: parent
            implicitSize: Math.min(40, parent.width * 0.4, parent.height * 0.4)
            icon: Apps.windowIcon(root.window)
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 4
        color: "transparent"
        border.width: root.selected || mouse.containsMouse ? 2 : 1
        border.color: root.selected ? Theme.accent : mouse.containsMouse ? Theme.muted : Theme.surfaceHover
    }

    MouseArea {
        id: mouse

        property point start

        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onPressed: event => start = Qt.point(event.x, event.y)
        onPositionChanged: event => {
            if (!(pressedButtons & Qt.LeftButton))
                return;
            if (!root.overview.dragged && Math.hypot(event.x - start.x, event.y - start.y) < 8)
                return;
            const { x, y } = mapToItem(root.overview, event.x, event.y);
            root.overview.dragged = { window: root.window, item: picture, selector: root.cell.selector, x, y };
            root.overview.target = root.overview.targetAt(x, y);
        }
        onReleased: event => {
            if (root.overview.dragged) {
                root.overview.drop();
            } else if (event.button === Qt.MiddleButton) {
                Apps.closeWindow(root.window.address);
            } else if (containsMouse) {
                const address = root.window.address;
                root.overview.search.closeThen(() => Apps.focusWindow(address));
            }
        }
        onCanceled: root.overview.dragged = null
    }
}
