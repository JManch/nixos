import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.components
import qs.services

// Miniature of every workspace. Windows can be dragged between them.
Item {
    id: root

    required property SearchField search
    required property ShellScreen screen
    required property real maxWidth
    required property real maxHeight

    readonly property int padding: 12
    readonly property int spacing: 10
    readonly property var workspaces: Apps.workspaces()
    readonly property var normal: workspaces.filter(w => !w.name.startsWith("special:"))
    readonly property var special: workspaces.filter(w => w.name.startsWith("special:") && w.toplevels.values.length > 0)
    // Dropping a window here creates it
    readonly property int nextId: Math.max(0, ...normal.map(w => w.id).filter(id => id > 0 && id < 1000)) + 1

    readonly property int columns: Math.max(3, Math.min(5, Math.ceil(Math.sqrt(normal.length + 1) * 1.2), normal.length + 1))
    readonly property int rows: Math.ceil((normal.length + 1) / columns) + Math.ceil(special.length / columns)
    // As big as possible
    readonly property real cellWidth: Math.floor(Math.min(360, (maxWidth - 2 * padding + spacing) / columns - spacing, ((maxHeight - padding + spacing) / rows - spacing - 2 * Theme.border) * screen.width / screen.height))
    // The part inside of the border has the shape of the monitor. Otherwise the bottom of windows
    // gets cut off.
    readonly property real cellHeight: Math.ceil((cellWidth - 2 * Theme.border) * screen.height / screen.width) + 2 * Theme.border

    readonly property var cells: [...grid.children, ...specialGrid.children].filter(c => c.workspace)

    // Window that is being dragged and the workspace underneath it
    property var dragged: null
    property string target

    function targetAt(x: real, y: real): string {
        for (const cells of [grid, specialGrid]) {
            const position = mapToItem(cells, x, y);
            const cell = cells.childAt(position.x, position.y);
            if (cell?.selector)
                return cell.selector;
        }
        return "";
    }

    function drop(): void {
        if (dragged && target && target !== dragged.selector)
            Apps.moveWindow(dragged.window.address, target);
        dragged = null;
        target = "";
    }

    implicitWidth: columns * (cellWidth + spacing) - spacing + 2 * padding
    implicitHeight: rows * (cellHeight + spacing) - spacing + padding

    // Positions are only known after a refresh
    Component.onCompleted: Hyprland.refreshToplevels()

    Connections {
        target: Hyprland
        enabled: root.visible

        function onRawEvent(event: HyprlandEvent): void {
            if (/^(openwindow|closewindow|movewindow|changefloatingmode|fullscreen)$/.test(event.name))
                Hyprland.refreshToplevels();
        }
    }

    Column {
        x: root.padding
        spacing: root.spacing

        Grid {
            id: grid

            columns: root.columns
            spacing: root.spacing

            Repeater {
                model: ScriptModel {
                    values: [...root.normal, null]
                }

                delegate: WorkspaceCell {
                    required property var modelData

                    overview: root
                    workspace: modelData
                }
            }
        }

        Grid {
            id: specialGrid

            visible: root.special.length > 0
            columns: root.columns
            spacing: root.spacing

            Repeater {
                model: ScriptModel {
                    values: root.special
                }

                delegate: WorkspaceCell {
                    required property var modelData

                    overview: root
                    workspace: modelData
                }
            }
        }
    }

    // Not part of the cells because their pictures would be lost when they move to another one
    Repeater {
        model: ScriptModel {
            values: [...Hyprland.toplevels.values]
        }

        delegate: Item {
            id: slot

            required property HyprlandToplevel modelData

            WindowPreview {
                overview: root
                window: slot.modelData
                cell: root.cells.find(c => c.workspace === window?.workspace) ?? null
                parent: cell?.windows ?? slot
                visible: cell !== null
            }
        }
    }

    // Follows the pointer
    ShaderEffectSource {
        visible: root.dragged !== null
        sourceItem: root.dragged?.item ?? null
        live: false
        x: (root.dragged?.x ?? 0) - width / 2
        y: (root.dragged?.y ?? 0) - height / 2
        width: root.dragged?.item.width ?? 0
        height: root.dragged?.item.height ?? 0
        opacity: 0.85
    }
}
