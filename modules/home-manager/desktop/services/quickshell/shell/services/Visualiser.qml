pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Levels of the audio that is playing. Off until toggled because it constantly redraws.
Singleton {
    id: root

    property bool enabled: false
    // From the lowest to the highest frequency, between 0 and 1
    property list<real> levels

    function toggle(): void {
        enabled = !enabled;
    }

    Process {
        running: root.enabled && BarState.anyVisible
        command: Config.commands.visualiser
        stdout: SplitParser {
            // Raises the quiet ones, which would hardly be visible
            onRead: line => root.levels = line.split(";").filter(v => v !== "").map(v => Math.pow(Number(v) / 1000, 0.7))
        }
    }
}
