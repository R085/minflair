import QtQuick
import "../../../../Core/Components"

// The top edge's peek zone: the 2 px at the top of the screen, centred on the capsule and wider
// than it (max(480, capsule + 240), never wider than the screen). Resting the pointer there says
// `dwelled()` (DwellZone: once per stay, never with a button held, no timer while the pointer is
// away).
//
// It lies inside the bar's own input region: no new input surface. Passive (a HoverHandler and a
// passive PointHandler, no MouseArea): the bar under it keeps its clicks and its hover. It sits
// ABOVE the bar, since a MouseArea above a DwellZone would take presses before its PointHandler
// sees them (then a dwell could fire with a button held).
DwellZone {
    id: root

    property real capsuleWidth: 0
    property real span: parent ? parent.width : 0
    readonly property int minWidth: 480
    readonly property int sideMargin: 240
    readonly property real zoneWidth: Math.max(0, Math.min(span, Math.max(minWidth, capsuleWidth + sideMargin)))

    x: Math.round((span - zoneWidth) / 2)
    y: 0
    width: zoneWidth
    height: 2
}
