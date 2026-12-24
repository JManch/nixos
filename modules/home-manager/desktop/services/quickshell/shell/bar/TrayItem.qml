import QtQuick
import Quickshell.Services.SystemTray
import qs.components
import qs.services

Item {
    id: root

    required property SystemTrayItem modelData

    width: 17
    height: parent?.height ?? 0

    AppIcon {
        anchors.centerIn: parent
        implicitSize: 17
        source: root.modelData.icon
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: event => {
            const wantsMenu = event.button === Qt.RightButton || root.modelData.onlyMenu;
            if (event.button === Qt.MiddleButton)
                root.modelData.secondaryActivate();
            else if (wantsMenu && root.modelData.hasMenu)
                menu.open = true;
            else
                root.modelData.activate();
        }
        onWheel: wheel => scroll.handle(wheel)
    }

    ScrollSteps {
        id: scroll

        onStep: up => root.modelData.scroll(up ? 120 : -120, false)
    }

    MenuDrawer {
        id: menu

        target: root
        drawerWidth: 280
        maxHeight: 600

        TrayMenu {
            handle: root.modelData.menu
            maxHeight: menu.maxHeight
        }
    }
}
