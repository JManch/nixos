import QtQuick
import qs.services

// Displays everything about an activity
Rectangle {
    id: root

    // Null whilst fading out
    required property var activity
    // Whether a quiet activity is displayed on top of a colored background
    property bool highlighted: false
    readonly property var shown: retained.value
    readonly property bool quiet: shown?.quiet ?? false
    readonly property color foreground: quiet && !highlighted ? Theme.text : Theme.background

    signal peek

    implicitWidth: row.implicitWidth + 2 * row.x
    implicitHeight: 32
    radius: Theme.radiusSmall
    color: quiet ? "transparent" : shown?.color ?? "transparent"

    Behavior on color {
        // Only between activities, not whilst fading in
        enabled: root.opacity === 1

        ColorAnimation {
            duration: Theme.normal
        }
    }

    Retained {
        id: retained

        source: root.activity
    }

    ActivityArea {
        anchors.fill: parent
        enabled: root.activity !== null
        activity: root.shown
        onPeek: root.peek()
        onEnabledChanged: closeMenu()
    }

    Row {
        id: row

        x: root.quiet ? 0 : 12
        height: parent.height
        spacing: 9

        StyledText {
            height: parent.height
            color: root.quiet && !root.highlighted ? Theme.muted : root.foreground
            font.pixelSize: 17
            text: root.shown?.icon ?? ""
        }

        Row {
            anchors.verticalCenter: parent.verticalCenter
            visible: levels.count > 0
            spacing: 2

            Repeater {
                id: levels

                model: root.shown?.levels.length ?? 0

                delegate: Rectangle {
                    required property int index

                    anchors.verticalCenter: parent.verticalCenter
                    width: 3
                    height: 4 + 14 * (root.shown.levels[index] ?? 0)
                    radius: 1.5
                    color: root.foreground
                }
            }
        }

        StyledText {
            height: parent.height
            color: root.foreground
            font.weight: Font.Bold
            text: root.shown?.text ?? ""
        }
    }
}
