// Gitpulse's heartbeat line: whole when it can hear the forges, cut when not.
import QtQuick
import QtQuick.Shapes

Item {
    id: pulse

    property color color: "white"
    property bool broken: false

    implicitWidth: 72
    implicitHeight: 40

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: pulse.color
            strokeWidth: 3
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            PathSvg {
                path: pulse.broken ? "M4 20h18M50 20h18M30 14l12 12M42 14L30 26" : "M4 20h16l6-14 10 28 7-20 4 6h21"
            }
        }
    }
}
