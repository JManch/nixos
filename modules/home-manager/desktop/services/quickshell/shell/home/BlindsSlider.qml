import QtQuick
import qs.components
import qs.services

// Position of a blind, or all of them. It only starts moving after letting go.
Item {
    id: root

    required property string entity
    required property string label
    readonly property int position: HomeAssistant.blindPosition(entity)
    readonly property int target: HomeAssistant.blindTarget(entity)
    property int pending: -1

    function apply(): void {
        delay.stop();
        if (pending < 0)
            return;
        HomeAssistant.moveBlind(entity, pending);
        pending = -1;
    }

    visible: HomeAssistant.exists(entity)
    enabled: HomeAssistant.available(entity)
    implicitHeight: slider.implicitHeight

    // Closing the panel shouldn't discard it
    Component.onDestruction: apply()

    StyledText {
        id: name

        width: 76
        height: parent.height
        elide: Text.ElideRight
        color: root.enabled ? Theme.text : Theme.muted
        font.pixelSize: 13
        text: root.label
    }

    Slider {
        id: slider

        anchors.left: name.right
        anchors.right: parent.right
        dimmed: !root.enabled
        icon: root.position > 0 ? "󱀑" : "󰂬"
        value: (root.pending >= 0 ? root.pending : root.position) / 100
        valueText: root.pending < 0 && root.target >= 0 ? `→ ${root.target}%` : `${Math.round(value * 100)}%`
        valueWidth: 54
        onMoved: value => {
            root.pending = Math.round(value * 100);
            delay.restart();
        }
        onPressedChanged: {
            if (!pressed)
                root.apply();
        }
        onIconClicked: HomeAssistant.moveBlind(root.entity, root.position > 0 ? 0 : 100)
    }

    // Scrolling has no end
    Timer {
        id: delay

        interval: 400
        onTriggered: {
            if (!slider.pressed)
                root.apply();
        }
    }
}
