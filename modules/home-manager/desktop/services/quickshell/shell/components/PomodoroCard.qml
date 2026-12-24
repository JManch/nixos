import QtQuick
import qs.services

Rectangle {
    id: root

    implicitHeight: 72
    radius: Theme.radiusSmall
    color: Theme.surface

    Component.onCompleted: Pomodoro.observers++
    Component.onDestruction: Pomodoro.observers--

    ProgressRing {
        id: ring

        x: 12
        anchors.verticalCenter: parent.verticalCenter
        width: 48
        height: 48
        color: Pomodoro.color
        progress: Pomodoro.progress

        StyledText {
            anchors.centerIn: parent
            color: Pomodoro.color
            font.pixelSize: 18
            text: Pomodoro.icon
        }
    }

    Column {
        anchors {
            left: ring.right
            leftMargin: 12
            right: controls.left
            rightMargin: 8
            verticalCenter: parent.verticalCenter
        }
        spacing: 4

        StyledText {
            width: parent.width
            elide: Text.ElideRight
            font.pixelSize: Pomodoro.active ? 18 : 14
            text: Pomodoro.active ? Format.timer(Pomodoro.seconds) : "Pomodoro"
        }

        Row {
            spacing: 8

            StyledText {
                color: Theme.muted
                font.pixelSize: 12
                text: Pomodoro.active ? (Pomodoro.running ? Pomodoro.label : `${Pomodoro.label} paused`) : `${Pomodoro.settings.focus} min focus, ${Pomodoro.settings.shortBreak} min break`
            }

            // Progress towards the long break
            Row {
                anchors.verticalCenter: parent.verticalCenter
                visible: Pomodoro.active
                spacing: 4

                Repeater {
                    model: Pomodoro.settings.sessions

                    delegate: Rectangle {
                        required property int index
                        // The current session only counts once we reach the break
                        readonly property bool complete: index < Pomodoro.session - (Pomodoro.focusing ? 1 : 0)
                        readonly property bool current: Pomodoro.focusing && index === Pomodoro.session - 1

                        width: 7
                        height: 7
                        radius: 3.5
                        color: complete ? Theme.accent : "transparent"
                        border.width: complete ? 0 : 1.5
                        border.color: current ? Theme.accent : Theme.muted
                    }
                }
            }
        }
    }

    Row {
        id: controls

        anchors {
            right: parent.right
            rightMargin: 8
            verticalCenter: parent.verticalCenter
        }

        Button {
            icon: Pomodoro.running ? "󰏤" : "󰐊"
            onClicked: Pomodoro.toggle()
        }

        Button {
            visible: Pomodoro.active
            icon: "󰒭"
            onClicked: Pomodoro.skip()
        }

        Button {
            visible: Pomodoro.active
            icon: "󰓛"
            onClicked: Pomodoro.stop()
        }
    }
}
