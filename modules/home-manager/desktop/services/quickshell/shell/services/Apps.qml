pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Search and activation for the launcher and window switcher. Results share a
// common shape so that the launcher doesn't care which it is displaying.
Singleton {
    id: root

    function results(mode: string, query: string): list<var> {
        const needle = query.trim().toLowerCase();
        return mode === "windows" ? windows(needle) : apps(needle);
    }

    // 0 for no match, otherwise higher is better
    function score(text: string, needle: string): int {
        text = text.toLowerCase();
        const index = text.indexOf(needle);
        if (index === 0)
            return 4;
        if (index > 0)
            return /[\s\-_./]/.test(text[index - 1]) ? 3 : 2;
        // Fuzzy match, all characters must appear in order
        let position = -1;
        for (const character of needle) {
            position = text.indexOf(character, position + 1);
            if (position === -1)
                return 0;
        }
        return 1;
    }

    function apps(needle: string): list<var> {
        const scored = [];
        for (const app of DesktopEntries.applications.values) {
            // Prefer matches on the name. Fuzzy matches on anything else are noise.
            const secondary = Math.max(0, ...[app.genericName, ...app.keywords].map(t => score(t, needle)));
            const value = needle ? Math.max(score(app.name, needle) * 2, secondary > 1 ? secondary : 0) : 1;
            if (value > 0)
                scored.push({ app, value, count: history.counts[app.id] ?? 0 });
        }
        return scored.sort((a, b) => b.value - a.value || b.count - a.count || a.app.name.localeCompare(b.app.name)).map(({ app }) => ({
            id: app.id,
            icon: app.icon,
            title: app.name,
            detail: app.genericName,
        }));
    }

    // In the order that they are displayed. The most recent one that isn't already focused
    // has the lowest age.
    function windows(needle: string): list<var> {
        return workspaces().reduce((all, workspace) => [...all, ...windowsOf(workspace)], [])
            .filter(t => score(t.title, needle) || score(t.lastIpcObject.class ?? "", needle))
            .map(t => ({
                id: t.address,
                title: t.title,
                age: t.lastIpcObject.focusHistoryID || 999,
            }));
    }

    // Special ones are last
    function workspaces(): list<var> {
        const special = w => w.name.startsWith("special:");
        return [...Hyprland.workspaces.values].sort((a, b) => special(a) - special(b) || (special(a) ? a.name.localeCompare(b.name) : a.id - b.id));
    }

    // From left to right with floating windows on top
    function windowsOf(workspace: HyprlandWorkspace): list<var> {
        const key = t => [t.lastIpcObject.floating ? 1 : 0, ...(t.lastIpcObject.at ?? [0, 0])];
        return [...workspace.toplevels.values].sort((a, b) => {
            const [x, y] = [key(a), key(b)];
            return x[0] - y[0] || x[1] - y[1] || x[2] - y[2];
        });
    }

    function moveWindow(address: string, workspace: string): void {
        Hyprland.dispatch(`hl.dsp.window.move({ window = "address:0x${address}", workspace = "${workspace}", follow = false })`);
    }

    function closeWindow(address: string): void {
        Hyprland.dispatch(`hl.dsp.window.close({ window = "address:0x${address}" })`);
    }

    // Starts with the most recently focused
    function recentWindows(): list<var> {
        return [...Hyprland.toplevels.values].sort((a, b) => (a.lastIpcObject.focusHistoryID ?? 999) - (b.lastIpcObject.focusHistoryID ?? 999));
    }

    function focusWindow(address: string): void {
        Hyprland.dispatch(`hl.dsp.focus({ window = "address:0x${address}" })`);
    }

    function windowIcon(toplevel: HyprlandToplevel): string {
        const appId = toplevel?.lastIpcObject.class ?? "";
        return DesktopEntries.heuristicLookup(appId)?.icon ?? appId;
    }

    function activate(mode: string, id: string): void {
        if (mode === "windows") {
            focusWindow(id);
            return;
        }
        history.counts = Object.assign({}, history.counts, { [id]: (history.counts[id] ?? 0) + 1 });
        historyFile.writeAdapter();
        Quickshell.execDetached([...Config.commands.launch, `${id}.desktop`]);
    }

    FileView {
        id: historyFile

        path: Quickshell.statePath("launcher.json")
        printErrors: false

        JsonAdapter {
            id: history

            property var counts: ({})
        }
    }
}
