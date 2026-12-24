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

    readonly property var bubble: Activities.active.find(a => !a.quiet && (!peeking || a.keepClock)) ?? null
    // Bubble around the clock or a quiet activity
    readonly property var wrapper: bubble?.keepClock ? bubble : null
    // Takes the place of the clock
    readonly property var activity: wrapper === null && bubble !== null ? bubble : peeking ? null : Activities.active.find(a => a.quiet) ?? null
    // The rest, with the most important closest to the center
    readonly property list<var> badges: Activities.active.filter(a => a.badge && a !== wrapper && a !== activity).reverse()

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

    // Everything else is positioned around this. Only visible for the wrapper.
    Rectangle {
        id: middle

        // Distance from the center of the bar. The icon doesn't move the clock.
        property real leftExtent: (root.activity !== null ? pill : clock).width / 2 + (root.wrapper !== null ? wrapperArea.width : 0)
        property real rightExtent: (root.activity !== null ? pill : clock).width / 2 + (root.wrapper !== null ? 12 : 0)

        anchors.verticalCenter: parent.verticalCenter
        x: parent.width / 2 - leftExtent
        width: leftExtent + rightExtent
        height: 32
        radius: Theme.radiusSmall
        color: retained.value?.color ?? "transparent"
        opacity: root.wrapper !== null ? 1 : 0
        visible: opacity > 0

        Behavior on leftExtent { Slide {} }
        Behavior on rightExtent { Slide {} }
        Behavior on opacity { Fade {} }

        Retained {
            id: retained

            source: root.wrapper
        }

        ActivityArea {
            id: wrapperArea

            width: wrapperIcon.width + 21
            height: parent.height
            enabled: root.wrapper !== null
            activity: retained.value
            onPeek: root.peeking = true

            StyledText {
                id: wrapperIcon

                x: 12
                height: parent.height
                color: Theme.background
                font.pixelSize: 17
                text: retained.value?.icon ?? ""
            }
        }
    }

    Clock {
        id: clock

        anchors.horizontalCenter: parent.horizontalCenter
        textColor: root.wrapper !== null ? Theme.background : Theme.text
        opacity: root.activity === null ? 1 : 0
        visible: opacity > 0

        Behavior on opacity { Fade {} }
    }

    ActivityPill {
        id: pill

        anchors.centerIn: parent
        activity: root.activity
        highlighted: root.wrapper !== null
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

            readonly property int gap: root.bubble === null ? 12 : 6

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
