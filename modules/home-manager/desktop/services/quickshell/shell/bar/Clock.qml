import QtQuick
import Quickshell
import qs.components
import qs.services

// Click for the calendar and right click for the pomodoro timer
BarItem {
    id: root

    readonly property bool menuOpen: calendar.open || pomodoro.open

    text: Qt.formatDateTime(clock.date, Config.laptop ? "hh:mm" : "hh:mm:ss")
    tooltip: menuOpen ? "" : Qt.formatDateTime(clock.date, "dddd d MMMM")
    onClicked: calendar.toggle()
    onRightClicked: pomodoro.toggle()

    MenuDrawer {
        id: calendar

        target: root
        drawerWidth: 740
        maxHeight: 660

        Calendar {}
    }

    MenuDrawer {
        id: pomodoro

        target: root
        drawerWidth: 340

        PomodoroMenu {}
    }

    SystemClock {
        id: clock

        // Updating it every second isn't free
        enabled: BarState.anyVisible
        precision: Config.laptop ? SystemClock.Minutes : SystemClock.Seconds
    }
}
