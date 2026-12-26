import QtQuick
import Quickshell.Services.UPower
import Quickshell.Widgets
import qs.components
import qs.services

// Ripple across the bar from the battery when a charger is plugged in. Nothing
// exists outside of the animation.
Loader {
    id: root

    // Horizontal position the ripple starts from
    required property real origin
    // Background to match the corners of
    required property WindowShape surface

    active: false

    Connections {
        target: UPower
        enabled: Config.devices.battery

        function onOnBatteryChanged(): void {
            if (!UPower.onBattery)
                root.active = true;
        }
    }

    sourceComponent: ClippingRectangle {
        color: "transparent"
        topLeftRadius: root.surface.topLeftRadius
        topRightRadius: root.surface.topRightRadius
        bottomLeftRadius: root.surface.bottomLeftRadius
        bottomRightRadius: root.surface.bottomRightRadius

        ChargeWave {
            id: wave

            anchors.fill: parent
            origin: root.origin
            color: Theme.green

            NumberAnimation {
                target: wave
                property: "progress"
                running: true
                to: 1
                duration: 1600
                easing.type: Easing.OutSine
                onFinished: root.active = false
            }
        }
    }
}
