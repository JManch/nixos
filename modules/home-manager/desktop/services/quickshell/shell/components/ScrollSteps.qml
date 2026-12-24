import QtQuick
import qs.services

// Turns scrolling into steps. Mouse wheels have notches but touchpads continuously
// report small distances, so each step takes a certain distance instead.
QtObject {
    id: root

    // Distance the fingers have to move on a touchpad for a step. Roughly in pixels, as
    // if the pointer was moved by the same amount.
    property real distance: 40
    // Whether it changes a value instead of moving through something. Moving the fingers up
    // always increases it, even if natural scrolling is enabled.
    property bool adjustsValue: false
    property real accumulated: 0

    signal step(up: bool)

    function handle(wheel: var): void {
        // Only touchpads have a start and end
        const touchpad = wheel.phase !== Qt.NoScrollPhase;
        const direction = touchpad && adjustsValue && Config.values.touchpadNaturalScroll ? -1 : 1;
        const steps = direction * (touchpad ? wheel.pixelDelta.y / Config.values.touchpadScrollFactor / distance : wheel.angleDelta.y / 120);
        // Respond immediately when changing direction
        if (steps * accumulated < 0)
            accumulated = 0;
        accumulated += steps;
        while (Math.abs(accumulated) >= 1) {
            const up = accumulated > 0;
            accumulated -= up ? 1 : -1;
            step(up);
        }
        reset.restart();
    }

    // Don't let leftovers count towards the next time
    property Timer reset: Timer {
        interval: 300
        onTriggered: root.accumulated = 0
    }
}
