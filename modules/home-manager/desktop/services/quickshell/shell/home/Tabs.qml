import QtQuick
import qs.components
import qs.services

// Looks like the power profile slider
Rectangle {
    id: root

    readonly property var tabs: [
        { icon: "󰌵", label: "Lights" },
        { icon: "󰔏", label: "Climate" },
        { icon: "󰂬", label: "Blinds" },
    ]
    readonly property real segment: width / tabs.length

    implicitHeight: 40
    radius: Theme.radiusSmall
    color: Theme.surface

    Rectangle {
        x: HomeAssistant.tab * root.segment
        width: root.segment
        height: parent.height
        radius: parent.radius
        color: Theme.accent

        Behavior on x {
            NumberAnimation {
                duration: Theme.normal
                easing.type: Easing.OutCubic
            }
        }
    }

    Repeater {
        model: root.tabs

        delegate: MouseArea {
            id: tab

            required property var modelData
            required property int index
            readonly property color foreground: index === HomeAssistant.tab ? Theme.background : Theme.text

            x: index * root.segment
            width: root.segment
            height: root.height
            onClicked: HomeAssistant.tab = index

            Row {
                anchors.centerIn: parent
                spacing: 6

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    color: tab.foreground
                    font.pixelSize: 16
                    text: tab.modelData.icon
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    color: tab.foreground
                    font.pixelSize: 13
                    text: tab.modelData.label
                }
            }
        }
    }
}
