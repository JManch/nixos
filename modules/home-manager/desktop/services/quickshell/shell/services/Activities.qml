pragma Singleton

import QtQuick
import Quickshell
import qs.components

// Ongoing things that take the place of the clock. If there are multiple then only the
// first gets shown in full and the others as badges.
Singleton {
    id: root

    readonly property list<var> active: all.filter(a => a.active)
    readonly property var current: active[0] ?? null
    readonly property list<Activity> all: [
        Activity {
            active: Dictation.active
            icon: Dictation.recording ? "󰍬" : "󰦨"
            text: !Dictation.recording ? "Transcribing" : Dictation.ending ? `Stopping in ${Dictation.remaining}s` : `Recording ${Format.timer(Dictation.elapsed)}`
            color: Dictation.recording ? Theme.red : Theme.accent
            levels: Dictation.recording && Audio.source ? Dictation.levels : []
            overlay: true
            peekable: false
            onRightClicked: Config.run(Config.values.dictationCancelCommand)
        },
        Activity {
            active: Recorder.active
            icon: "󰑊"
            text: `Screen ${Format.timer(Recorder.elapsed)}`
            color: Theme.red
            onClicked: Recorder.stop()
        },
        Activity {
            readonly property var task: Tasks.announcement
            readonly property var style: ({
                    failed: { icon: "󰀦", verb: "failed", color: Theme.red },
                    needsYou: { icon: "󰆍", verb: "needs you", color: Theme.accent }
                })[task?.status] ?? { icon: "󰄬", verb: "finished", color: Theme.green }
            readonly property string name: (task?.name ?? "").replace(/\s+/g, " ")

            active: Tasks.announcing
            // The others are already displayed next to the center
            badge: task?.status === "needsYou"
            peekable: false
            icon: style.icon
            text: `${name.length > 26 ? `${name.slice(0, 25)}…` : name} ${style.verb}`
            color: style.color
            overlay: true
            popup: Component {
                TaskList {
                    status: Tasks.announcement.status
                }
            }
            onClicked: {
                Tasks.open(task);
                Tasks.announceNext();
            }
            onRightClicked: Tasks.announceNext()
        },
        Activity {
            // Not at the same time as the announcement
            active: Tasks.needsYou > 0 && !(Tasks.announcing && Tasks.announcement.status === "needsYou")
            icon: "󰆍"
            text: Tasks.needsYou === 1 ? "1 needs you" : `${Tasks.needsYou} need you`
            color: Theme.accent
            popup: Component {
                TaskList {
                    status: "needsYou"
                }
            }
            onClicked: Tasks.open(Tasks.list("needsYou")[0])
        },
        Activity {
            active: ScreenShare.active
            icon: "󱒃"
            color: Theme.red
            keepClock: true
        },
        Activity {
            active: Pomodoro.active
            icon: Pomodoro.running ? Pomodoro.icon : "󰏤"
            text: Format.timer(Pomodoro.seconds)
            color: Pomodoro.color
            quiet: true
            menu: Component {
                PomodoroMenu {}
            }
            onMiddleClicked: Pomodoro.toggle()
        }
    ]

    component Activity: QtObject {
        property bool active
        property string icon
        property string text
        property color color
        // Bars from 0 to 1 displayed before the text
        property list<real> levels
        // Whether to stay visible when the bar is hidden or covered
        property bool overlay: false
        // Bubble around the clock, or a quiet activity, instead of replacing it. The text
        // isn't shown.
        property bool keepClock: false
        // Blend in with the bar. For things that are active for a long time.
        property bool quiet: false
        // Whether to still show the icon when something more important has the center
        property bool badge: true
        // Whether right clicking temporarily brings back the clock
        property bool peekable: true
        // Opens on click
        property Component menu: null
        // Opens on hover
        property Component popup: null

        signal clicked
        signal rightClicked
        signal middleClicked
    }
}
