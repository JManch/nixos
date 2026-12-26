import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.components
import qs.services

// Miniature of a workspace, or a placeholder for a new one if there is none
Rectangle {
    id: root

    required property var overview
    required property HyprlandWorkspace workspace
    readonly property bool special: workspace?.name.startsWith("special:") ?? false
    readonly property string selector: !workspace ? String(overview.nextId) : special ? workspace.name : String(workspace.id > 0 ? workspace.id : `name:${workspace.name}`)
    readonly property bool active: workspace?.focused ?? false
    readonly property string label: !workspace ? "󰐕" : Config.bar.workspaceIcons[workspace.name] ?? workspace.name.replace("special:", "")

    // Positions are relative to the layout of all monitors, without scaling
    readonly property var monitor: workspace?.monitor ?? null
    readonly property real factor: monitor ? windows.width * monitor.scale / monitor.width : 0

    width: overview.cellWidth
    height: overview.cellHeight
    radius: Theme.radiusSmall
    color: overview.target === selector || area.containsMouse ? Theme.surfaceHover : Theme.surface

    StyledText {
        anchors.centerIn: parent
        visible: (root.workspace?.toplevels.values.length ?? 0) === 0
        color: Theme.muted
        font.pixelSize: 22
        text: root.label
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        onClicked: {
            Panels.closeLauncher();
            Hyprland.dispatch(root.special ? `hl.dsp.workspace.toggle_special("${root.label}")` : `hl.dsp.focus({ workspace = "${root.selector}" })`);
        }
    }

    Item {
        id: windows

        anchors.fill: parent
        anchors.margins: Theme.border
        clip: true

        Repeater {
            model: ScriptModel {
                values: root.workspace ? Apps.windowsOf(root.workspace) : []
            }

            delegate: WindowPreview {
                required property var modelData

                overview: root.overview
                cell: root
                window: modelData
            }
        }
    }

    // On top of the windows
    Rectangle {
        anchors {
            left: parent.left
            top: parent.top
            margins: 6
        }
        visible: (root.workspace?.toplevels.values.length ?? 0) > 0
        width: Math.max(height, name.implicitWidth + 12)
        height: 22
        radius: 6
        color: root.active ? Theme.accent : Theme.background

        StyledText {
            id: name

            anchors.centerIn: parent
            color: root.active ? Theme.background : Theme.text
            font.pixelSize: 12
            text: root.label
        }
    }
}
