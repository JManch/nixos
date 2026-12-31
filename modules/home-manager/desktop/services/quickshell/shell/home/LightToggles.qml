import QtQuick
import QtQuick.Layouts
import qs.components

// What controls the lights automatically
RowLayout {
    id: root

    spacing: 8
    uniformCellSizes: true

    component Toggle: Button {
        required property string entity

        Layout.fillWidth: true
        implicitHeight: 36
        visible: HomeAssistant.exists(entity)
        enabled: HomeAssistant.available(entity)
        active: HomeAssistant.isOn(entity)
    }

    Toggle {
        entity: HomeAssistant.autoLights
        icon: "󱐋"
        label: "Auto"
        onClicked: HomeAssistant.toggle(entity)
    }

    // Click to resume whilst it's paused, and right click to turn it off anyway
    Toggle {
        entity: HomeAssistant.adaptive
        active: HomeAssistant.isOn(entity) && !HomeAssistant.adaptivePaused
        icon: HomeAssistant.adaptivePaused ? "󰏤" : "󰖨"
        label: HomeAssistant.adaptivePaused ? "Paused" : "Adaptive"
        onClicked: HomeAssistant.toggleAdaptive()
        onRightClicked: HomeAssistant.toggle(entity)
    }

    Toggle {
        entity: HomeAssistant.sleepMode
        icon: "󰒲"
        label: "Sleep"
        onClicked: HomeAssistant.toggle(entity)
    }
}
