import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// Wallpaper of a monitor. Fades between wallpapers when it changes.
PanelWindow {
    id: root

    required property ShellScreen modelData
    // Empty until we know which theme is active
    readonly property string target: Theme.ready ? Wallpaper.current : ""

    property Layer shown: null
    readonly property Layer hidden: shown === first ? second : first

    function update(): void {
        // Called again once it finishes
        if (target === "" || fade.running)
            return;
        // Cancels loading if we are changing back
        hidden.path = target === shown?.path ? "" : target;
    }

    function show(layer: Layer): void {
        layer.opacity = 0;
        shown = layer;
        fade.start();
    }

    screen: modelData
    color: Theme.background
    exclusionMode: ExclusionMode.Ignore

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "shell-wallpaper"

    // Click through
    mask: Region {}

    onTargetChanged: update()
    Component.onCompleted: update()

    component Layer: Image {
        id: layer

        property string path

        anchors.fill: parent
        z: root.shown === layer ? 1 : 0
        source: path ? `file://${path}` : ""
        // Decode at the size of the monitor in physical pixels because the originals can be huge
        sourceSize: Qt.size(Math.ceil(root.screen.width * root.devicePixelRatio), Math.ceil(root.screen.height * root.devicePixelRatio))
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        // Changing the resolution or scale loads it again
        retainWhileLoading: true
        onStatusChanged: {
            if (status === Image.Error) {
                console.warn(`Failed to load wallpaper ${path}`);
                path = "";
            } else if (status === Image.Ready && root.shown !== layer) {
                root.show(layer);
            }
        }
    }

    Layer {
        id: first
    }

    Layer {
        id: second
    }

    NumberAnimation {
        id: fade

        target: root.shown
        property: "opacity"
        to: 1
        duration: 800
        easing.type: Easing.InOutQuad
        onFinished: {
            // Frees the previous one
            root.hidden.path = "";
            root.update();
        }
    }
}
