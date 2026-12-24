import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services

// System resource usage. Opens the system monitor when clicked.
RowLayout {
    id: root

    signal clicked

    spacing: 8
    uniformCellSizes: true

    Repeater {
        model: [SysStats.cpu, SysStats.gpu, SysStats.memory, SysStats.network]

        delegate: Rectangle {
            id: entry

            required property var modelData

            Layout.fillWidth: true
            visible: modelData.available
            implicitHeight: 52
            radius: Theme.radiusSmall
            color: mouse.containsMouse ? Theme.surfaceHover : Theme.surface

            Column {
                anchors.centerIn: parent
                spacing: 3

                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: Theme.muted
                    font.pixelSize: 11
                    text: entry.modelData.name
                }

                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: entry.modelData.high ? Theme.red : Theme.text
                    font.pixelSize: 14
                    text: entry.modelData.text
                }
            }

            MouseArea {
                id: mouse

                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.clicked()
            }

            HoverPopup {
                target: entry
                targetHovered: mouse.containsMouse

                StatDetails {
                    stat: entry.modelData
                }
            }
        }
    }
}
