import QtQuick
import QtQuick.Layouts
import qs.components

// Modes of the air conditioning
RowLayout {
    id: root

    readonly property string entity: HomeAssistant.airConditioning
    readonly property var icons: ({ off: "󰐥", auto: "󰁪", heat_cool: "󰁪", heat: "󰈸", cool: "󰜗", dry: "󰖎", fan_only: "󰈐" })

    visible: HomeAssistant.exists(entity)
    enabled: HomeAssistant.available(entity)
    spacing: 6
    uniformCellSizes: true

    Repeater {
        model: HomeAssistant.get(root.entity, "hvac_modes") ?? []

        delegate: Button {
            required property string modelData

            Layout.fillWidth: true
            implicitHeight: 32
            active: HomeAssistant.get(root.entity, "state") === modelData
            icon: root.icons[modelData] ?? ""
            label: icon ? "" : modelData
            onClicked: HomeAssistant.setMode(root.entity, modelData)
        }
    }
}
