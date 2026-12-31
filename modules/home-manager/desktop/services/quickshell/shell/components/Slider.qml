import QtQuick
import qs.services

Item {
    id: root

    property string icon
    property real value
    property bool dimmed: false
    property string valueText: `${Math.round(value * 100)}%`
    property real valueWidth: 40
    readonly property bool pressed: mouseArea.pressed

    signal moved(value: real)
    signal iconClicked

    implicitHeight: 32

    StyledText {
        id: iconLabel

        width: 28
        height: parent.height
        color: root.dimmed ? Theme.muted : Theme.text
        font.pixelSize: 18
        text: root.icon

        TapHandler {
            onTapped: root.iconClicked()
        }
    }

    Item {
        id: track

        anchors {
            left: iconLabel.right
            right: valueLabel.left
            rightMargin: 8
        }
        height: parent.height

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 8
            radius: 4
            color: Theme.surfaceHover

            Rectangle {
                width: Math.max(height, parent.width * Math.min(1, root.value))
                height: parent.height
                radius: 4
                color: root.dimmed ? Theme.muted : Theme.accent
            }
        }

        MouseArea {
            id: mouseArea

            function update(x: real): void {
                root.moved(Math.max(0, Math.min(1, x / width)));
            }

            anchors.fill: parent
            preventStealing: true
            onPressed: mouse => update(mouse.x)
            onPositionChanged: mouse => update(mouse.x)
            onWheel: wheel => scroll.handle(wheel)
        }
    }

    StyledText {
        id: valueLabel

        anchors.right: parent.right
        width: root.valueWidth
        height: parent.height
        horizontalAlignment: Text.AlignRight
        color: root.dimmed ? Theme.muted : Theme.text
        text: root.valueText
    }

    ScrollSteps {
        id: scroll

        adjustsValue: true
        distance: 80
        onStep: up => root.moved(Math.max(0, Math.min(1, root.value + (up ? 0.05 : -0.05))))
    }
}
