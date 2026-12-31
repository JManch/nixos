import QtQuick
import qs.components
import qs.services

// Name, status and target temperature of a climate entity
Item {
    id: root

    required property string entity
    required property string icon
    required property string name
    readonly property string mode: HomeAssistant.get(entity, "state") ?? ""
    readonly property string action: HomeAssistant.get(entity, "hvac_action") ?? ""
    readonly property bool active: action ? !["off", "idle"].includes(action) : mode !== "off"

    visible: HomeAssistant.exists(entity)
    implicitHeight: 36

    StyledText {
        id: iconLabel

        width: 28
        height: parent.height
        color: root.active ? Theme.accent : Theme.muted
        font.pixelSize: 18
        text: root.icon
    }

    Column {
        anchors.left: iconLabel.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1

        StyledText {
            font.pixelSize: 13
            text: root.name
        }

        StyledText {
            color: Theme.muted
            font.pixelSize: 11
            text: HomeAssistant.describe(root.action || root.mode)
        }
    }

    Stepper {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        entity: root.entity
    }
}
