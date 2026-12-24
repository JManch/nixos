import QtQuick

// Drawer that opens on click and stays open until clicking elsewhere
Drawer {
    function toggle(): void {
        open = !open;
    }

    open: false
    dismissable: true
    onDismissed: open = false
    onFinished: open = false
}
