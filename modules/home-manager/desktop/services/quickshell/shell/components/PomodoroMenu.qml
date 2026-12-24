import QtQuick
import qs.services

// Controls and settings of the pomodoro timer
Item {
    id: root

    readonly property int padding: 16

    implicitHeight: column.implicitHeight + 2 * padding

    component Setting: Item {
        id: setting

        required property string label
        required property string name
        property int step: 5
        property int minimum: step
        property int maximum: 120
        property string unit: " min"
        readonly property int value: Pomodoro.settings[name]

        function change(steps: int): void {
            Pomodoro.configure(name, Math.max(minimum, Math.min(maximum, value + steps * step)));
        }

        width: parent.width
        height: 30

        StyledText {
            height: parent.height
            font.pixelSize: 13
            text: setting.label
        }

        Row {
            anchors.right: parent.right
            height: parent.height
            spacing: 4

            Button {
                implicitWidth: 30
                implicitHeight: parent.height
                icon: "󰍴"
                onClicked: setting.change(-1)
            }

            StyledText {
                width: 64
                height: parent.height
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: 13
                text: `${setting.value}${setting.unit}`
            }

            Button {
                implicitWidth: 30
                implicitHeight: parent.height
                icon: "󰐕"
                onClicked: setting.change(1)
            }
        }
    }

    Column {
        id: column

        x: root.padding
        y: root.padding
        width: parent.width - 2 * root.padding
        spacing: 8

        PomodoroCard {
            width: parent.width
        }

        // Gap between the controls and settings
        Item {
            width: 1
            height: 1
        }

        Setting {
            label: "Focus"
            name: "focus"
        }

        Setting {
            label: "Break"
            name: "shortBreak"
            step: 1
            maximum: 60
        }

        Setting {
            label: "Long break"
            name: "longBreak"
        }

        Setting {
            label: "Sessions"
            name: "sessions"
            step: 1
            maximum: 8
            unit: ""
        }
    }
}
