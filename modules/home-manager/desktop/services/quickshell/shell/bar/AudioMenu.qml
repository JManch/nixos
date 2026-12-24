import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.components
import qs.services

// Volume and default device selection for outputs and inputs, and the volume of each
// application
Item {
    id: root

    readonly property int padding: 16

    signal finished

    implicitHeight: column.implicitHeight + 2 * padding

    Component.onCompleted: Panels.audioOpen = true
    Component.onDestruction: Panels.audioOpen = false

    component Section: Column {
        id: section

        required property string title
        required property PwNode current
        required property var devices
        required property string icon
        required property real volume
        required property bool muted

        signal selected(device: PwNode)

        width: parent.width
        visible: devices.length > 0
        spacing: 4

        StyledText {
            font.pixelSize: 14
            font.weight: Font.Bold
            text: section.title
        }

        Slider {
            width: parent.width
            visible: section.current !== null
            icon: section.icon
            value: section.volume
            dimmed: section.muted
            onMoved: value => Audio.setVolume(section.current, value)
            onIconClicked: Audio.toggleMute(section.current)
        }

        Repeater {
            model: section.devices

            delegate: MenuEntry {
                required property PwNode modelData

                width: section.width
                selected: modelData === section.current
                icon: selected ? "󰄬" : " "
                label: Audio.describe(modelData)
                onTriggered: section.selected(modelData)
            }
        }
    }

    Column {
        id: column

        x: root.padding
        y: root.padding
        width: parent.width - 2 * root.padding
        spacing: 16

        Section {
            title: "Output"
            current: Audio.sink
            devices: Audio.sinks
            icon: Audio.sinkIcon
            volume: Audio.volume
            muted: Audio.muted
            onSelected: device => Pipewire.preferredDefaultAudioSink = device
        }

        Column {
            width: parent.width
            visible: Audio.streams.length > 0
            spacing: 4

            // Volume is only available on tracked nodes
            PwObjectTracker {
                objects: Audio.streams
            }

            StyledText {
                font.pixelSize: 14
                font.weight: Font.Bold
                text: "Applications"
            }

            Repeater {
                model: ScriptModel {
                    values: [...Audio.streams]
                }

                delegate: Column {
                    id: stream

                    required property PwNode modelData
                    readonly property PwNodeAudio audio: modelData?.audio ?? null

                    width: parent.width

                    StyledText {
                        width: parent.width
                        height: 20
                        elide: Text.ElideRight
                        color: Theme.muted
                        font.pixelSize: 12
                        text: stream.modelData ? Audio.describeStream(stream.modelData) : ""
                    }

                    Slider {
                        width: parent.width
                        icon: Audio.icon(value, dimmed)
                        value: stream.audio?.volume ?? 0
                        dimmed: stream.audio?.muted ?? false
                        onMoved: value => Audio.setVolume(stream.modelData, value)
                        onIconClicked: Audio.toggleMute(stream.modelData)
                    }
                }
            }
        }

        Section {
            title: "Input"
            current: Audio.source
            devices: Audio.sources
            icon: Audio.sourceIcon
            volume: Audio.sourceVolume
            muted: Audio.sourceMuted
            onSelected: device => Pipewire.preferredDefaultAudioSource = device
        }

        Button {
            width: parent.width
            implicitHeight: 36
            visible: Config.commands.audioMixer !== null
            icon: "󰕮"
            label: "Open mixer"
            onClicked: {
                Config.run(Config.commands.audioMixer);
                root.finished();
            }
        }
    }
}
