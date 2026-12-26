import QtQuick
import QtQuick.Shapes
import qs.services

// Rectangle with the same corners as windows, which aren't circular
Item {
    id: root

    property int border: 0
    property real radius: 0
    property real topLeftRadius: radius
    property real topRightRadius: radius
    property real bottomLeftRadius: radius
    property real bottomRightRadius: radius

    component Outline: Shape {
        id: outline

        required property color color
        // How much smaller the corners are
        property int inset: 0

        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: outline.color
            strokeColor: "transparent"
            strokeWidth: 0

            PathPolyline {
                path: {
                    const { width, height } = outline;
                    const [tl, tr, bl, br] = [root.topLeftRadius, root.topRightRadius, root.bottomLeftRadius, root.bottomRightRadius].map(r => Math.max(0, r - outline.inset));
                    return [
                        ...Theme.corner(tl).map(p => Qt.point(tl - p.x, tl - p.y)),
                        ...Theme.corner(tr).reverse().map(p => Qt.point(width - tr + p.x, tr - p.y)),
                        ...Theme.corner(br).map(p => Qt.point(width - br + p.x, height - br + p.y)),
                        ...Theme.corner(bl).reverse().map(p => Qt.point(bl - p.x, height - bl + p.y))
                    ];
                }
            }
        }
    }

    Outline {
        anchors.fill: parent
        visible: root.border > 0
        color: Theme.outline
    }

    Outline {
        anchors.fill: parent
        anchors.margins: root.border
        inset: root.border
        color: Theme.background
    }
}
