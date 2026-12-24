import QtQuick
import QtQuick.Shapes

// Soft ring of light that spreads out from a point as `progress` goes from 0 to 1
Shape {
    id: root

    required property real origin
    required property color color
    property real progress: 0
    // The ring has left the furthest end by the time it finishes
    readonly property real reach: 1.6 * Math.max(origin, width - origin)

    // Eases in and out on both sides of the ring so that it has no visible edges
    function glow(position: real): color {
        const peak = 0.7;
        const distance = position < peak ? position / peak : (1 - position) / (1 - peak);
        const strength = distance * distance * (3 - 2 * distance);
        // Leaves some light behind so that there isn't a hole in the middle
        return Qt.alpha(color, 0.35 * (position < peak ? 0.35 + 0.65 * strength : strength));
    }

    // Fades in from nothing and out before reaching the ends
    opacity: Math.min(1, progress / 0.15) * (1 - progress)

    ShapePath {
        strokeWidth: -1

        fillGradient: RadialGradient {
            centerX: root.origin
            centerY: root.height / 2
            focalX: centerX
            focalY: centerY
            // Starts off wide enough to be a glow instead of a dot
            centerRadius: root.height + root.progress * root.reach

            GradientStop { position: 0; color: root.glow(0) }
            GradientStop { position: 0.1; color: root.glow(0.1) }
            GradientStop { position: 0.2; color: root.glow(0.2) }
            GradientStop { position: 0.3; color: root.glow(0.3) }
            GradientStop { position: 0.4; color: root.glow(0.4) }
            GradientStop { position: 0.5; color: root.glow(0.5) }
            GradientStop { position: 0.6; color: root.glow(0.6) }
            GradientStop { position: 0.7; color: root.glow(0.7) }
            GradientStop { position: 0.76; color: root.glow(0.76) }
            GradientStop { position: 0.82; color: root.glow(0.82) }
            GradientStop { position: 0.88; color: root.glow(0.88) }
            GradientStop { position: 0.94; color: root.glow(0.94) }
            GradientStop { position: 1; color: root.glow(1) }
        }

        PathRectangle {
            width: root.width
            height: root.height
        }
    }
}
