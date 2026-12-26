import QtQuick
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.components
import qs.services

// Picture of a window as of when the overview was opened
Item {
    id: root

    required property var overview
    required property var cell
    required property HyprlandToplevel window
    readonly property var details: window?.lastIpcObject ?? {}
    readonly property bool selected: overview.search.selected?.id === window?.address
    readonly property bool matches: !overview.search.searching || overview.search.results.some(r => r.id === window?.address)
    readonly property bool dragging: overview.dragged?.window === window

    x: ((details.at?.[0] ?? 0) - (cell.monitor?.x ?? 0)) * cell.factor
    y: ((details.at?.[1] ?? 0) - (cell.monitor?.y ?? 0)) * cell.factor
    width: (details.size?.[0] ?? 0) * cell.factor
    height: (details.size?.[1] ?? 0) * cell.factor
    opacity: dragging ? 0.3 : matches ? 1 : 0.2

    Behavior on opacity {
        NumberAnimation {
            duration: Theme.fast
        }
    }

    Item {
        id: picture

        anchors.fill: parent

        Rectangle {
            anchors.fill: parent
            radius: 4
            color: Theme.background
        }

        ScreencopyView {
            id: view

            anchors.fill: parent
            captureSource: root.window?.wayland ?? null
            // Text is unreadable without because it gets a lot smaller
            layer.enabled: true
            layer.mipmap: true
            layer.smooth: true
            layer.textureSize: Qt.size(3 * width, 3 * height)
        }

        AppIcon {
            anchors.centerIn: parent
            // The picture takes a moment
            implicitSize: Math.min(40, parent.width * 0.4, parent.height * 0.4)
            opacity: view.hasContent ? 0 : 1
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
                Panels.closeLauncher();
                Apps.focusWindow(root.window.address);
            }
        }
        onCanceled: root.overview.dragged = null
    }
}
