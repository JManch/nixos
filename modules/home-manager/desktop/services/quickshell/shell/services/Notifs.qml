pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Notifications

Singleton {
    id: root

    readonly property int historyLimit: 50
    // Most held back notifications to show individually after unlocking
    readonly property int backlogLimit: 3

    // Set by the locker. Notifications are held back until resumed.
    property bool paused: false
    property bool dnd: false

    property list<NotifEntry> popups
    property list<NotifEntry> history

    function dismiss(entry: NotifEntry): void {
        entry.notification?.dismiss();
        remove(entry);
    }

    // Dismiss the popup that updates to the same value replace each other in
    function dismissKey(syncKey: string): void {
        const entry = popups.find(e => e.syncKey === syncKey);
        if (entry)
            dismiss(entry);
    }

    function dismissAll(): void {
        for (const entry of [...popups])
            dismiss(entry);
    }

    function invoke(entry: NotifEntry, action: var): void {
        action?.invoke();
        dismiss(entry);
    }

    function invokeDefault(entry: NotifEntry): void {
        invoke(entry, entry.defaultAction ?? entry.actions[0]);
    }

    function clearHistory(): void {
        const old = history;
        history = [];
        for (const entry of old)
            drop(entry);
    }

    function drop(entry: NotifEntry): void {
        entry.notification?.expire();
        entry.destroy();
    }

    function forget(entry: NotifEntry): void {
        history = history.filter(e => e !== entry);
        drop(entry);
    }

    function show(entry: NotifEntry): void {
        popups = [...popups, entry];
        entry.shown = true;
        // Send straight to the history
        if (dnd && !entry.ignoresDnd)
            entry.expired();
    }

    function resume(): void {
        if (!paused)
            return;
        // Has to happen first so that the backlog never gets on the screen
        collapseBacklog();
        paused = false;
    }

    // Move a large backlog to the history and show a summary in its place
    function collapseBacklog(): void {
        // Could be left over if the screen was locked again straight away
        dismissKey("backlog");
        const backlog = popups.filter(e => !e.ignoresDnd);
        if (backlog.length <= backlogLimit)
            return;

        const total = backlog.reduce((sum, e) => sum + e.count, 0);
        for (const entry of backlog)
            entry.expired();

        show(entryComponent.createObject(root, {
            syncKey: "backlog",
            summary: `${total} notifications while locked`,
            isTransient: true,
            time: new Date(),
            timeout: 10000
        }));
    }

    // Take an entry off the screen and move it to the history
    function remove(entry: NotifEntry): void {
        if (!popups.includes(entry))
            return;
        popups = popups.filter(e => e !== entry);
        entry.shown = false;
        if (entry.isTransient) {
            // Give the exit animation time to finish
            entry.destroy(1000);
            return;
        }
        for (const old of history.slice(historyLimit - 1))
            drop(old);
        history = [entry, ...history.slice(0, historyLimit - 1)];
    }

    // Find an existing popup that the notification should replace, either because
    // it's an update to the same value (e.g. volume) or it's a duplicate
    function findExisting(n: Notification, syncKey: string): NotifEntry {
        return popups.find(e => syncKey ? e.syncKey === syncKey
            : e.summary === n.summary && e.body === n.body && e.appName === n.appName && e.urgency === n.urgency) ?? null;
    }

    Component {
        id: entryComponent

        NotifEntry {
            id: entry

            onExpired: {
                // It has to stay open to be able to click it in the history
                if (!defaultAction || isTransient)
                    notification?.expire();
                root.remove(entry);
            }

            onClosed: root.remove(entry)

            // Has to be noticed if it's already in the history
            onUpdated: {
                if (shown)
                    return;
                root.history = root.history.filter(e => e !== entry);
                root.show(entry);
            }
        }
    }

    NotificationServer {
        actionsSupported: true
        bodyMarkupSupported: true
        imageSupported: true
        persistenceSupported: true

        onNotification: n => {
            const syncKey = n.hints["x-canonical-private-synchronous"] ?? "";
            n.tracked = true;

            const existing = root.findExisting(n, syncKey);
            if (existing) {
                if (!syncKey)
                    existing.count++;
                existing.assign(n);
                return;
            }

            const entry = entryComponent.createObject(root, { syncKey });
            entry.assign(n);
            root.show(entry);
        }
    }
}
