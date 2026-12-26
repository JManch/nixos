import QtQuick
import qs.components
import qs.services

// Switches between a single month and an overview of the whole year
Item {
    id: root

    readonly property date today: new Date()
    readonly property date currentMonth: new Date(today.getFullYear(), today.getMonth(), 1)
    // First day of the displayed month. Only the year matters in the overview.
    property date month: currentMonth
    property bool overview: false
    readonly property bool showingToday: month.getFullYear() === today.getFullYear() && (overview || month.getMonth() === today.getMonth())

    readonly property int padding: 16
    readonly property int spacing: 12
    readonly property Item view: overview ? yearLoader : monthGrid

    function step(direction: int): void {
        month = new Date(month.getFullYear(), month.getMonth() + direction * (overview ? 12 : 1), 1);
    }

    function toggleOverview(): void {
        // The overview doesn't have a selected month so prefer the current one
        if (overview && showingToday)
            month = currentMonth;
        overview = !overview;
    }

    implicitWidth: view.width + 2 * padding
    implicitHeight: view.height + header.height + spacing + 2 * padding

    component Fade: NumberAnimation {
        duration: Theme.normal
        easing.type: Easing.OutCubic
    }

    // Stays centered next to the bar and has the same layout in both views, so the
    // buttons don't move from under the pointer when the panel changes size
    Item {
        id: header

        anchors.horizontalCenter: parent.horizontalCenter
        y: Config.bar.bottom ? parent.height - height - root.padding : root.padding
        width: monthGrid.width
        height: 30

        component HeaderButton: Button {
            anchors.verticalCenter: parent?.verticalCenter
            implicitWidth: 30
            implicitHeight: 30
        }

        Row {
            height: parent.height

            HeaderButton {
                icon: "󰅁"
                onClicked: root.step(-1)
            }

            StyledText {
                // Fits the longest month so that the arrows stay still
                width: 134
                height: parent.height
                horizontalAlignment: Text.AlignHCenter
                font.weight: Font.Bold
                text: Qt.formatDate(root.month, root.overview ? "yyyy" : "MMMM yyyy")
            }

            HeaderButton {
                icon: "󰅂"
                onClicked: root.step(1)
            }
        }

        Row {
            anchors.right: parent.right
            height: parent.height
            layoutDirection: Qt.RightToLeft
            spacing: 4

            HeaderButton {
                icon: root.overview ? "󰃭" : "󰕰"
                onClicked: root.toggleOverview()
            }

            // Back to today
            HeaderButton {
                visible: !root.showingToday
                icon: "󰃶"
                iconColor: Theme.accent
                onClicked: root.month = root.currentMonth
            }
        }
    }

    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        y: Config.bar.bottom ? root.padding : header.y + header.height + root.spacing
        width: root.view.width
        height: root.view.height

        MonthGrid {
            id: monthGrid

            anchors.horizontalCenter: parent.horizontalCenter
            // Stay next to the header whilst fading
            y: Config.bar.bottom ? parent.height - height : 0
            opacity: root.overview ? 0 : 1
            visible: opacity > 0
            month: root.month
            today: root.today

            Behavior on opacity {
                Fade {}
            }
        }

        Loader {
            id: yearLoader

            anchors.horizontalCenter: parent.horizontalCenter
            y: Config.bar.bottom ? parent.height - height : 0
            // Only created when needed because there are a lot of days in a year
            active: root.overview || opacity > 0
            opacity: root.overview ? 1 : 0

            Behavior on opacity {
                Fade {}
            }

            sourceComponent: Grid {
                columns: 4
                spacing: 8

                Repeater {
                    model: 12

                    delegate: Rectangle {
                        id: card

                        required property int index
                        readonly property date month: new Date(root.month.getFullYear(), index, 1)
                        readonly property bool current: month.getTime() === root.currentMonth.getTime()

                        width: days.width + 16
                        height: days.height + title.height + 16
                        radius: Theme.radiusSmall
                        color: Theme.surface

                        StyledText {
                            id: title

                            x: 14
                            y: 8
                            height: 20
                            color: card.current ? Theme.accent : Theme.text
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            text: Qt.formatDate(card.month, "MMMM")
                        }

                        MonthGrid {
                            id: days

                            x: 8
                            y: title.y + title.height
                            month: card.month
                            today: root.today
                            cellWidth: 22
                            cellHeight: 19
                            fontSize: 11
                            showAdjacent: false
                        }
                    }
                }
            }
        }
    }
}
