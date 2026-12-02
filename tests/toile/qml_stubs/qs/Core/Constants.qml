pragma Singleton
import QtQuick

// Test stand-in for Minflair's qs.Core Constants: the sizes and durations the tested files read.
// A test sets durationFactor to 0 for power saver / Hyprland's animations off.
QtObject {
    property real durationFactor: 1
    // As Minflair's: the HUD's language ("en" here: the tests read the English texts; a test sets
    // "fr" to read the French ones, so it is writable here, readonly in Minflair), its locale,
    // pick(fr, en), countText, percent. measure() passes the text through (lang.js measure is
    // tested in node: a QML test that reads a measure would need the real one).
    property string lang: "en"
    readonly property var locale: Qt.locale(lang === "fr" ? "fr_FR" : "en_US")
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
    property int size5Xl: 48
    readonly property int radiusWindow: frameRadius
    readonly property int radiusCard: sizeLg
    readonly property int radiusControl: sizeXs
    readonly property int radiusSmall: size2Xs
    readonly property int padPanel: sizeLg
    readonly property int gapSection: size2Xl
    readonly property int gapItem: sizeXs
    readonly property real strokeHair: 1
    readonly property real strokeFocus: 1.5
    readonly property real strokeIndicator: 2
    readonly property real elevationShadowNear: 1.5
    readonly property real elevationShadowFar: 3
    readonly property int typeCaption: 11
    readonly property int typeBody: 13
    readonly property int typeTitle: 16
    readonly property int typeHeading: 20
    readonly property int typeDisplay: 32
    // As Minflair's motion language: one duration, toile's glide (retours-7: all at 220 ms).
    readonly property int motionMs: 220
    property int motionShort: Math.round(motionMs * durationFactor)
    property int motionMedium: Math.round(motionMs * durationFactor)
    property int motionLong: Math.round(motionMs * durationFactor)
    readonly property int paceMs: Math.round(400 * durationFactor)
    readonly property int paceShortMs: Math.round(120 * durationFactor)
    readonly property int easeStandard: Easing.OutCubic
    readonly property int easeEnter: Easing.OutQuint
    property int animUltraFast: motionShort
    property int animFast: motionShort
    property int animNormal: motionMedium
    property int animSlow: motionLong
    property int animUltraSlow: motionLong
    property int animExpressive: motionLong

    function pick(fr, en) {
        return lang === "fr" ? fr : en;
    }

    function countText(n, frOne, frMany, enOne, enMany) {
        n = Number(n) || 0;
        if (lang === "fr")
            return n + "\u00a0" + (Math.abs(n) < 2 ? frOne : frMany);
        return n + " " + (n === 1 ? enOne : enMany);
    }

    function measure(text) {
        return String(text === undefined || text === null ? "" : text);
    }

    function percent(n) {
        return lang === "fr" ? (n + "\u00a0%") : (n + "%");
    }
}
