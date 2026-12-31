import QtQuick
import qs.components

// Position of the blinds. They only start moving after letting go.
Slider {
    id: root

    readonly property string entity: HomeAssistant.blinds
    property int pending: -1
    readonly property int target: HomeAssistant.blindsTarget

    visible: HomeAssistant.exists(entity)
    enabled: HomeAssistant.available(entity)
    icon: HomeAssistant.blindsPosition > 0 ? "󱀑" : "󰂬"
    value: (pending >= 0 ? pending : HomeAssistant.blindsPosition) / 100
    valueText: pending < 0 && target >= 0 ? `→ ${target}%` : `${Math.round(value * 100)}%`
    valueWidth: 48
    onMoved: value => {
        pending = Math.round(value * 100);
        apply.restart();
    }
    onPressedChanged: {
        if (!pressed && pending >= 0)
            apply.triggered();
    }
    onIconClicked: HomeAssistant.moveBlinds(HomeAssistant.blindsPosition > 0 ? 0 : 100)
    // Closing the panel shouldn't discard it
    Component.onDestruction: apply.triggered()

    Timer {
        id: apply

        interval: 400
        onTriggered: {
            if (root.pressed || root.pending < 0)
                return;
            HomeAssistant.moveBlinds(root.pending);
            root.pending = -1;
            stop();
        }
    }
}
