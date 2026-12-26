import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.components
import qs.services

// Notification popups in the top right corner. The window only exists when there
// is something to show.
Scope {
    id: root

    readonly property bool active: Notifs.popups.length > 0 && !Notifs.paused
    readonly property string monitor: Config.values.notificationMonitor ?? Panels.focusedScreen

    Linger {
        id: linger

        source: root.active
        interval: Theme.normal + 50
    }

    LazyLoader {
        active: linger.active

        PanelWindow {
            id: window

            readonly property int offset: Theme.gap * 2 + Theme.border

            screen: Quickshell.screens.find(s => s.name === root.monitor) ?? Quickshell.screens[0]
            color: "transparent"
            exclusiveZone: 0
            implicitWidth: 400 + offset
            // Fixed size with a click mask so the surface never has to resize
            implicitHeight: screen.height * 0.8

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "shell-notifications"

            anchors {
                top: true
                right: true
            }

            mask: Region {
                y: window.offset
                width: window.width
                height: list.contentHeight
            }

            ListView {
                id: list

                y: window.offset
                width: parent.width
                height: parent.height - y
                interactive: false
                spacing: Theme.gap

                model: ScriptModel {
                    // Most urgent first
                    values: root.active ? [...Notifs.popups].sort((a, b) => b.urgency - a.urgency) : []
                }

                delegate: Item {
                    id: row

                    required property NotifEntry modelData

                    width: list.width
                    height: card.implicitHeight
                    // Otherwise the border shows through whilst fading
                    layer.enabled: opacity < 1

                    NotificationCard {
                        id: card

                        width: parent.width - window.offset
                        height: parent.height
                        entry: row.modelData

                        // Not an add transition because those get cancelled part way through
                        // when more notifications arrive
                        ParallelAnimation {
                            running: true

                            NumberAnimation {
                                target: card
                                property: "x"
                                from: card.width / 2
                                to: 0
                                duration: Theme.normal
                                easing.type: Easing.OutCubic
                            }

                            NumberAnimation {
                                target: card
                                property: "opacity"
                                from: 0
                                to: 1
                                duration: Theme.normal
                            }
                        }
                    }

                    HoverHandler {
                        onHoveredChanged: {
                            if (row.modelData)
                                row.modelData.hovered = hovered;
                        }
                    }
                }

                remove: Transition {
                    NumberAnimation {
                        property: "opacity"
                        to: 0
                        duration: Theme.normal
                    }

                    NumberAnimation {
                        property: "x"
                        to: list.width
                        duration: Theme.normal
                        easing.type: Easing.InCubic
                    }
                }

                displaced: Transition {
                    NumberAnimation {
                        property: "y"
                        duration: Theme.normal
                        easing.type: Easing.OutCubic
                    }
                }

                move: displaced
            }
        }
    }
}
