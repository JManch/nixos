import QtQuick
import qs.components

Button {
    readonly property string entity: HomeAssistant.autoBlinds

    implicitHeight: 36
    visible: HomeAssistant.exists(entity)
    enabled: HomeAssistant.available(entity)
    active: HomeAssistant.isOn(entity)
    icon: "󰖛"
    label: "Auto close"
    onClicked: HomeAssistant.toggle(entity)
}
