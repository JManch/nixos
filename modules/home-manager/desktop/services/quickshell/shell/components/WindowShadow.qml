import QtQuick
import QtQuick.Effects
import qs.services

// Separates the bar, and anything attached to it, from the windows underneath
RectangularShadow {
    offset.y: 4
    radius: Theme.radius
    blur: Theme.shadow
    color: Qt.rgba(0, 0, 0, 0.6)
}
