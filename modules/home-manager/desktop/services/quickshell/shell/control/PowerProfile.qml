import QtQuick
import Quickshell.Services.UPower
import qs.components
import qs.services

// Slider between the available power profiles. Click or drag to a profile, or scroll
// to step up and down.
Rectangle {
    id: root

    readonly property var profiles: [
        { icon: "󰌪", label: "Saver" },
        { icon: "󰾅", label: "Balanced" },
        { icon: "󰓅", label: "Performance" },
    ].slice(0, PowerProfiles.hasPerformanceProfile ? 3 : 2)

    // Profile under the pointer whilst dragging, only applied on release
    property int pending: -1
    // Profiles are ordered from lowest to highest power
    readonly property int current: pending >= 0 ? pending : PowerProfiles.profile
    readonly property real segment: width / profiles.length

    function apply(profile: int): void {
        profile = Math.max(0, Math.min(profiles.length - 1, profile));
        if (profile !== PowerProfiles.profile)
            PowerProfiles.profile = profile;
    }

    implicitHeight: 40
    radius: Theme.radiusSmall
    color: Theme.surface

    Rectangle {
        x: root.current * root.segment
        width: root.segment
        height: parent.height
        radius: parent.radius
        color: Theme.accent

        Behavior on x {
            NumberAnimation {
                duration: Theme.normal
                easing.type: Easing.OutCubic
            }
        }
    }

    Repeater {
        model: root.profiles

        delegate: Row {
            id: segment

            required property var modelData
            required property int index
            readonly property color foreground: index === root.current ? Theme.background : Theme.text

            x: index * root.segment + (root.segment - width) / 2
            height: root.height
            spacing: 6

            StyledText {
                height: parent.height
                color: segment.foreground
                font.pixelSize: 16
                text: segment.modelData.icon
            }

            StyledText {
                height: parent.height
                color: segment.foreground
                font.pixelSize: 13
                text: segment.modelData.label
            }
        }
    }

    MouseArea {
        function track(x: real): void {
            root.pending = Math.max(0, Math.min(root.profiles.length - 1, Math.floor(x / root.segment)));
        }

        anchors.fill: parent
        preventStealing: true
        onPressed: mouse => track(mouse.x)
        onPositionChanged: mouse => track(mouse.x)
        onReleased: {
            root.apply(root.pending);
            root.pending = -1;
        }
        onCanceled: root.pending = -1
        onWheel: wheel => scroll.handle(wheel)
    }

    ScrollSteps {
        id: scroll

        adjustsValue: true
        distance: 150
        onStep: up => root.apply(PowerProfiles.profile + (up ? 1 : -1))
    }
}
