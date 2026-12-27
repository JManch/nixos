pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Selects a wallpaper each day. The date is the only input so that all hosts with the same
// wallpapers select the same one without having to communicate.
Singleton {
    id: root

    // Hour that the wallpaper changes at. Has to be the same on all hosts.
    readonly property int changeHour: 5
    readonly property var wallpapers: Config.values.wallpapers[Theme.mode]
    // Path or an empty string if there are no wallpapers
    readonly property string current: select(wallpapers, day, offset)

    // Number of days since the epoch in local time
    readonly property int day: dayOf(clock.date)
    // How many times we randomised today
    readonly property int offset: state.day === day ? state.offset : 0
    readonly property bool canRandomise: Object.values(Config.values.wallpapers).some(paths => paths.length > 1)
    readonly property bool randomised: offset > 0

    // Only affects this host and only until the next day
    function randomise(): void {
        setOffset(offset + 1);
    }

    function reset(): void {
        setOffset(0);
    }

    function setOffset(offset: int): void {
        state.offset = offset;
        state.day = day;
        stateFile.writeAdapter();
    }

    function dayOf(date: date): int {
        const day = Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()) / 86400000;
        return date.getHours() < changeHour ? day - 1 : day;
    }

    // Goes through all other wallpapers in a random order before repeating
    function select(paths: var, day: int, offset: int): string {
        if (paths.length === 0)
            return "";
        const daily = dailyPick(paths, day);
        const others = shuffle(paths.filter(path => path !== daily), day);
        return [daily, ...others][offset % paths.length];
    }

    // Everything gets shown once before the order is shuffled again
    function dailyPick(paths: var, day: int): string {
        const count = paths.length;
        const cycle = Math.floor(day / count);
        const order = shuffle(paths, cycle);
        // Don't show the same one twice in a row. This never changes the last one, which
        // is why the previous order can be used as is.
        if (count > 2 && order[0] === shuffle(paths, cycle - 1)[count - 1])
            [order[0], order[1]] = [order[1], order[0]];
        return order[day % count];
    }

    // Math.random can't be seeded so this uses mulberry32
    function shuffle(items: var, seed: int): var {
        const random = () => {
            seed = (seed + 0x6D2B79F5) | 0;
            let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
            t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
            return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
        };
        const result = [...items];
        for (let i = result.length - 1; i > 0; i--) {
            const j = Math.floor(random() * (i + 1));
            [result[i], result[j]] = [result[j], result[i]];
        }
        return result;
    }

    SystemClock {
        id: clock

        // Timers don't advance during suspend so this limits how late we notice a new day
        precision: SystemClock.Minutes
    }

    FileView {
        id: stateFile

        path: Quickshell.statePath("wallpaper.json")
        blockLoading: true
        printErrors: false

        JsonAdapter {
            id: state

            property int day: 0
            property int offset: 0
        }
    }
}
