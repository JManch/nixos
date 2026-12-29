import QtQuick
import Quickshell
import qs.components
import qs.services

Item {
    id: root

    required property SearchField search

    implicitHeight: Math.min(search.listHeight, search.heightOf(Math.max(1, search.results.length)))

    function selectAt(scenePosition: point): void {
        const local = list.mapFromItem(null, scenePosition.x, scenePosition.y);
        // The padding would otherwise select hidden rows and scroll to them
        if (!list.contains(local))
            return;
        const row = list.indexAt(local.x + list.contentX, local.y + list.contentY);
        if (row >= 0)
            root.search.index = row;
    }

    // Scroll by whole rows so that none are cut off at the edges
    function scrollRow(step: int): void {
        const end = Math.max(0, search.results.length * search.rowHeight - list.height);
        const target = Math.max(0, Math.min(end, list.contentY + step * search.rowHeight));
        if (target === list.contentY)
            return;
        list.contentY = target;
        // Keep the selection in view if the mouse isn't over a row
        search.index = Math.max(0, Math.min(search.results.length - 1, search.index + step));
        selectAt(hover.point.scenePosition);
    }

    // Select the row under the mouse, but only when the mouse itself moves. Rows also move
    // beneath a stationary mouse when opening, typing or scrolling with the keyboard.
    HoverHandler {
        id: hover

        property var last: null

        onHoveredChanged: {
            if (!hovered)
                last = null;
        }

        onPointChanged: {
            if (!hovered)
                return;
            const position = point.scenePosition;
            const moved = last && (last.x !== position.x || last.y !== position.y);
            last = Qt.point(position.x, position.y);
            if (!moved)
                return;
            root.selectAt(position);
        }
    }

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => scroll.handle(event)
    }

    ScrollSteps {
        id: scroll

        onStep: up => root.scrollRow(up ? -1 : 1)
    }

    StyledText {
        anchors.centerIn: parent
        visible: root.search.results.length === 0
        color: Theme.muted
        text: "No results"
    }

    ListView {
        id: list

        anchors.fill: parent
        anchors.margins: root.search.padding
        clip: true
        // Scrolling is handled above. This also prevents dragging.
        interactive: false
        // Selection is tracked by the search field. The view would otherwise move its
        // current index as results are inserted.
        currentIndex: -1

        model: ScriptModel {
            values: root.search.overview ? [] : root.search.results
            objectProp: "id"
        }

        Rectangle {
            parent: list.contentItem
            visible: list.count > 0
            z: -1
            y: root.search.index * root.search.rowHeight
            width: list.width
            height: root.search.rowHeight
            radius: Theme.radiusSmall
            color: Theme.surfaceHover

            Behavior on y {
                NumberAnimation {
                    duration: Theme.fast
                    easing.type: Easing.OutCubic
                }
            }
        }

        Connections {
            target: root.search

            function onIndexChanged(): void {
                list.positionViewAtIndex(root.search.index, ListView.Contain);
            }
        }

        delegate: Item {
            id: row

            required property var modelData
            required property int index

            width: list.width
            height: root.search.rowHeight

            AppIcon {
                id: icon

                x: 10
                anchors.verticalCenter: parent.verticalCenter
                implicitSize: 24
                icon: row.modelData.icon
            }

            StyledText {
                anchors {
                    left: icon.right
                    right: detail.left
                    leftMargin: 12
                    rightMargin: 12
                }
                height: parent.height
                elide: Text.ElideRight
                text: row.modelData.title
            }

            StyledText {
                id: detail

                anchors {
                    right: parent.right
                    rightMargin: 10
                }
                width: Math.min(implicitWidth, parent.width * 0.4)
                height: parent.height
                elide: Text.ElideRight
                color: Theme.muted
                font.pixelSize: 13
                text: row.modelData.detail
            }

            TapHandler {
                onTapped: root.search.accept(row.index)
            }
        }
    }
}
