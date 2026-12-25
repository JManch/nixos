import QtQuick
import Quickshell
import qs.components
import qs.services

// Clock or the most important activity, surrounded by the other activities and the
// status of tasks
Item {
    id: root

    // Where the right side of the bar starts
    required property real end
    // Where the content starts
    readonly property real start: leading.x
    // Shows the clock for a moment even though something is ongoing
    property bool peeking: false

    // Takes the place of the clock
    readonly property var activity: peeking ? null : Activities.current
    // The rest, with the most important closest to the center
    readonly property list<var> badges: Activities.active.filter(a => a.badge && a !== activity).reverse()

    component Slide: NumberAnimation {
        duration: Theme.normal
        easing.type: Easing.OutCubic
    }

    component Fade: NumberAnimation {
        duration: Theme.fast
    }

    Timer {
        interval: 5000
        running: root.peeking && !clock.menuOpen
        onTriggered: root.peeking = false
    }

    Connections {
        target: Activities

        function onActiveChanged(): void {
            root.peeking = false;
        }
    }

    // Everything else is positioned around this
    Item {
        id: middle

        anchors.horizontalCenter: parent.horizontalCenter
        width: (root.activity !== null ? pill : clock).width
        height: parent.height

        Behavior on width { Slide {} }
    }

    Clock {
        id: clock

        anchors.horizontalCenter: parent.horizontalCenter
        opacity: root.activity === null ? 1 : 0
        visible: opacity > 0

        Behavior on opacity { Fade {} }
    }

    ActivityPill {
        id: pill

        anchors.centerIn: parent
        activity: root.activity
        opacity: activity !== null ? 1 : 0
        visible: opacity > 0
        onPeek: root.peeking = true

        Behavior on opacity { Fade {} }
    }

    Row {
        id: leading

        anchors.right: middle.left
        height: parent.height

        TaskStatus {
            before: true
            fits: leading.x > 0
            color: Theme.red
            status: "failed"
        }

        Item {
            id: badgeArea

            readonly property int gap: root.activity?.quiet ?? true ? 12 : 6

            width: root.badges.length > 0 ? badgeRow.width + gap : 0
            height: parent.height

            Behavior on width { Slide {} }

            Row {
                id: badgeRow

                anchors {
                    right: parent.right
                    rightMargin: badgeArea.gap
                    verticalCenter: parent.verticalCenter
                }
                spacing: 6

                add: Transition {
                    NumberAnimation {
                        property: "opacity"
                        from: 0
                        to: 1
                        duration: Theme.normal
                    }
                }

                Repeater {
                    model: ScriptModel {
                        values: root.badges
                    }

                    delegate: ActivityBadge {
                        required property var modelData

                        activity: modelData
                        onPeek: root.peeking = true
                    }
                }
            }
        }
    }

    Row {
        id: trailing

        anchors.left: middle.right
        height: parent.height

        TaskStatus {
            fits: trailing.x + x + implicitWidth < root.end
            color: Theme.yellow
            status: "working"
        }

        TaskStatus {
            fits: trailing.x + x + implicitWidth < root.end
            color: Theme.green
            status: "done"
        }
    }
}
