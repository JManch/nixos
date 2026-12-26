pragma Singleton

import QtQuick
import Quickshell

// Status of agents and long commands from all providers
Singleton {
    id: root

    readonly property list<TaskProvider> providers: Config.values.zellij ? [zellij.createObject(root)] : []

    Component {
        id: zellij

        Zellij {}
    }

    readonly property int working: count("working")
    readonly property int needsYou: count("needsYou")
    readonly property int failed: count("failed")
    readonly property int done: count("done")
    readonly property list<var> tasks: providers.reduce((all, provider) => [...all, ...provider.tasks.map(task => Object.assign({ provider }, task))], []).sort((a, b) => a.time - b.time)

    // Tray icons that aren't useful because we already display what they do
    readonly property list<var> trayItems: providers.map(provider => provider.trayItem).filter(item => item !== null)

    // The last task that finished, failed or needs attention. Announced for a moment, or
    // until it's dismissed if the bar isn't always there to show it afterwards.
    property var announcement: null
    property bool announcing: false
    property list<var> queue: []
    // Time of the last change that we know about
    property real lastChange: Date.now()

    onWorkingChanged: Qt.callLater(refresh)
    onNeedsYouChanged: {
        if (needsYou === 0 && announcing && announcement.status === "needsYou")
            announceNext();
        Qt.callLater(refresh);
    }
    onFailedChanged: Qt.callLater(refresh)
    onDoneChanged: Qt.callLater(refresh)

    onTasksChanged: {
        // Already dealt with
        queue = queue.filter(isCurrent);
        if (announcing && !isCurrent(announcement))
            announceNext();
        const changed = tasks.filter(t => t.status !== "working" && !t.seen && t.time > lastChange);
        if (changed.length === 0)
            return;
        lastChange = changed[changed.length - 1].time;
        if (Notifs.dnd || Notifs.paused)
            return;
        enqueue(changed);
        if (!announcing) {
            announceNext();
        } else if (BarState.unpinned && importance(queue[0]) > importance(announcement)) {
            // It could take a long time until the current one gets dismissed
            enqueue([announcement]);
            announceNext();
        }
    }

    function count(status: string): int {
        return providers.reduce((total, provider) => total + provider[status], 0);
    }

    function list(status: string): list<var> {
        return tasks.filter(t => t.status === status);
    }

    function refresh(): void {
        for (const provider of providers)
            provider.refresh();
    }

    function open(task: var): void {
        task?.provider.open(task);
    }

    function importance(task: var): int {
        return ["done", "failed", "needsYou"].indexOf(task.status);
    }

    // Most important first
    function enqueue(tasks: list<var>): void {
        queue = [...queue, ...tasks].sort((a, b) => importance(b) - importance(a) || a.time - b.time);
    }

    function isCurrent(task: var): bool {
        return tasks.some(t => t.time === task.time && t.status === task.status);
    }

    function openAnnouncement(): void {
        open(announcement);
        announceNext();
    }

    // Also dismisses the current one
    function announceNext(): void {
        if (queue.length === 0) {
            announcing = false;
            return;
        }
        announcement = queue[0];
        queue = queue.slice(1);
        announcing = true;
        if (announceTimer.running)
            announceTimer.restart();
    }

    Timer {
        id: announceTimer

        interval: ({ failed: 8000, needsYou: 12000 })[root.announcement?.status] ?? 5000
        running: root.announcing && !BarState.unpinned
        repeat: true
        onTriggered: root.announceNext()
    }
}
