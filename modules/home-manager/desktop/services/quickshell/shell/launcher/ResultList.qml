import QtQuick
import Quickshell
import qs.components
import qs.services

Item {
    id: root

    required property SearchField search

    implicitHeight: Math.min(search.listHeight, search.heightOf(Math.max(1, search.results.length)))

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
        boundsBehavior: Flickable.StopAtBounds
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
