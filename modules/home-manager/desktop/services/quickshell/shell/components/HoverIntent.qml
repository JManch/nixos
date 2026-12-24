import QtQuick

// Becomes active after hovering a source for a moment. Stays active for a grace
// period so that the pointer can move from the source to its drawer.
QtObject {
    id: root

    required property bool source
    required property bool drawer
    property bool active: false

    property Timer openTimer: Timer {
        interval: 200
        running: root.source && !root.active
        onTriggered: root.active = true
    }

    property Timer closeTimer: Timer {
        interval: 300
        running: root.active && !root.source && !root.drawer
        onTriggered: root.active = false
    }
}
