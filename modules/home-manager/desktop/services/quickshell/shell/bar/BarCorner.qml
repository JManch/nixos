import QtQuick
import QtQuick.Shapes
import qs.services

// Fills the corner between the bar and the edge of the screen so that the bar curves
// around the windows next to it. Drawn for the bottom left and mirrored for the rest.
Shape {
    id: root

    property bool mirrored: false
    // Same curve as Hyprland's `rounding_power`, where 2 is a circle
    readonly property real power: Config.bar.curvePower

    width: Config.bar.curve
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
            path: {
                const size = root.width;
                const points = [Qt.point(0, size)];
                const steps = 32;
                for (let i = 0; i <= steps; i++) {
                    const angle = i / steps * Math.PI / 2;
                    points.push(Qt.point(size - size * Math.pow(Math.max(0, Math.cos(angle)), 2 / root.power), size * Math.pow(Math.sin(angle), 2 / root.power)));
                }
                return points;
            }
        }
    }
}
