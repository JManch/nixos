pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// State of the dictation daemon, which it writes to files in the runtime directory
Singleton {
    id: root

    readonly property bool recording: status === "recording" || status === "streaming"
    readonly property bool transcribing: status === "transcribing" || status === "outputting"
    readonly property bool active: recording || transcribing

    property string status
    // Seconds since the recording started
    property int elapsed: 0
    // When the recording stops by itself, 0 if unknown
    property int limit: 0
    readonly property int remaining: Math.max(0, limit - elapsed)
    readonly property bool ending: limit > 0 && remaining <= 15
    // Most recent microphone levels from 0 to 1
    property list<real> levels: Array(8).fill(0)

    onRecordingChanged: {
        elapsed = 0;
        levels = Array(8).fill(0);
    }

    component StateFile: FileView {
        required property string name

        path: Config.values.dictationStateDir ? `${Quickshell.env("XDG_RUNTIME_DIR")}/${Config.values.dictationStateDir}/${name}` : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    // Only exists during a recording
    StateFile {
        name: "recording.json"
        onLoaded: root.limit = JSON.parse(text()).max_duration_secs
        onLoadFailed: root.limit = 0
    }

    // How the last recording ended. The daemon sends notifications for failures because
    // they explain how to recover the recording.
    StateFile {
        name: "outcome.json"
        onLoaded: {
            const { outcome, at_ms } = JSON.parse(text());
            const message = ({ no_speech: "No speech detected", empty: "Nothing transcribed" })[outcome];
            // It's still there after restarting
            if (message && Date.now() - at_ms < 3000)
                Osd.showStatus("󰍭", "Dictation", message, "off");
        }
    }

    StateFile {
        name: "state"
        onLoaded: {
            // Empty if we happen to read it in the middle of a write
            const status = text().trim();
            if (status)
                root.status = status;
        }
        onLoadFailed: root.status = ""
    }

    Timer {
        interval: 1000
        running: root.recording
        repeat: true
        onTriggered: root.elapsed++
    }

    PwNodePeakMonitor {
        id: monitor

        node: Audio.source
        enabled: root.recording
    }

    Timer {
        interval: 100
        running: root.recording && Audio.source !== null
        repeat: true
        // Speech is quiet relative to the peak so boost the lower end
        onTriggered: root.levels = [...root.levels.slice(1), Math.sqrt(Math.min(1, monitor.peak))]
    }
}
