pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property string mode: "dark"
    readonly property bool dark: mode === "dark"
    readonly property var palette: Config.palettes[mode]
    // Whether we know which mode is active
    property bool ready: Config.commands.getTheme === null

    property color background: palette.base00
    property color surface: palette.base01
    property color surfaceHover: palette.base02
    property color muted: palette.base04
    property color text: palette.base07
    property color red: palette.base08
    property color yellow: palette.base0A
    property color green: palette.base0B
    property color teal: palette.base0C
    property color accent: palette.base0D
    property color purple: palette.base0E
    // Visible on top of windows with the same background, without looking like the active one
    readonly property color outline: Qt.tint(background, Qt.alpha(muted, 0.5))

    readonly property int radius: Config.style.cornerRadius
    readonly property int radiusSmall: radius / 2
    readonly property int border: Config.style.borderWidth

    // Quarter of a corner relative to its center, from the side to the top. Same curve as
    // Hyprland's `rounding_power`, where 2 is a circle.
    function corner(radius: real): list<point> {
        const steps = radius > 0 ? 32 : 0;
        return Array.from({ length: steps + 1 }, (_, i) => {
            const angle = i / Math.max(1, steps) * Math.PI / 2;
            const distance = value => radius * Math.pow(Math.max(0, value), 2 / Config.style.roundingPower);
            return Qt.point(distance(Math.cos(angle)), distance(Math.sin(angle)));
        });
    }

    readonly property int gap: Config.style.gapSize
    readonly property string font: Config.style.font

    readonly property int fast: 120
    readonly property int normal: 220

    function set(mode: string): void {
        if (Config.palettes[mode])
            root.mode = mode;
    }

    // Darkman switches all other applications as well and then calls us over IPC
    function toggle(): void {
        Config.run(Config.commands.toggleTheme);
    }

    component Fade: ColorAnimation {
        duration: root.normal
        easing.type: Easing.InOutQuad
    }

    Behavior on background { Fade {} }
    Behavior on surface { Fade {} }
    Behavior on surfaceHover { Fade {} }
    Behavior on muted { Fade {} }
    Behavior on text { Fade {} }
    Behavior on red { Fade {} }
    Behavior on yellow { Fade {} }
    Behavior on green { Fade {} }
    Behavior on teal { Fade {} }
    Behavior on accent { Fade {} }
    Behavior on purple { Fade {} }

    // Darkman pushes changes over IPC so we only have to query on startup
    Process {
        running: Config.commands.getTheme !== null
        command: [Config.values.shell, "-c", Config.commands.getTheme]
        stdout: StdioCollector {
            onStreamFinished: {
                root.set(text.trim());
                root.ready = true;
            }
        }
    }
}
