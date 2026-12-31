import QtQuick
import qs.components
import qs.services

// Header and connection of the page. The content only exists once there is something to show.
Item {
    id: root

    readonly property int padding: 16
    default property Component content

    signal back

    implicitHeight: column.implicitHeight + 2 * padding

    Component.onCompleted: HomeAssistant.users += 1
    Component.onDestruction: HomeAssistant.users -= 1

    Column {
        id: column

        x: root.padding
        y: root.padding
        width: parent.width - 2 * root.padding
        spacing: 12

        Item {
            width: parent.width
            height: 30

            Button {
                id: backButton

                implicitWidth: 30
                implicitHeight: 30
                icon: "󰅁"
                onClicked: root.back()
            }

            StyledText {
                anchors.left: backButton.right
                anchors.leftMargin: 10
                height: parent.height
                font.weight: Font.Bold
                text: "Home"
            }

            StyledText {
                anchors.right: parent.right
                height: parent.height
                visible: HomeAssistant.available(HomeAssistant.temperature)
                color: Theme.muted
                font.pixelSize: 13
                text: `󰔏 ${Number(HomeAssistant.get(HomeAssistant.temperature, "state")).toFixed(1)}°`
            }
        }

        StyledText {
            width: parent.width
            height: 80
            visible: !HomeAssistant.ready
            horizontalAlignment: Text.AlignHCenter
            color: Theme.muted
            font.pixelSize: 13
            text: HomeAssistant.failed ? "Home Assistant unavailable" : "Connecting…"
        }

        Loader {
            width: parent.width
            active: HomeAssistant.ready
            visible: active
            sourceComponent: root.content
        }
    }
}
