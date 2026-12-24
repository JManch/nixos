import QtQuick
import qs.services

// Displays a service status defined by the `indicators` nix option
BarItem {
    required property string modelData
    readonly property var spec: Config.indicators[modelData]

    visible: Indicators.isActive(modelData)
    icon: spec.icon
    text: spec.text
    onClicked: Config.run(spec.onClick)
    onRightClicked: Config.run(spec.onRightClick)
    onMiddleClicked: Config.run(spec.onMiddleClick)
}
