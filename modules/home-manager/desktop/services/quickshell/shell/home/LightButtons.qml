import QtQuick
import qs.components
import qs.services

// Individual lights. The spotlights are arranged like they are on the ceiling.
Row {
    id: root

    readonly property var spotlights: HomeAssistant.config.spotlights
    readonly property var lights: HomeAssistant.config.lights.filter(light => HomeAssistant.exists(`light.${light.id}`))
    readonly property real spotWidth: 46
    readonly property real lightWidth: (width - spacing - 3 * spotWidth - 3 * 6) / 2

    spacing: 12

    component Light: Button {
        required property string entity

        implicitHeight: 32
        opacity: HomeAssistant.available(entity) ? 1 : 0.4
        enabled: HomeAssistant.available(entity)
        active: HomeAssistant.isOn(entity)
        onClicked: HomeAssistant.toggle(entity)
    }

    Column {
        spacing: 6

        Repeater {
            model: root.spotlights

            delegate: Row {
                id: row

                required property var modelData

                spacing: 6

                Repeater {
                    model: row.modelData

                    delegate: Light {
                        required property string modelData

                        entity: `light.${modelData}`
                        width: root.spotWidth
                        icon: "󱞛"
                    }
                }
            }
        }
    }

    Grid {
        columns: 2
        spacing: 6

        Repeater {
            model: root.lights

            delegate: Light {
                required property var modelData

                entity: `light.${modelData.id}`
                width: root.lightWidth
                icon: modelData.icon
                label: modelData.name
            }
        }
    }
}
