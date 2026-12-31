import QtQuick
import QtQuick.Shapes
import qs.services

// Wave behind the content of the bar that follows the audio, with the lowest frequencies
// on the left
Shape {
    id: root

    readonly property list<real> levels: Visualiser.levels
    // Points between each level
    readonly property int steps: 4

    // Otherwise it leaves a line whilst nothing is playing
    opacity: Visualiser.enabled && Visualiser.levels.some(l => l > 0) ? 1 : 0
    visible: opacity > 0
    preferredRendererType: Shape.CurveRenderer

    Behavior on opacity {
        NumberAnimation {
            duration: Theme.normal
        }
    }

    ShapePath {
        strokeColor: Qt.alpha(Theme.accent, 0.45)
        strokeWidth: 1.5
        fillGradient: LinearGradient {
            y2: root.height

            GradientStop {
                position: 0
                color: Qt.alpha(Theme.accent, 0.35)
            }

            GradientStop {
                position: 1
                color: Qt.alpha(Theme.accent, 0.06)
            }
        }

        PathPolyline {
            path: {
                const { width, height, levels, steps } = root;
                const count = (levels.length - 1) * steps;
                const points = [Qt.point(0, height)];
                for (let i = 0; i <= count; i++) {
                    const index = Math.floor(i / steps);
                    const blend = (1 - Math.cos((i % steps) / steps * Math.PI)) / 2;
                    const level = levels[index] * (1 - blend) + (levels[index + 1] ?? 0) * blend;
                    // Flattens towards the ends to stay within the corners of the bar
                    const taper = Math.min(1, Math.min(i, count - i) / (count * 0.06));
                    points.push(Qt.point(i / count * width, height * (1 - level * taper * 0.85)));
                }
                points.push(Qt.point(width, height));
                return points;
            }
        }
    }
}
