import QtQuick
import qs.components
import qs.services

// Target temperature of a climate entity
Row {
    id: root

    required property string entity
    readonly property var target: HomeAssistant.get(entity, "temperature")
    readonly property bool off: HomeAssistant.get(entity, "state") === "off"

    height: 30
    spacing: 2
    enabled: HomeAssistant.available(entity) && typeof target === "number"

    Button {
        implicitWidth: 30
        implicitHeight: parent.height
        icon: "󰍴"
        onClicked: HomeAssistant.stepTemperature(root.entity, -1)
    }

    StyledText {
        width: 52
        height: parent.height
        horizontalAlignment: Text.AlignHCenter
        color: root.off ? Theme.muted : Theme.text
        text: typeof root.target === "number" ? `${root.target.toFixed(1)}°` : "–"
    }

    Button {
        implicitWidth: 30
        implicitHeight: parent.height
        icon: "󰐕"
        onClicked: HomeAssistant.stepTemperature(root.entity, 1)
    }
}
