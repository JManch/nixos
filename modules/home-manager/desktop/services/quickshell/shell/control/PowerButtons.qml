import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services

// Anything that would interrupt what we are doing has to be clicked twice
RowLayout {
    id: root

    // Command waiting for its second click
    property string pending

    signal triggered(command: string)

    spacing: 8
    uniformCellSizes: true

    Timer {
        id: timeout

        interval: 3000
        onTriggered: root.pending = ""
    }

    component PowerButton: Rectangle {
        id: button

        required property string icon
        required property var command
        property bool confirm: true
        readonly property bool waiting: root.pending === command

        Layout.fillWidth: true
        implicitHeight: 40
        visible: command !== null
        radius: Theme.radiusSmall
        color: waiting ? Theme.red : mouse.containsMouse ? Theme.surfaceHover : Theme.surface

        Behavior on color {
            ColorAnimation {
                duration: Theme.fast
            }
        }

        StyledText {
            anchors.centerIn: parent
            color: button.waiting ? Theme.background : Theme.text
            font.pixelSize: button.waiting ? 13 : 17
            text: button.waiting ? "Confirm?" : button.icon
        }

        MouseArea {
            id: mouse

            anchors.fill: parent
            hoverEnabled: true
            onClicked: {
                if (button.confirm && !button.waiting) {
                    root.pending = button.command;
                    timeout.restart();
                    return;
                }
                root.pending = "";
                root.triggered(button.command);
            }
        }
    }

    PowerButton {
        icon: "󰤄"
        command: Config.commands.suspend
        confirm: false
    }

    PowerButton {
        icon: "󰜗"
        command: Config.commands.hibernate
    }

    PowerButton {
        icon: "󰜉"
        command: Config.commands.reboot
    }

    PowerButton {
        icon: "⏻"
        command: Config.commands.powerOff
    }
}
