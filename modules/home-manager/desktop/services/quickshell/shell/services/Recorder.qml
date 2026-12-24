pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// H.264 is the only codec that plays everywhere
Singleton {
    id: root

    readonly property bool active: recorder.running
    // Smallest width and height in physical pixels that hardware encoders support
    readonly property int minimumSize: 128
    // Whether to prioritise quality instead of files that are small enough to share
    property alias highQuality: state.highQuality
    property string file
    // Seconds since the recording started
    property int elapsed: 0

    onActiveChanged: elapsed = 0

    function start(monitor: string): void {
        const { width, height } = Hyprland.monitors.values.find(m => m.name === monitor);
        record(["--output", monitor], width, height);
    }

    // Asks for a selection
    function startRegion(): void {
        if (!active)
            selection.running = true;
    }

    // Size is in physical pixels
    function record(target: list<string>, width: real, height: real): void {
        if (active)
            return;
        // Everything above 1080p gets scaled down. The encoder needs even dimensions.
        const scale = highQuality ? 1 : Math.max(Math.min(1, 1080 / height), minimumSize / Math.min(width, height));
        const resolution = [width, height].map(size => 2 * Math.round(size * scale / 2)).join("x");
        file = `${Config.commands.recordingsDir}/${Qt.formatDateTime(new Date(), "yyyyMMdd-hhmmss")}.mp4`;
        recorder.command = [
            Config.values.shell, "-c", 'mkdir -p "$0" && exec "$@"', Config.commands.recordingsDir,
            Config.commands.recorder,
            ...target,
            "--filename", file,
            "--codec", "avc",
            "--encode-resolution", resolution,
            // Bitrate is per second
            ...(highQuality ? ["--bitrate", "5 MB"] : ["--bitrate", "1 MB", "--max-fps", "60"]),
            // Allows playback to start before the whole file has downloaded
            "--ffmpeg-muxer-options", "movflags=+faststart",
            // What we hear, never the microphone
            ...(Audio.sink ? ["--audio", "--audio-device", `${Audio.sink.name}.monitor`] : []),
        ];
        recorder.running = true;
    }

    // The recorder finalises the file on SIGINT
    function stop(): void {
        recorder.signal(2);
    }

    Timer {
        interval: 1000
        running: root.active
        repeat: true
        onTriggered: root.elapsed++
    }

    // Prints nothing if it was cancelled
    Process {
        id: selection

        command: [Config.commands.selectRegion]
        stdout: StdioCollector {
            onStreamFinished: {
                const match = text.match(/^(-?\d+),(-?\d+) (\d+)x(\d+)/);
                if (!match)
                    return;
                const [x, y, width, height] = match.slice(1).map(Number);
                const monitor = Hyprland.monitors.values.find(m => x >= m.x && y >= m.y && x < m.x + m.width / m.scale && y < m.y + m.height / m.scale);
                // Grow small selections evenly in each direction without leaving the monitor
                const minimum = Math.ceil(root.minimumSize / monitor.scale);
                const grow = (position, size, start, end) => {
                    const grown = Math.max(size, minimum);
                    return [Math.max(start, Math.min(Math.floor(end - grown), Math.round(position - (grown - size) / 2))), grown];
                };
                const [left, w] = grow(x, width, monitor.x, monitor.x + monitor.width / monitor.scale);
                const [top, h] = grow(y, height, monitor.y, monitor.y + monitor.height / monitor.scale);
                root.record(["--geometry", `${left},${top} ${w}x${h}`], w * monitor.scale, h * monitor.scale);
            }
        }
    }

    FileView {
        path: Quickshell.statePath("recorder.json")
        blockLoading: true
        printErrors: false
        onAdapterUpdated: writeAdapter()

        JsonAdapter {
            id: state

            property bool highQuality: false
        }
    }

    Process {
        id: recorder

        stderr: StdioCollector {
            id: errors
        }
        onExited: exitCode => {
            const title = "Screen Recording";
            if (exitCode === 0) {
                Quickshell.execDetached([Config.commands.notifyFile, root.file, title, `Saved to ${root.file}`]);
            } else {
                console.warn(`Recording failed: ${errors.text}`);
                Quickshell.execDetached([Config.commands.notifySend, "--urgency", "critical", title, `Failed: ${errors.text.trim().split("\n").pop()}`]);
            }
        }
    }
}
