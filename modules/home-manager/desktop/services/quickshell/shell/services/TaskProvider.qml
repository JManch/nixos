import Quickshell
import Quickshell.Services.SystemTray

// Interface for anything that runs agents or long commands. Has to be added to the
// providers in Tasks.
Scope {
    // Number of tasks with each status. Always has to be up to date.
    property int working: 0
    property int needsYou: 0
    property int failed: 0
    property int done: 0

    // Details of the tasks as of the last refresh. Each one has a:
    // - status: name of one of the properties above
    // - name: what to call it
    // - description: optional, what it's working on
    // - time: when it got the status, as a unix timestamp in milliseconds
    // - seen: whether it's been looked at since then
    // Anything else in there is only for the provider.
    property list<var> tasks: []

    // Tray icon of the provider, which gets hidden
    property SystemTrayItem trayItem: null

    // Update the details. Called whenever the numbers change.
    function refresh(): void {
    }

    // Show a task to the user
    function open(task: var): void {
    }
}
