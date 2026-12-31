import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Notifications
import Quickshell.Widgets
import qs.components
import qs.services

// Used for both popups and the control center history, where it's compact
WindowShape {
    id: root

    required property NotifEntry entry
    // Shorter, with the time and without buttons
    property bool compact: false

    readonly property int padding: 10
    readonly property int spacing: 8
    readonly property int iconSize: 48
    readonly property int pictureSize: compact ? 64 : 128
    readonly property int titleSize: 16
    readonly property int bodySize: 14
    readonly property int detailSize: 12

    readonly property bool critical: entry?.urgency === NotificationUrgency.Critical
    readonly property color accent: critical ? Theme.red : entry?.urgency === NotificationUrgency.Low ? Theme.muted : Theme.accent
    // Actions other than the default, which is triggered by clicking the card
    readonly property var buttons: compact ? [] : (entry?.actions ?? []).filter(a => a.identifier !== "default" && a.text)

    // The image can be a named icon, a file path, or data sent over D-Bus. The data is
    // gone once the notification is closed.
    readonly property string image: entry?.image ?? ""
    readonly property bool imageIsFile: image.startsWith("image://icon//")
    readonly property bool imageIsIcon: !imageIsFile && image.startsWith("image://icon/")
    // Applications can reuse the same path for different pictures, which would only be loaded
    // once if the URL stayed the same. The query is ignored when opening the file.
    readonly property string fileVersion: `?${entry?.time.getTime() ?? 0}`
    readonly property string picture: {
        if (imageIsFile)
            return image.replace("image://icon/", "file://") + fileVersion;
        if (image.startsWith("file:"))
            return image + fileVersion;
        return !imageIsIcon && entry?.notification ? image : "";
    }
    readonly property string iconName: (imageIsIcon ? image : "") || (entry?.appIcon ?? "")

    signal dismissed

    // Only for the history. There may not be anything to open anymore.
    function open(): void {
        if (entry.defaultAction) {
            entry.defaultAction.invoke();
            Panels.closeControl();
        }
        dismissed();
    }

    function dismiss(): void {
        if (compact)
            dismissed();
        else
            Notifs.dismiss(entry);
    }

    implicitHeight: Math.max(tile.height, column.implicitHeight) + 2 * padding + (buttonGrid.visible ? buttonGrid.implicitHeight + padding : 0)
    radius: compact ? Theme.radiusSmall : Theme.radius
    color: compact ? Theme.surface : Theme.background
    border: compact ? 0 : Theme.border
    borderColor: critical ? Theme.red : Theme.accent

    // Behind everything so that the buttons take priority
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: event => {
            if (root.compact && event.button === Qt.LeftButton)
                root.open();
            else if (root.compact || event.button === Qt.RightButton)
                root.dismiss();
            else if (event.button === Qt.LeftButton)
                Notifs.invokeDefault(root.entry);
            else
                Notifs.dismissAll();
        }
    }

    Rectangle {
        id: tile

        x: root.padding
        y: root.padding
        // Pictures can be wide but not tall
        readonly property real aspectRatio: root.picture ? Math.max(1, Math.min(16 / 9, picture.aspectRatio)) : 1

        // Wide pictures in popups are shorter instead, otherwise there's no space for the text
        height: !root.picture ? root.iconSize : root.compact ? root.pictureSize : root.pictureSize / aspectRatio
        width: height * aspectRatio
        radius: Theme.radiusSmall
        color: Qt.alpha(root.accent, 0.16)

        ClippingRectangle {
            anchors.fill: parent
            visible: root.picture !== ""
            radius: parent.radius
            color: "transparent"

            Image {
                id: picture

                readonly property real aspectRatio: implicitHeight > 0 ? implicitWidth / implicitHeight : 1

                anchors.fill: parent
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                // Twice the size for scaled displays. The width follows the aspect ratio.
                sourceSize.height: root.pictureSize * 2
                source: root.picture
            }
        }

        AppIcon {
            anchors.centerIn: parent
            visible: root.picture === "" && root.iconName !== ""
            implicitSize: root.iconSize / 2
            icon: root.iconName
        }

        StyledText {
            anchors.centerIn: parent
            visible: root.picture === "" && root.iconName === ""
            color: root.accent
            font.pixelSize: root.iconSize / 2
            text: root.critical ? "󰀦" : "󰂚"
        }
    }

    ColumnLayout {
        id: column

        anchors {
            left: tile.right
            right: parent.right
            leftMargin: root.padding
            rightMargin: root.padding
        }
        // Centre against the tile if there's only a line or two
        y: root.padding + Math.max(0, (tile.height - implicitHeight) / 2)
        spacing: root.spacing / 2

        RowLayout {
            Layout.fillWidth: true
            spacing: root.spacing

            StyledText {
                id: summary

                Layout.fillWidth: true
                elide: Text.ElideRight
                maximumLineCount: root.compact ? 1 : 2
                wrapMode: Text.Wrap
                font.pixelSize: root.titleSize
                font.weight: Font.Bold
                text: root.entry?.summary ?? ""
            }

            // Number of duplicates
            Rectangle {
                visible: (root.entry?.count ?? 1) > 1
                implicitWidth: Math.max(implicitHeight, countLabel.implicitWidth + root.spacing)
                implicitHeight: 18
                radius: height / 2
                color: Qt.alpha(root.accent, 0.16)

                StyledText {
                    id: countLabel

                    anchors.centerIn: parent
                    color: root.accent
                    font.pixelSize: root.detailSize
                    text: root.entry?.count ?? ""
                }
            }

            // Popups have only just arrived
            StyledText {
                visible: root.compact
                color: Theme.muted
                font.pixelSize: root.detailSize
                text: Qt.formatDateTime(root.entry?.time, "hh:mm")
            }
        }

        StyledText {
            Layout.fillWidth: true
            visible: text !== ""
            opacity: 0.8
            elide: Text.ElideRight
            maximumLineCount: root.compact ? 2 : 6
            wrapMode: Text.Wrap
            lineHeight: 1.1
            // Rich text would allow notifications to load remote images
            textFormat: Text.StyledText
            linkColor: Theme.accent
            font.pixelSize: root.bodySize
            font.weight: Font.Medium
            text: (root.entry?.body ?? "").replace(/<img[^>]*>/gi, "").replace(/\n/g, "<br>")
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.topMargin: root.spacing / 2
            visible: !root.compact && (root.entry?.progress ?? -1) >= 0
            implicitHeight: 6
            radius: height / 2
            color: Theme.surfaceHover

            Rectangle {
                width: parent.width * Math.max(0, Math.min(100, root.entry?.progress ?? 0)) / 100
                height: parent.height
                radius: height / 2
                color: root.accent

                Behavior on width {
                    NumberAnimation {
                        duration: Theme.fast
                    }
                }
            }
        }
    }

    GridLayout {
        id: buttonGrid

        readonly property real widest: Math.max(...children.map(child => child.implicitWidth))

        anchors {
            bottom: parent.bottom
            left: parent.left
            right: parent.right
            margins: root.padding
        }
        visible: root.buttons.length > 0
        // Next to each other if there's enough space for the labels
        columns: (widest + columnSpacing) * root.buttons.length - columnSpacing <= width ? root.buttons.length : 1
        columnSpacing: root.spacing
        rowSpacing: root.spacing
        uniformCellWidths: true

        Repeater {
            model: root.buttons

            delegate: Button {
                required property NotificationAction modelData

                Layout.fillWidth: true
                implicitHeight: 32
                label: modelData.text
                onClicked: Notifs.invoke(root.entry, modelData)
            }
        }
    }
}
