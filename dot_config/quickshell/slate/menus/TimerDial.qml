// Kitchen timer dial: track, 12 ticks, the arc from the top clockwise and a knob at
// its end. fraction 0..1, a full turn = one hour
import QtQuick
import QtQuick.Shapes
import "../ui"

Item {
    id: dial
    property real fraction: 0
    property color ink: Theme.accent
    readonly property real middle: width / 2
    readonly property real r: width / 2 - 16
    readonly property real angle: Math.max(0, Math.min(1, fraction)) * 2 * Math.PI
    width: 210
    height: 210
    Behavior on fraction { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    function ticks(): string {              // every 5 minutes, outside the ring
        let path = "";
        for (let i = 0; i < 12; i++) {
            const x = Math.sin(i * Math.PI / 6), y = -Math.cos(i * Math.PI / 6), end = r + (i % 3 ? 12 : 15);
            path += `M ${middle + x * (r + 10)} ${middle + y * (r + 10)} L ${middle + x * end} ${middle + y * end} `;
        }
        return path;
    }
    component Arc: ShapePath {
        property real sweep: 360
        fillColor: "transparent"
        strokeWidth: 14
        capStyle: ShapePath.RoundCap
        PathAngleArc { centerX: dial.middle; centerY: dial.middle; radiusX: dial.r; radiusY: dial.r; startAngle: -90; sweepAngle: sweep }
    }
    Shape {
        anchors.fill: parent
        Arc { strokeColor: Theme.alpha(Theme.steel, 0.35) }
        ShapePath {
            fillColor: "transparent"
            strokeColor: Theme.alpha(Theme.comment, 0.7)
            strokeWidth: 2
            capStyle: ShapePath.RoundCap
            PathSvg { path: dial.ticks() }
        }
    }
    Shape {
        anchors.fill: parent
        visible: dial.angle > 0
        Arc { strokeColor: Theme.alpha(dial.ink, 0.25); strokeWidth: 24; sweep: dial.angle * 180 / Math.PI }
        Arc { strokeColor: dial.ink; sweep: dial.angle * 180 / Math.PI }
    }
    Rectangle {
        visible: dial.angle > 0
        width: 18
        height: 18
        radius: 9
        x: dial.middle + Math.sin(dial.angle) * dial.r - 9
        y: dial.middle - Math.cos(dial.angle) * dial.r - 9
        color: Theme.fg
    }
}
