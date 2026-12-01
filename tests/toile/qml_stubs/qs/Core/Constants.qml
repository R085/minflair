pragma Singleton
import QtQuick

// Test stand-in for Minflair's qs.Core Constants: the sizes and durations the tested files read.
// A test sets durationFactor to 0 for power saver / Hyprland's animations off.
QtObject {
    property real durationFactor: 1
    property string fontFamily: ""
    property int size3Xs: 2
    property int size2Xs: 4
    property int sizeXs: 8
    property int sizeSm: 12
    property int sizeMd: 14
    property int sizeLg: 16
    property int sizeXl: 20
    property int size2Xl: 24
    property int size3Xl: 32
    property int size4Xl: 40
    // As Minflair's: the windows' radius (Hyprland's decoration:rounding) and the band's flare.
    property int frameRadius: 32
    property real framePower: 2
    property real frameKappa: 0.552285
    property int frameFlare: sizeLg
    property int animFast: Math.round(150 * durationFactor)
    property int animNormal: Math.round(250 * durationFactor)
    property int animSlow: Math.round(350 * durationFactor)
    property int animUltraSlow: Math.round(400 * durationFactor)
    property int animExpressive: Math.round(500 * durationFactor)
}
