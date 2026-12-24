import QtQuick
import Quickshell
import Quickshell.Widgets

// Accepts an icon name, path or url
IconImage {
    property string icon

    asynchronous: true
    source: !icon ? "" : icon.startsWith("/") ? `file://${icon}` : icon.includes("://") ? icon : Quickshell.iconPath(icon, "application-x-executable")
}
