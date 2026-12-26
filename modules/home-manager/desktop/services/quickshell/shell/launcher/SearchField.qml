import QtQuick
import qs.components
import qs.services

// Search input along with the state of the results
Item {
    id: root

    required property bool open
    property int index: 0
    readonly property var selected: results[index] ?? null
    readonly property bool searching: input.text !== ""
    property var results: []
    // Whether we have received keyboard focus since opening
    property bool focused: false
    readonly property bool windowActive: Window.active
    property var pending: null

    readonly property int rowHeight: 40
    readonly property int padding: 8
    readonly property bool overview: Panels.launcherMode === "overview"
    readonly property int listHeight: heightOf(5)

    function heightOf(rows: int): int {
        return rows * rowHeight + 2 * padding;
    }

    function move(step: int): void {
        if (results.length)
            index = (index + step + results.length) % results.length;
    }

    // Only the overview isn't sorted by relevance
    function selectFirst(): void {
        const ages = overview ? Apps.results("overview", input.text).map(r => r.age) : [];
        index = Math.max(0, ages.indexOf(Math.min(...ages)));
    }

    function accept(row: int): void {
        const result = results[row];
        if (!result)
            return;
        const mode = Panels.launcherMode;
        closeThen(() => Apps.activate(mode, result.id));
    }

    // Hyprland restores the previous focus once we release the keyboard, so anything that
    // changes it has to wait until then
    function closeThen(action: var): void {
        pending = windowActive ? action : null;
        Panels.closeLauncher();
        if (!pending)
            action();
    }

    function reset(): void {
        input.clear();
        selectFirst();
        input.forceActiveFocus();
    }

    onOpenChanged: {
        focused = false;
        if (open)
            reset();
    }

    Component.onCompleted: reset()

    onWindowActiveChanged: {
        if (windowActive) {
            focused = true;
        } else if (pending) {
            pending();
            pending = null;
        }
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
            text: root.overview ? "󰖲" : "󰍉"
        }

        // There isn't enough space for them in the previews
        StyledText {
            id: title

            anchors {
                right: parent.right
                rightMargin: 16
            }
            width: Math.min(implicitWidth, parent.width * 0.6)
            height: parent.height
            elide: Text.ElideRight
            color: Theme.muted
            font.pixelSize: 13
            text: root.overview ? root.selected?.title ?? "No matches" : ""
        }

        TextInput {
            id: input

            anchors {
                left: prompt.right
                right: title.left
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

            onTextChanged: root.selectFirst()

            Keys.onPressed: event => {
                const ctrl = event.modifiers & Qt.ControlModifier;
                event.accepted = true;
                if (event.key === Qt.Key_Escape)
                    Panels.closeLauncher();
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                    root.accept(root.index);
                else if (root.overview && !root.searching && (event.key === Qt.Key_Left || event.key === Qt.Key_Right))
                    root.move(event.key === Qt.Key_Right ? 1 : -1);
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
                text: root.overview ? "Switch window" : "Search"
            }
        }
    }
}
