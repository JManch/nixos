pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Status of services such as gamemode or lan-mouse. Checked once at startup and
// again whenever `qs ipc call shell refresh <name>` is called, which the
// services do themselves as they start and stop.
Singleton {
    id: root

    readonly property list<string> names: Object.keys(Config.indicators)
    property var active: ({})

    function isActive(name: string): bool {
        return active[name] ?? false;
    }

    function refresh(name: string): bool {
        const index = names.indexOf(name);
        if (index === -1)
            return false;
        checks.objectAt(index).running = true;
        return true;
    }

    Instantiator {
        id: checks

        model: root.names
        delegate: Process {
            required property string modelData

            running: true
            command: [Config.values.shell, "-c", Config.indicators[modelData].check]
            onExited: exitCode => {
                const spec = Config.indicators[modelData];
                const active = exitCode === 0;
                // Don't show the initial state
                if (spec.osd && modelData in root.active && root.active[modelData] !== active)
                    Osd.showSwitch(spec.icon, spec.title, active);
                root.active = Object.assign({}, root.active, { [modelData]: active });
            }
        }
    }
}
