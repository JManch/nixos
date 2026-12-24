import QtQuick
import qs.components
import qs.services

// Days of a single month, starting on Monday
Grid {
    id: root

    required property date month
    required property date today
    property int cellWidth: 38
    property int cellHeight: 32
    property int fontSize: 13
    // Days from the previous and next months that share a week with this one
    property bool showAdjacent: true
    readonly property int leading: (month.getDay() + 6) % 7

    columns: 7

    Repeater {
        model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]

        delegate: StyledText {
            required property string modelData

            width: root.cellWidth
            height: root.cellHeight
            horizontalAlignment: Text.AlignHCenter
            color: Theme.muted
            font.pixelSize: root.fontSize - 1
            text: modelData
        }
    }

    Repeater {
        // Always six weeks so the height doesn't change between months
        model: 42

        delegate: Item {
            id: cell

            required property int index
            readonly property date day: new Date(root.month.getFullYear(), root.month.getMonth(), index - root.leading + 1)
            readonly property bool inMonth: day.getMonth() === root.month.getMonth()
            readonly property bool isToday: inMonth && day.toDateString() === root.today.toDateString()
            readonly property bool weekend: index % 7 >= 5

            width: root.cellWidth
            height: root.cellHeight

            Rectangle {
                anchors.centerIn: parent
                visible: cell.isToday
                width: parent.height - 2
                height: width
                radius: width / 2
                color: Theme.accent
            }

            StyledText {
                anchors.centerIn: parent
                visible: cell.inMonth || root.showAdjacent
                opacity: cell.inMonth ? 1 : 0.35
                color: cell.isToday ? Theme.background : cell.weekend ? Theme.muted : Theme.text
                font.pixelSize: root.fontSize
                font.weight: cell.isToday ? Font.Black : Font.Medium
                text: cell.day.getDate()
            }
        }
    }
}
