import QtQuick
import qs.components

// Brightness and color temperature of the room
Column {
    id: root

    readonly property string light: HomeAssistant.lights
    readonly property real range: HomeAssistant.maxKelvin - HomeAssistant.minKelvin

    visible: HomeAssistant.exists(light)
    enabled: HomeAssistant.available(light)

    Slider {
        width: parent.width
        icon: HomeAssistant.lightsOn ? "󰌵" : "󰌶"
        dimmed: !HomeAssistant.lightsOn
        value: HomeAssistant.brightness
        valueWidth: 48
        onMoved: value => HomeAssistant.setBrightness(value)
        onIconClicked: HomeAssistant.toggle(root.light)
    }

    Slider {
        width: parent.width
        icon: "󱣖"
        dimmed: HomeAssistant.kelvin === 0
        value: HomeAssistant.kelvin ? Math.max(0, (HomeAssistant.kelvin - HomeAssistant.minKelvin) / root.range) : 0
        valueText: HomeAssistant.kelvin ? `${Math.round(HomeAssistant.kelvin / 50) * 50}K` : "–"
        valueWidth: 48
        onMoved: value => HomeAssistant.setKelvin(HomeAssistant.minKelvin + value * root.range)
    }
}
