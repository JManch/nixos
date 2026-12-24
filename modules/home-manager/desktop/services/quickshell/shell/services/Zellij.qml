import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray

// Panes in all zellij sessions. Zellij doesn't have an interface for getting notified
// about changes but its desktop app pushes a summary to its tray icon, such as
// "Zellij · 1 needs you · 2 failed · 3 working".
TaskProvider {
    id: root

    readonly property string summary: trayItem?.tooltipDescription ?? ""

    trayItem: SystemTray.items.values.find(i => i.title === "Zellij") ?? null
    working: count(/(\d+) working/)
    needsYou: count(/(\d+) needs? you/)
    failed: count(/(\d+) failed/)
    done: count(/(\d+) done/)

    function count(pattern: var): int {
        return Number(summary.match(pattern)?.[1] ?? 0);
    }

    function refresh(): void {
        panes.outdated = panes.running;
        panes.running = true;
    }

    // Go to the window of the session and the tab of the pane. The desktop app can list
    // everything if there's no window.
    function open(task: var): void {
        const window = Apps.recentWindows().find(t => t.title === task.session || t.title.startsWith(`${task.session} | `));
        if (!window) {
            trayItem?.activate();
            return;
        }
        Apps.focusWindow(window.address);
        Quickshell.execDetached([Config.commands.zellijGoToTab, task.session, String(task.tab)]);
    }

    Process {
        id: panes

        // Whether something changed since it started
        property bool outdated: false

        command: [Config.commands.zellijPanes]
        stdout: StdioCollector {
            onStreamFinished: root.tasks = text.trim().split("\n").filter(l => l).map(l => JSON.parse(l))
        }
        onExited: {
            if (outdated)
                root.refresh();
        }
    }
}
