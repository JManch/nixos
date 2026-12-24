pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property string mode: "dark"
    readonly property bool dark: mode === "dark"
    readonly property var palette: Config.palettes[mode]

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

    readonly property int radius: Config.style.cornerRadius
    readonly property int radiusSmall: radius / 2
    readonly property int border: Config.style.borderWidth
    readonly property int gap: Config.style.gapSize
    readonly property string font: Config.style.font

    readonly property int fast: 120
    readonly property int normal: 220

    function set(mode: string): void {
        if (Config.palettes[mode])
            root.mode = mode;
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
            onStreamFinished: root.set(text.trim())
        }
    }
}
