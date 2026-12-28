pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// There are no change events for these so they have to be polled. Everything is
// read straight from procfs/sysfs on a single timer that only runs whilst they
// are visible, which is only when the control center is open if they aren't in the bar.
Singleton {
    id: root

    // Everything we have stats of
    readonly property Stat cpu: Stat {
        name: "CPU"
        icon: ""
        text: `${root.cpuUsage}%`
        high: root.cpuUsage > 90
        cores: root.cores
        rows: [["Temperature", root.formatTemperature(root.cpuTemperature)]]
    }
    readonly property Stat gpu: Stat {
        name: "GPU"
        icon: "󰾲"
        text: `${root.gpuUsage}%`
        available: Config.devices.gpuBusyPath !== null
        rows: [["VRAM", root.vramTotal > 0 ? `${root.formatMemory(root.vramUsed)} / ${root.formatMemory(root.vramTotal)}` : ""], ["Temperature", root.formatTemperature(root.gpuTemperature)]]
    }
    readonly property Stat memory: Stat {
        name: "Memory"
        icon: ""
        text: root.formatMemory(root.memoryUsed)
        high: root.memoryUsed > 0.9 * root.memoryInfo.MemTotal
        // Same as `free` except the ZFS cache counts as cache instead of used
        rows: [
            ["Total", root.formatMemory(root.memoryInfo.MemTotal)],
            ["Used", root.formatMemory(root.memoryUsed)],
            ["Free", root.formatMemory(root.memoryInfo.MemFree)],
            ["Shared", root.formatMemory(root.memoryInfo.Shmem)],
            ["Cache", root.formatMemory(root.memoryInfo.Buffers + root.memoryInfo.Cached + root.memoryInfo.SReclaimable + root.arcSize)],
            ["ZFS cache", root.arcSize > 0 ? root.formatMemory(root.arcSize) : ""],
            ["Available", root.formatMemory(root.memoryAvailable)],
            ["Swap", root.memoryInfo.SwapTotal > 0 ? `${root.formatMemory(root.memoryInfo.SwapTotal - root.memoryInfo.SwapFree)} / ${root.formatMemory(root.memoryInfo.SwapTotal)}` : ""]
        ]
    }
    readonly property Stat vram: Stat {
        name: "VRAM"
        icon: ""
        text: root.formatMemory(root.vramUsed)
        available: root.vramTotal > 0
        high: root.vramUsed > 0.9 * root.vramTotal
        rows: [["Total", root.formatMemory(root.vramTotal)], ["Used", root.formatMemory(root.vramUsed)], ["Free", root.formatMemory(root.vramTotal - root.vramUsed)]]
    }
    readonly property Stat network: Stat {
        name: "Network"
        icon: "󰈀"
        text: root.formatRate(root.download + root.upload)
        available: Config.devices.networkInterfaces.length > 0
        rows: [["Download", root.formatRate(root.download)], ["Upload", root.formatRate(root.upload)], ["Link speed", root.formatLinkSpeed(root.linkSpeed)]]
    }

    property int cpuUsage
    // Usage of the busiest thread of each core
    property list<int> cores
    property int gpuUsage
    // In KiB, using the names from /proc/meminfo
    property var memoryInfo: ({ MemTotal: 0, MemFree: 0, MemAvailable: 0, Buffers: 0, Cached: 0, SReclaimable: 0, Shmem: 0, SwapTotal: 0, SwapFree: 0 })
    // In KiB, 0 without ZFS
    property real arcSize
    property real arcMinSize
    // ZFS frees its cache on demand down to the minimum size
    readonly property real memoryAvailable: memoryInfo.MemAvailable + Math.max(0, arcSize - arcMinSize)
    readonly property real memoryUsed: memoryInfo.MemTotal - memoryAvailable
    property real vramUsed
    property real vramTotal
    // In bytes per second
    property real download
    property real upload
    // In degrees, 0 if unknown
    property real cpuTemperature
    property real gpuTemperature
    // Of the wired interface in Mb/s, 0 if disconnected
    property int linkSpeed

    // Number of items showing details, some of which are only read when needed
    property int observers: 0
    onObserversChanged: {
        if (observers === 1)
            refreshDetails();
    }

    // Times of each line in /proc/stat
    property var previousCpu: ({})
    property var previousNet: null

    component Stat: QtObject {
        property string name
        property string icon
        property string text
        property bool available: true
        // Whether it's running out
        property bool high: false
        property list<int> cores
        // Labels and values to show on hover. Empty values are hidden.
        property var rows: []
    }

    function refresh(): void {
        stat.reload();
        meminfo.reload();
        if (arcstats.path)
            arcstats.reload();
        if (gpuBusy.path)
            gpuBusy.reload();
        if (vramUsage.path)
            vramUsage.reload();
        if (netDev.path)
            netDev.reload();
        if (observers > 0)
            refreshDetails();
    }

    function refreshDetails(): void {
        for (const file of [cpuSensor, gpuSensor, wiredSpeed]) {
            if (file.path)
                file.reload();
        }
    }

    // Percentage of the time since the last sample that wasn't spent idle
    function cpuBusy(name: string, times: list<real>): int {
        const total = times.reduce((a, b) => a + b, 0);
        const idle = times[3] + times[4];
        const previous = previousCpu[name];
        previousCpu[name] = { total, idle };
        return previous && total > previous.total ? Math.round(100 * (1 - (idle - previous.idle) / (total - previous.total))) : 0;
    }

    function formatMemory(kib: real): string {
        return `${(kib / 1048576).toFixed(1)}GiB`;
    }

    function formatTemperature(degrees: real): string {
        return degrees > 0 ? `${Math.round(degrees)}°C` : "";
    }

    function formatLinkSpeed(megabits: int): string {
        if (megabits <= 0)
            return "";
        return megabits >= 1000 ? `${megabits / 1000}Gb/s` : `${megabits}Mb/s`;
    }

    function formatRate(bytes: real): string {
        const units = ["B", "kB", "MB", "GB"];
        let unit = 0;
        while (bytes >= 1000 && unit < units.length - 1) {
            bytes /= 1000;
            unit++;
        }
        return `${bytes.toFixed(unit === 0 ? 0 : 1)}${units[unit]}/s`;
    }

    Timer {
        // Usage is the difference between two samples so get the second one quickly
        property int samples: 0

        interval: samples < 2 ? 500 : 2000
        running: Config.bar.systemStats ? BarState.anyVisible : Panels.controlOpen
        repeat: true
        triggeredOnStart: true
        onRunningChanged: {
            samples = 0;
            root.previousCpu = {};
            root.previousNet = null;
        }
        onTriggered: {
            samples++;
            root.refresh();
        }
    }

    FileView {
        id: stat

        path: "/proc/stat"
        onLoaded: {
            const first = !root.previousCpu.cpu;
            const cores = {};
            for (const line of text().split("\n")) {
                const [name, ...times] = line.trim().split(/\s+/);
                if (!name.startsWith("cpu"))
                    break;
                // user nice system idle iowait irq softirq steal
                const usage = root.cpuBusy(name, times.slice(0, 8).map(Number));
                if (first)
                    continue;
                if (name === "cpu") {
                    root.cpuUsage = usage;
                    continue;
                }
                const core = cpuinfo.cores[name.slice(3)] ?? name;
                cores[core] = Math.max(cores[core] ?? 0, usage);
            }
            if (!first)
                root.cores = Object.values(cores);
        }
    }

    // Which core each thread belongs to
    FileView {
        id: cpuinfo

        property var cores: ({})

        path: "/proc/cpuinfo"
        blockLoading: true
        onLoaded: {
            const cores = {};
            for (const cpu of text().trim().split("\n\n")) {
                const value = key => cpu.match(new RegExp(`^${key}\\s*: (.*)$`, "m"))?.[1];
                cores[value("processor")] = `core ${value("physical id")} ${value("core id")}`;
            }
            cpuinfo.cores = cores;
        }
    }

    FileView {
        id: meminfo

        path: "/proc/meminfo"
        onLoaded: {
            const info = {};
            for (const key in root.memoryInfo)
                info[key] = Number(text().match(new RegExp(`^${key}:\\s+(\\d+)`, "m"))[1]);
            root.memoryInfo = info;
        }
    }

    FileView {
        id: arcstats

        path: "/proc/spl/kstat/zfs/arcstats"
        printErrors: false
        onLoaded: {
            const value = key => Number(text().match(new RegExp(`^${key}\\s+\\d+\\s+(\\d+)`, "m"))?.[1] ?? 0) / 1024;
            root.arcSize = value("size");
            root.arcMinSize = value("c_min");
        }
        // Stop polling on hosts without ZFS
        onLoadFailed: path = ""
    }

    FileView {
        id: gpuBusy

        path: Config.devices.gpuBusyPath ?? ""
        onLoaded: root.gpuUsage = Number(text())
    }

    FileView {
        id: vramUsage

        path: Config.devices.gpuBusyPath?.replace("gpu_busy_percent", "mem_info_vram_used") ?? ""
        printErrors: false
        onLoaded: root.vramUsed = Number(text()) / 1024
    }

    FileView {
        id: vramSize

        path: Config.devices.gpuBusyPath?.replace("gpu_busy_percent", "mem_info_vram_total") ?? ""
        printErrors: false
        onLoaded: root.vramTotal = Number(text()) / 1024
    }

    // The numbers of sensors change between boots
    Process {
        running: true
        command: [Config.values.shell, "-c", 'for sensor in /sys/class/hwmon/*; do echo "$(<"$sensor/name") $sensor/temp1_input"; done']
        stdout: SplitParser {
            onRead: line => {
                const [name, path] = line.split(" ");
                if (name === "k10temp" || name === "coretemp")
                    cpuSensor.path = path;
                else if (name === "amdgpu")
                    gpuSensor.path = path;
            }
        }
    }

    FileView {
        id: cpuSensor

        printErrors: false
        onLoaded: root.cpuTemperature = Number(text()) / 1000
    }

    FileView {
        id: gpuSensor

        printErrors: false
        onLoaded: root.gpuTemperature = Number(text()) / 1000
    }

    FileView {
        id: wiredSpeed

        readonly property var wired: Config.devices.networkInterfaces.find(name => name !== Config.devices.wifi)

        path: wired ? `/sys/class/net/${wired}/speed` : ""
        printErrors: false
        onLoaded: root.linkSpeed = Number(text())
        // Can't be read whilst disconnected
        onLoadFailed: root.linkSpeed = 0
    }

    FileView {
        id: netDev

        path: Config.devices.networkInterfaces.length ? "/proc/net/dev" : ""
        onLoaded: {
            let rx = 0;
            let tx = 0;
            for (const line of text().split("\n")) {
                const [name, stats] = line.split(":");
                if (!stats || !Config.devices.networkInterfaces.includes(name.trim()))
                    continue;
                const fields = stats.trim().split(/\s+/).map(Number);
                rx += fields[0];
                tx += fields[8];
            }
            const time = Date.now();
            const previous = root.previousNet;
            if (previous && time > previous.time) {
                const seconds = (time - previous.time) / 1000;
                root.download = Math.max(0, (rx - previous.rx) / seconds);
                root.upload = Math.max(0, (tx - previous.tx) / seconds);
            }
            root.previousNet = { rx, tx, time };
        }
    }
}
