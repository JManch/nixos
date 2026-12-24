pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Pomodoro timer. Sessions are tracked by when they end rather than by counting
// down, so we only have to wake up when the displayed time changes. That's every
// second whilst it's visible and otherwise once a minute.
Singleton {
    id: root

    // Durations in minutes and the number of focus sessions before a long break
    readonly property var defaults: ({ focus: 50, shortBreak: 10, longBreak: 20, sessions: 3 })
    readonly property var settings: Object.assign({}, defaults, state.overrides)
    readonly property bool active: state.phase !== ""
    readonly property bool running: state.running
    readonly property bool focusing: state.phase === "focus"
    readonly property int session: state.session

    readonly property string label: ({ focus: "Focus", shortBreak: "Break", longBreak: "Long break" })[state.phase] ?? "Pomodoro"
    readonly property string icon: focusing || !active ? "󱎫" : "󰅶"

    readonly property color color: !running ? Theme.muted : focusing ? Theme.accent : Theme.teal

    // Milliseconds until the end of the phase
    property real remaining: 0
    readonly property int seconds: Math.ceil(remaining / 1000)
    readonly property real progress: active && state.duration > 0 ? 1 - remaining / state.duration : 0

    // Number of items other than the bar that are showing the time
    property int observers: 0
    readonly property bool visible: observers > 0 || BarState.anyVisible

    function toggle(): void {
        if (!active)
            begin("focus", 1);
        else if (running)
            pause();
        else
            resume();
    }

    function pause(): void {
        update();
        state.remaining = remaining;
        state.running = false;
        save();
    }

    function resume(): void {
        state.endTime = Date.now() + state.remaining;
        state.running = true;
        save();
    }

    function stop(): void {
        state.phase = "";
        state.running = false;
        save();
    }

    // Move on to the next phase
    function skip(): void {
        if (!active)
            return;
        if (!focusing)
            begin("focus", state.phase === "longBreak" ? 1 : session + 1);
        else
            begin(session >= settings.sessions ? "longBreak" : "shortBreak", session);
    }

    function begin(phase: string, session: int): void {
        state.phase = phase;
        state.session = session;
        state.duration = settings[phase] * 60000;
        state.endTime = Date.now() + state.duration;
        state.running = true;
        save();
    }

    // Takes effect from the next phase
    function configure(name: string, value: int): void {
        const overrides = Object.assign({}, state.overrides, { [name]: value });
        if (value === defaults[name])
            delete overrides[name];
        state.overrides = overrides;
        stateFile.writeAdapter();
    }

    function save(): void {
        stateFile.writeAdapter();
        update();
    }

    function update(): void {
        remaining = !active ? 0 : running ? Math.max(0, state.endTime - Date.now()) : state.remaining;
        if (!running) {
            timer.stop();
            return;
        }
        if (remaining === 0) {
            finish();
            return;
        }
        // Wait until the next whole second or minute
        const step = visible || remaining <= 60000 ? 1000 : 60000;
        timer.interval = remaining % step || step;
        timer.restart();
    }

    function finish(): void {
        // The device was asleep or turned off so the session is no longer relevant
        if (Date.now() - state.endTime > 5 * 60000) {
            stop();
            return;
        }
        skip();
        Quickshell.execDetached([
            Config.commands.notifySend,
            "--app-name", "Pomodoro",
            // Do not disturb is likely to be on
            "--hint", "boolean:x-ignore-dnd:true",
            focusing ? "Time to focus" : "Time for a break",
            `${settings[state.phase]} minutes`,
        ]);
        Config.run(Config.commands.pomodoroSound);
    }

    onVisibleChanged: update()
    Component.onCompleted: update()

    Timer {
        id: timer

        onTriggered: root.update()
    }

    FileView {
        id: stateFile

        path: Quickshell.statePath("pomodoro.json")
        blockLoading: true
        printErrors: false
        // The timer has to be restored once the state is available
        onLoaded: root.update()

        JsonAdapter {
            id: state

            property string phase
            property int session: 1
            property bool running: false
            // Length of the current phase in milliseconds
            property real duration: 0
            // Unix timestamp, only relevant when running
            property real endTime: 0
            // Only relevant when paused
            property real remaining: 0
            // Settings that differ from the defaults
            property var overrides: ({})
        }
    }
}
