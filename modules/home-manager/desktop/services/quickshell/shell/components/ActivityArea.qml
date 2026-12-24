import QtQuick
import qs.services

// Handles clicks on anything that displays an activity
MouseArea {
    id: root

    required property var activity

    // Requests the clock to be shown for a moment
    signal peek

    function closeMenu(): void {
        menu.open = false;
    }

    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    onClicked: event => {
        popup.close();
        if (event.button === Qt.MiddleButton) {
            activity.middleClicked();
        } else if (event.button === Qt.RightButton) {
            activity.rightClicked();
            if (activity.peekable)
                peek();
        } else {
            activity.clicked();
            if (activity.menu)
                menu.toggle();
        }
    }
    onActivityChanged: closeMenu()

    HoverDrawer {
        id: popup

        target: root
        targetHovered: root.containsMouse && root.enabled && (root.activity?.popup ?? null) !== null
        drawerWidth: 360
        content: root.activity?.popup ?? null
    }

    MenuDrawer {
        id: menu

        target: root
        drawerWidth: 340
        content: root.activity?.menu ?? null
    }
}
