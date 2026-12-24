import QtQuick
import qs.services

// Agents and commands with a status. Click to go to one.
Item {
    id: root

    required property string status
    readonly property int padding: 10
    readonly property list<var> tasks: Tasks.list(status)

    signal finished

    // Only as wide as the longest one, up to the width of the drawer
    implicitWidth: Math.min(360, Array.from(column.children).reduce((widest, entry) => Math.max(widest, entry.implicitWidth), 0) + 2 * padding)
    implicitHeight: tasks.length > 0 ? column.implicitHeight + 2 * padding : 0

    Component.onCompleted: Qt.callLater(Tasks.refresh)

    Column {
        id: column

        x: root.padding
        y: root.padding
        width: parent.width - 2 * root.padding
        spacing: 2

        Repeater {
            model: root.tasks

            delegate: MenuEntry {
                required property var modelData
                readonly property string description: modelData.description && modelData.description !== modelData.name ? `: ${modelData.description}` : ""

                width: column.width
                label: `${modelData.name}${description}`.replace(/\s+/g, " ")
                trailing: Format.duration(Math.max(0, Date.now() - modelData.time) / 1000)
                onTriggered: {
                    Tasks.open(modelData);
                    root.finished();
                }
            }
        }
    }
}
