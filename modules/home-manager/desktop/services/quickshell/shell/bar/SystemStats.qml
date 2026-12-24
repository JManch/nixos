import QtQuick
import qs.components
import qs.services

// System resource usage. On laptops it's in the control center instead to save power.
Row {
    id: root

    Repeater {
        // The width of the network usage varies so it has to be first, otherwise it would
        // move the others
        model: [SysStats.network, SysStats.cpu, SysStats.gpu, SysStats.memory]

        delegate: BarItem {
            id: entry

            required property var modelData

            visible: modelData.available
            icon: modelData.icon
            iconColor: modelData.high ? Theme.red : Theme.muted
            text: modelData.text
            textColor: modelData.high ? Theme.red : Theme.text
            details: Component {
                StatDetails {
                    stat: entry.modelData
                }
            }
            onClicked: Config.run(Config.commands.systemMonitor)
        }
    }
}
