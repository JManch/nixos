import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.components
import qs.services

// Displays the current state of Osd
Scope {
    id: root

    Linger {
        id: linger

        source: Osd.visible
    }

    LazyLoader {
        active: linger.active

        PanelWindow {
            // Closer to the edge of the screen without the bar, unless an activity is there
            readonly property int distance: BarState.covered && !(Activities.current?.overlay ?? false) ? Theme.gap : 80

            screen: Quickshell.screens.find(s => s.name === Panels.focusedScreen) ?? null
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            // Fixed size so that the surface doesn't have to resize for long names
            implicitWidth: 600
            implicitHeight: 64

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "shell-osd"

            anchors {
                top: !Config.bar.bottom
                bottom: Config.bar.bottom
            }

            margins {
                top: distance
                bottom: distance
            }

            // Click through
            mask: Region {}

            Rectangle {
                id: panel

                readonly property bool hasLevel: Osd.level >= 0
                readonly property bool off: Osd.tone === "off"
                // Everything apart from the text
                readonly property int spacing: 72

                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.max(320, Math.min(parent.width, spacing + Math.ceil(Math.max(label.implicitWidth + (hasLevel ? value.implicitWidth + 24 : 0), hasLevel ? 0 : status.implicitWidth))))
                height: parent.height
                radius: Theme.radius
                color: Theme.background
                border.width: Theme.border
                border.color: off ? Theme.muted : Osd.tone === "alert" ? Theme.red : Theme.accent
                opacity: 0

                Component.onCompleted: opacity = Qt.binding(() => Osd.visible ? 1 : 0)

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.fast
                    }
                }

                StyledText {
                    id: icon

                    x: 16
                    // Fixed because the width of the icons varies, which would move the text
                    width: 26
                    height: parent.height
                    horizontalAlignment: Text.AlignHCenter
                    font.pixelSize: 22
                    color: panel.off ? Theme.muted : Theme.text
                    text: Osd.icon
                }

                StyledText {
                    id: label

                    anchors {
                        left: icon.right
                        right: value.left
                        leftMargin: 14
                        rightMargin: 8
                    }
                    y: 12
                    elide: Text.ElideRight
                    font.pixelSize: 13
                    text: Osd.label
                }

                StyledText {
                    id: value

                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    y: 12
                    color: Theme.muted
                    font.pixelSize: 13
                    text: panel.hasLevel ? Osd.status : ""
                }

                // Takes the place of the level
                StyledText {
                    id: status

                    anchors {
                        left: label.left
                        right: value.right
                    }
                    y: 34
                    visible: !panel.hasLevel
                    elide: Text.ElideRight
                    color: Theme.muted
                    font.pixelSize: 13
                    text: Osd.status
                }

                Rectangle {
                    anchors {
                        left: label.left
                        right: value.right
                    }
                    y: 40
                    visible: panel.hasLevel
                    height: 6
                    radius: 3
                    color: Theme.surfaceHover

                    Rectangle {
                        width: parent.width * Math.max(0, Osd.level)
                        height: parent.height
                        radius: 3
                        color: panel.off ? Theme.muted : Theme.accent

                        Behavior on width {
                            NumberAnimation {
                                duration: Theme.fast
                            }
                        }
                    }
                }
            }
        }
    }
}
