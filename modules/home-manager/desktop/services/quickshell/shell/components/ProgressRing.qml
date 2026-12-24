import QtQuick
import QtQuick.Shapes
import qs.services

Shape {
    id: root

    property real progress
    property color color: Theme.accent
    property int thickness: 4

    preferredRendererType: Shape.CurveRenderer

    component Arc: ShapePath {
        property real sweep: 360

        fillColor: "transparent"
        strokeWidth: root.thickness
        capStyle: ShapePath.RoundCap

        PathAngleArc {
            centerX: root.width / 2
            centerY: root.height / 2
            radiusX: (root.width - root.thickness) / 2
            radiusY: (root.height - root.thickness) / 2
            startAngle: -90
            sweepAngle: sweep
        }
    }

    Arc {
        strokeColor: Qt.alpha(root.color, 0.2)
    }

    Arc {
        strokeColor: root.progress > 0 ? root.color : "transparent"
        sweep: 360 * Math.min(1, root.progress)
    }
}
