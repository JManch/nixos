import QtQuick
import QtQuick.Layouts
import qs.components
import qs.home
import qs.notifications
import qs.services

Item {
    id: root

    required property string monitor
    required property int maxHeight
    readonly property int padding: 16
    // Whether the Home Assistant page is shown instead
    property bool showHome: false

    // Close first so that we don't end up in screenshots or recordings
    function closeAndRun(action: var): void {
        Panels.closeControl();
        afterClose.action = action;
        afterClose.restart();
    }

    implicitHeight: showHome ? home.implicitHeight : layout.implicitHeight + 2 * padding + (history.count > 0 ? history.height + layout.spacing : 0)

    Loader {
        id: home

        width: parent.width
        active: root.showHome
        sourceComponent: HomePage {}

        Connections {
            target: home.item

            function onBack(): void {
                root.showHome = false;
            }
        }
    }

    ColumnLayout {
        id: layout

        visible: !root.showHome
        x: root.padding
        y: root.padding
        width: parent.width - 2 * root.padding
        spacing: 12

        MediaCard {
            Layout.fillWidth: true
        }

        // Otherwise they are in the bar
        Stats {
            Layout.fillWidth: true
            visible: !Config.bar.systemStats
            onClicked: root.closeAndRun(() => Config.run(Config.commands.systemMonitor))
        }

        PowerProfile {
            Layout.fillWidth: true
            visible: Config.devices.powerProfiles
        }

        // The panel grows away from the bar, so this keeps the button under the pointer
        Loader {
            Layout.fillWidth: true
            visible: active
            active: bluetoothButton.available && bluetoothButton.expanded && Config.bar.bottom
            sourceComponent: bluetoothDevices
        }

        RowLayout {
            Layout.fillWidth: true
            visible: bluetoothButton.available || homeButton.available
            spacing: 8

            BluetoothButton {
                id: bluetoothButton

                Layout.fillWidth: true
                Layout.preferredWidth: 1
            }

            Button {
                id: homeButton

                readonly property bool available: Config.homeAssistant !== null

                Layout.fillWidth: true
                Layout.preferredWidth: 1
                visible: available
                icon: "󰋜"
                label: "Home"
                onClicked: root.showHome = true
            }
        }

        Loader {
            Layout.fillWidth: true
            visible: active
            active: bluetoothButton.available && bluetoothButton.expanded && !Config.bar.bottom
            sourceComponent: bluetoothDevices
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            // Record the whole screen or a selection
            Button {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                visible: !Recorder.active
                icon: "󰑋"
                label: "Screen"
                onClicked: root.closeAndRun(() => Recorder.start(root.monitor))
            }

            Button {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                visible: !Recorder.active
                icon: "󰩬"
                label: "Region"
                onClicked: root.closeAndRun(() => Recorder.startRegion())
            }

            Button {
                Layout.fillWidth: true
                visible: Recorder.active
                active: true
                icon: "󰓛"
                label: "Stop recording"
                onClicked: Recorder.stop()
            }

            // Takes effect from the next recording
            Button {
                implicitWidth: 56
                active: Recorder.highQuality
                label: active ? "HQ" : "LQ"
                onClicked: Recorder.highQuality = !Recorder.highQuality
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Button {
                id: themeButton

                Layout.fillWidth: true
                Layout.preferredWidth: 1
                visible: Config.commands.toggleTheme !== null
                icon: Theme.dark ? "󰖔" : "󰖨"
                label: Theme.dark ? "Dark" : "Light"
                onClicked: Theme.toggle()
            }

            // Select another one for the rest of the day
            Button {
                id: wallpaperButton

                Layout.fillWidth: true
                Layout.preferredWidth: 1
                visible: Wallpaper.canRandomise
                icon: "󰸉"
                label: "Wallpaper"
                onClicked: Wallpaper.randomise()
            }

            // Back to the one that the other hosts have
            Button {
                implicitWidth: 40
                visible: Wallpaper.randomised
                icon: "󰦛"
                onClicked: Wallpaper.reset()
            }

            // Audio visualiser in the bar
            Button {
                Layout.fillWidth: !themeButton.visible && !wallpaperButton.visible
                implicitWidth: 40
                active: Visualiser.enabled
                icon: "󱑽"
                onClicked: Visualiser.toggle()
            }
        }

        PowerButtons {
            Layout.fillWidth: true
            onTriggered: command => root.closeAndRun(() => Config.run(command))
        }

        RowLayout {
            Layout.fillWidth: true

            StyledText {
                Layout.fillWidth: true
                color: Theme.muted
                font.pixelSize: 13
                text: Notifs.dnd ? "Do not disturb" : Notifs.history.length > 0 ? "Notifications" : "No notifications"
            }

            Button {
                implicitHeight: 28
                active: Notifs.dnd
                icon: active ? "󰂛" : "󰂚"
                onClicked: Notifs.dnd = !Notifs.dnd
            }

            Button {
                visible: Notifs.history.length > 0
                implicitHeight: 28
                label: "Clear"
                onClicked: Notifs.clearHistory()
            }
        }
    }

    ListView {
        id: history

        // Takes whatever space is left so that it never gets cut off
        readonly property real available: root.maxHeight - layout.implicitHeight - 2 * root.padding - layout.spacing

        anchors {
            top: layout.bottom
            topMargin: layout.spacing
        }
        x: root.padding
        width: layout.width
        height: Math.min(contentHeight, available)
        visible: count > 0 && !root.showHome
        clip: true
        spacing: 6
        boundsBehavior: Flickable.StopAtBounds
        model: Notifs.history

        delegate: NotificationCard {
            required property NotifEntry modelData

            width: history.width
            entry: modelData
            compact: true
            onDismissed: Notifs.forget(modelData)
        }
    }

    Component {
        id: bluetoothDevices

        BluetoothDevices {
            bluetooth: bluetoothButton
            onManage: root.closeAndRun(() => Config.run(Config.commands.bluetoothManager))
        }
    }

    Timer {
        id: afterClose

        property var action

        // Closing the drawer destroys us shortly after the animation so this has to
        // be shorter than the time the drawer lingers for
        interval: Theme.normal - 20
        onTriggered: action()
    }
}
