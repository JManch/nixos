import QtQuick
import qs.components
import qs.services

// Base for everything in the bar. Hidden when there is nothing to display.
Item {
    id: root

    property string icon
    property string text
    property color iconColor: Theme.muted
    property int iconSize: 16
    property color textColor: Theme.text
    // For things that are off but can be turned back on from the bar
    property bool dimmed: false
    property string tooltip
    // Shown instead of the tooltip
    property Component details: null
    readonly property bool hovered: mouse.containsMouse

    signal clicked
    signal rightClicked
    signal middleClicked
    signal scrolled(up: bool)

    function hideTooltip(): void {
        tooltipDelay.stop();
        tooltip.open = false;
    }

    visible: icon !== "" || text !== ""
    height: parent?.height ?? 0
    implicitWidth: row.implicitWidth

    Row {
        id: row

        height: parent.height
        spacing: 7
        opacity: root.dimmed ? 0.4 : 1

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.fast
            }
        }

        StyledText {
            visible: root.icon !== ""
            height: parent.height
            color: root.iconColor
            font.pixelSize: root.iconSize
            text: root.icon
        }

        StyledText {
            visible: root.text !== ""
            height: parent.height
            color: root.textColor
            text: root.text
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: event => {
            root.hideTooltip();
            if (event.button === Qt.LeftButton)
                root.clicked();
            else if (event.button === Qt.RightButton)
                root.rightClicked();
            else
                root.middleClicked();
        }
        onWheel: wheel => scroll.handle(wheel)
    }

    ScrollSteps {
        id: scroll

        adjustsValue: true
        onStep: up => root.scrolled(up)
    }

    Timer {
        id: tooltipDelay

        interval: 500
        onTriggered: tooltip.open = root.tooltip !== "" || root.details !== null
    }

    Drawer {
        id: tooltip

        open: false
        target: root
        passive: true
        drawerWidth: 500
        maxHeight: 400
        content: root.details ?? textTooltip
    }

    Component {
        id: textTooltip

        Item {
            implicitWidth: label.implicitWidth + 32
            implicitHeight: label.implicitHeight + 20

            StyledText {
                id: label

                anchors.centerIn: parent
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: 13
                text: root.tooltip
            }
        }
    }

    onHoveredChanged: {
        if (hovered)
            tooltipDelay.restart();
        else
            hideTooltip();
    }
}
