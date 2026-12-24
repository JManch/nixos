import QtQuick
import Quickshell
import qs.components
import qs.services

// Themed tray menu. Submenus replace the current menu rather than opening
// another window.
Flickable {
    id: root

    required property QsMenuHandle handle
    required property int maxHeight
    property list<QsMenuHandle> path: [handle]
    readonly property int padding: 8

    signal finished

    // Entries load asynchronously
    implicitHeight: opener.children.values.length > 0 ? Math.min(maxHeight, contentHeight) : 0
    contentHeight: column.implicitHeight + 2 * padding
    boundsBehavior: Flickable.StopAtBounds

    QsMenuOpener {
        id: opener

        menu: root.path[root.path.length - 1]
    }

    // Menus are unloaded when nothing has them open, which would destroy the submenu
    // we are displaying. Keep all of its parents open.
    Instantiator {
        model: ScriptModel {
            values: [...root.path]
        }
        delegate: QsMenuOpener {
            required property QsMenuHandle modelData

            menu: modelData
        }
    }

    Column {
        id: column

        x: root.padding
        y: root.padding
        width: root.width - 2 * root.padding

        MenuEntry {
            width: column.width
            visible: root.path.length > 1
            label: "󰁍 Back"
            onTriggered: root.path = root.path.slice(0, -1)
        }

        Repeater {
            model: opener.children

            delegate: Loader {
                id: row

                required property QsMenuEntry modelData

                sourceComponent: modelData.isSeparator ? separator : entry

                Component {
                    id: separator

                    Item {
                        width: column.width
                        height: 9

                        Rectangle {
                            anchors.centerIn: parent
                            width: parent.width - 16
                            height: 1
                            color: Theme.surfaceHover
                        }
                    }
                }

                Component {
                    id: entry

                    MenuEntry {
                        width: column.width
                        label: row.modelData.text
                        interactive: row.modelData.enabled
                        trailing: row.modelData.hasChildren ? "󰅂" : row.modelData.checkState === Qt.Checked ? "󰄬" : ""
                        onTriggered: {
                            if (row.modelData.hasChildren) {
                                root.path = [...root.path, row.modelData];
                                return;
                            }
                            row.modelData.triggered();
                            root.finished();
                        }
                    }
                }
            }
        }
    }
}
