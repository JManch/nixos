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

    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    onClicked: event => {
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

    MenuDrawer {
        id: menu

        target: root
        drawerWidth: 340
        content: root.activity?.menu ?? null
    }
}
