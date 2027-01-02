pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// Transcribes what we say and pastes it into the focused window
Singleton {
    id: root

    // Null if disabled
    readonly property var commands: Config.values.dictation ?? null
    readonly property string file: `${Quickshell.env("XDG_RUNTIME_DIR")}/dictation.raw`

    property bool recording: false
    // Whether the recording has any sound yet. Microphones can take a moment to wake up.
    property bool hearing: false
    property bool transcribing: false
    readonly property bool active: recording || transcribing

    // Useful when something else needs the VRAM
    property bool useCpu: false
    // What the current dictation uses, which switching doesn't change
    property bool onCpu: false
    property string last
    // When the key was pressed whilst it's held to record, otherwise 0
    property real heldSince: 0
    // The microphone if we unmuted it. The default could change whilst recording.
    property PwNode unmuted: null

    // Seconds since we started hearing something
    property int elapsed: 0
    // Most recent microphone levels from 0 to 1
    property list<real> levels: Array(8).fill(0)

    onRecordingChanged: {
        hearing = false;
        elapsed = 0;
        levels = Array(8).fill(0);
    }

    // Holding the key records until it's released. Tapping it keeps recording until it's
    // pressed again.
    function press(): void {
        heldSince = 0;
        if (recording)
            stop();
        else if (start())
            heldSince = Date.now();
    }

    function release(): void {
        if (heldSince && Date.now() - heldSince >= 300)
            stop();
        heldSince = 0;
    }

    function start(): bool {
        // Processes take a moment to exit after cancelling
        if (!commands || recorder.running || transcriber.running)
            return false;
        if (!Audio.source) {
            showStatus("No microphone", "alert");
            return false;
        }
        if (Audio.source.audio.muted) {
            unmuted = Audio.source;
            unmuted.audio.muted = false;
        }
        onCpu = useCpu;
        recording = true;
        recorder.running = true;
        // Loads the model whilst we're talking then waits for its input to be closed
        transcriber.stdinEnabled = true;
        transcriber.running = true;
        return true;
    }

    function stop(): void {
        if (recording)
            tail.start();
    }

    function cancel(): void {
        reset();
        transcriber.running = false;
    }

    function reset(): void {
        recording = false;
        transcribing = false;
        tail.stop();
        recorder.running = false;
        remute();
    }

    function remute(): void {
        if (unmuted?.audio)
            unmuted.audio.muted = true;
        unmuted = null;
    }

    function copyLast(): void {
        if (last)
            Quickshell.execDetached([...commands.copy, last]);
        showStatus(last ? "Copied last dictation" : "Nothing to copy", last ? "on" : "alert");
    }

    function toggleCpu(): void {
        useCpu = !useCpu;
        showStatus(`Using the ${useCpu ? "CPU" : "GPU"}`, "on");
    }

    function showStatus(status: string, tone: string): void {
        Osd.showStatus(tone === "on" ? "󰍬" : "󰍭", "Dictation", status, tone);
    }

    Process {
        id: recorder

        command: [...root.commands?.record ?? [], root.file]
        onExited: {
            if (!root.recording)
                return;
            root.remute();
            root.recording = false;
            root.transcribing = true;
            transcriber.stdinEnabled = false;
        }
    }

    Process {
        id: transcriber

        command: [...(root.onCpu ? root.commands?.transcribeCpu : root.commands?.transcribeGpu) ?? [], root.file]
        stdout: StdioCollector {
            id: output
        }
        stderr: StdioCollector {
            id: errors
        }
        onExited: exitCode => {
            // Cancelled
            if (!root.active)
                return;
            root.reset();
            const text = output.text.trim();
            if (exitCode !== 0) {
                console.warn(`Dictation failed: ${errors.text}`);
                root.showStatus("Transcription failed", "alert");
            } else if (!text) {
                root.showStatus("Nothing transcribed", "off");
            } else {
                root.last = text;
                Quickshell.execDetached([...root.commands.paste, text]);
            }
        }
    }

    // Finish the last word if the key is released too early
    Timer {
        id: tail

        interval: 200
        onTriggered: recorder.running = false
    }

    Timer {
        interval: 1000
        running: root.recording
        repeat: true
        onTriggered: {
            root.elapsed++;
            // Probably forgotten about
            if (root.elapsed >= 15 * 60)
                root.stop();
        }
    }

    // Mute is only available on tracked nodes
    PwObjectTracker {
        objects: [root.unmuted]
    }

    PwNodePeakMonitor {
        id: monitor

        node: Audio.source
        enabled: root.recording
        // It's exactly 0 until then
        onPeakChanged: {
            if (root.recording && !root.hearing && peak > 0) {
                root.hearing = true;
                root.elapsed = 0;
            }
        }
    }

    Timer {
        interval: 100
        running: root.recording && Audio.source !== null
        repeat: true
        // Speech is quiet relative to the peak so boost the lower end
        onTriggered: root.levels = [...root.levels.slice(1), Math.sqrt(Math.min(1, monitor.peak))]
    }
}
