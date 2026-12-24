import QtQuick
import qs.services

// Everything about a stat that doesn't fit in the bar
Item {
    id: root

    required property var stat
    readonly property var rows: stat.rows.filter(row => row[1] !== "")
    readonly property int padding: 16

    implicitWidth: Math.max(210, cores.implicitWidth) + 2 * padding
    implicitHeight: column.implicitHeight + 2 * 12

    Component.onCompleted: SysStats.observers++
    Component.onDestruction: SysStats.observers--

    Column {
        id: column

        x: root.padding
        y: 12
        width: parent.width - 2 * root.padding
        spacing: 10

        Grid {
            id: cores

            visible: root.stat.cores.length > 0
            // Numbered from top to bottom
            flow: Grid.TopToBottom
            rows: Math.ceil(root.stat.cores.length / 2)
            columns: 2
            columnSpacing: 20
            rowSpacing: 2

            Repeater {
                model: root.stat.cores.length

                delegate: Row {
                    id: core

                    required property int index
                    readonly property int usage: root.stat.cores[index] ?? 0
                    readonly property bool high: usage > 90

                    height: 20
                    spacing: 8

                    StyledText {
                        width: 16
                        height: parent.height
                        horizontalAlignment: Text.AlignRight
                        color: Theme.muted
                        font.pixelSize: 12
                        text: core.index + 1
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 72
                        height: 6
                        radius: 3
                        color: Theme.surfaceHover

                        Rectangle {
                            width: parent.width * core.usage / 100
                            height: parent.height
                            radius: 3
                            color: core.high ? Theme.red : Theme.accent

                            Behavior on width {
                                NumberAnimation {
                                    duration: Theme.normal
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }

                    StyledText {
                        width: 34
                        height: parent.height
                        horizontalAlignment: Text.AlignRight
                        color: core.high ? Theme.red : Theme.text
                        font.pixelSize: 12
                        text: `${core.usage}%`
                    }
                }
            }
        }

        Column {
            width: parent.width
            visible: root.rows.length > 0

            Repeater {
                model: root.rows.length

                delegate: Item {
                    id: row

                    required property int index
                    readonly property var content: root.rows[index] ?? ["", ""]

                    width: parent.width
                    height: 22

                    StyledText {
                        height: parent.height
                        color: Theme.muted
                        font.pixelSize: 13
                        text: row.content[0]
                    }

                    StyledText {
                        anchors.right: parent.right
                        height: parent.height
                        font.pixelSize: 13
                        text: row.content[1]
                    }
                }
            }
        }
    }
}
