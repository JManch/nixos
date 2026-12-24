import QtQuick

// Drawer that's open whilst hovering its target or the drawer itself
Drawer {
    id: root

    required property bool targetHovered
    // Stays closed until the target is hovered again
    property bool suppressed: false

    function close(): void {
        suppressed = targetHovered;
        intent.active = false;
    }

    property HoverIntent intent: HoverIntent {
        source: root.targetHovered && !root.suppressed
        drawer: root.hovered
    }

    open: intent.active
    onFinished: close()
    onTargetHoveredChanged: {
        if (!targetHovered)
            suppressed = false;
    }
}
