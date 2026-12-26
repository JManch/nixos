import QtQuick
import QtQuick.Shapes
import qs.services

// Fills the corner between the bar and the edge of the screen so that the bar curves
// around the windows next to it. Drawn for the bottom left and mirrored for the rest.
Shape {
    id: root

    required property int radius
    property bool mirrored: false

    width: radius
    height: width
    y: Config.bar.bottom ? -height : Config.bar.height
    preferredRendererType: Shape.CurveRenderer

    transform: Scale {
        origin.x: root.width / 2
        origin.y: root.height / 2
        xScale: root.mirrored ? -1 : 1
        yScale: Config.bar.bottom ? 1 : -1
    }

    ShapePath {
        fillColor: Theme.background
        strokeColor: "transparent"
        strokeWidth: 0

        PathPolyline {
            path: [Qt.point(0, root.height), ...Theme.corner(root.width).map(p => Qt.point(root.width - p.x, p.y))]
        }
    }
}
