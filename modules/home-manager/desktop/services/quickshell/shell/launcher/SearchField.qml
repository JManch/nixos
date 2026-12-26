import QtQuick
import qs.components
import qs.services

// Search input along with the state of the results
Item {
    id: root

    required property bool open
    property int index: 0
    property var results: []
    // Whether we have received keyboard focus since opening
    property bool focused: false
    readonly property bool windowActive: Window.active

    readonly property int rowHeight: 40
    readonly property int padding: 8
    readonly property bool windows: Panels.launcherMode === "windows"
    readonly property int listHeight: heightOf(windows ? 12 : 5)

    function heightOf(rows: int): int {
        return rows * rowHeight + 2 * padding;
    }

    function move(step: int): void {
        if (results.length)
            index = (index + step + results.length) % results.length;
    }

    function accept(row: int): void {
        const result = results[row];
        if (!result)
            return;
        Panels.closeLauncher();
        Apps.activate(Panels.launcherMode, result.id);
    }

    function reset(): void {
        input.clear();
        index = 0;
        input.forceActiveFocus();
    }

    onOpenChanged: {
        focused = false;
        if (open)
            reset();
    }

    Component.onCompleted: reset()

    onWindowActiveChanged: {
        if (windowActive)
            focused = true;
    }

    // Keep the last results whilst the closing animation runs
    Binding {
        root.results: Apps.results(Panels.launcherMode, input.text)
        when: root.open
        restoreMode: Binding.RestoreNone
    }

    Connections {
        target: Panels
        enabled: root.open

        function onLauncherModeChanged(): void {
            root.reset();
        }
    }

    Item {
        anchors.fill: parent

        StyledText {
            id: prompt

            x: 16
            height: parent.height
            color: Theme.muted
            font.pixelSize: 17
            text: root.windows ? "󰖲" : "󰍉"
        }

        TextInput {
            id: input

            anchors {
                left: prompt.right
                right: parent.right
                leftMargin: 12
                rightMargin: 16
            }
            height: parent.height
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            color: Theme.text
            selectionColor: Theme.accent
            selectedTextColor: Theme.background
            font.family: Theme.font
            font.pixelSize: 15
            font.weight: Font.DemiBold

            onTextChanged: root.index = 0

            Keys.onPressed: event => {
                const ctrl = event.modifiers & Qt.ControlModifier;
                event.accepted = true;
                if (event.key === Qt.Key_Escape)
                    Panels.closeLauncher();
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                    root.accept(root.index);
                else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab || (ctrl && (event.key === Qt.Key_N || event.key === Qt.Key_J)))
                    root.move(1);
                else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab || (ctrl && (event.key === Qt.Key_P || event.key === Qt.Key_K)))
                    root.move(-1);
                else
                    event.accepted = false;
            }

            StyledText {
                visible: input.text === ""
                height: parent.height
                color: Theme.muted
                text: root.windows ? "Switch window" : "Search"
            }
        }
    }
}
