import QtQuick
import Quickshell
import qs.Core.Services
import "Utils/FrameCurve.js" as FrameCurve
import "Utils/lang.js" as Lang
pragma Singleton

QtObject {
    // Single source of truth for the version shown in the UI (sidebar footer,
    // Settings → System Info). Keep it in sync with the release changelog.
    readonly property string appVersion: "2.3.0"
    property string fontFamily: SettingsService.fontFamily
    // The HUD's language, the OS's (Utils/lang.js: "fr" or "en", toile's rule), read once from the
    // environment Hyprland gives the shell: every text of the HUD reads it here
    // (Constants.pick(« français », "English")), and its dates, times, numbers in Constants.locale.
    // Quickshell.env only: no binding to another singleton (tests/test_singleton_cycles.py).
    readonly property string lang: Lang.fromLocale(Quickshell.env("LC_ALL"), Quickshell.env("LC_MESSAGES"), Quickshell.env("LANG"))
    readonly property var locale: Qt.locale(Lang.localeName(lang))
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
    property int size5Xl: 48
    // The one curve of the frame (G3, third real-test feedback; retours-4 L4): the windows' corner
    // as Hyprland draws it (FrameCurve.js), for the frame's inner corners and the convex corners of
    // every panel born from it (sidebars, drawer, the capsule's open panel, the minimap), so that a
    // window maximized into the frame meets it corner to corner. Its radius is Hyprland's
    // rounding(): decoration:rounding times decoration:rounding_power / 2 (both read live by
    // HyprlandService, from literal defaults: never a binding back to this singleton). The border
    // is not added: toile's anchored box is the frame's hole and Hyprland draws the border outside
    // it, under the bands; what meets the frame's corner is the content's edge.
    readonly property real framePower: FrameCurve.power(HyprlandService.hyprRoundingPower)
    readonly property int frameRadius: Math.round(FrameCurve.radius(HyprlandService.hyprRounding, framePower))
    // The cubic handle (a fraction of the radius) of a quarter of that curve: 0.552285 for a circle.
    readonly property real frameKappa: FrameCurve.kappa(framePower)
    // The one concave join between a band of the frame and what grows out of it (the bar's
    // capsules: 18 x 16; sidebars, drawer, the minimap's corner).
    readonly property int frameFlare: sizeLg
    // Gaming bar surface height. The surface, its exclusive zone and the overlay
    // must always use the same value, so it lives here as a single source of truth.
    property int gamingBarHeight: size3Xl + 2
    // Island idle pill height. The pills, the exclusive zone (bar surface) and
    // the overlay's starting height must share this value or gaps appear.
    property int islandBarHeight: size3Xl + size2Xs
    readonly property real durationFactor: (HyprlandService.enableAnimations && !DisplayProfileService.gameModeActive && SystemInfoService.powerProfile !== "power-saver") ? (1 / Math.max(0.1, HyprlandService.animationSpeedFactor)) : 0

    // ---- The common language (retours-6 MD, design audit section 2): one source per token, read
    // by every surface of the HUD. toile and Hyprland keep their own copies of the motion values
    // (docs: toile's glide_ms, animations.lua); the values below are theirs, not new ones.

    // Radii. Nested surfaces follow "inner = outer - padding": a row inside a panel born from the
    // frame (radiusWindow, padding padPanel) is radiusCard.
    readonly property int radiusWindow: frameRadius     // windows, the frame's corners, panels born from it, Alt + Tab
    readonly property int radiusCard: sizeLg            // cards and rows in a panel, bubbles, the HUD's own windows
    readonly property int radiusControl: sizeXs         // fields, menus, tooltips, rectangular buttons
    readonly property int radiusSmall: size2Xs          // key caps, the minimap's glyphs
    // (pills, chips, switches, place badges: height / 2)

    // Spacing, on the existing scale.
    readonly property int padPanel: sizeLg              // a panel's inner margin
    readonly property int gapSection: size2Xl           // between the sections of a panel
    readonly property int gapItem: sizeXs               // between the items of a row or a list

    // Strokes.
    readonly property real strokeHair: 1                // a surface's outline, separators, idle chips
    readonly property real strokeFocus: 1.5             // the current item (keyboard cursor, selection)
    readonly property real strokeIndicator: 2           // the canvas' focus frame, the current place, the minimap's view

    // Elevation of a surface over the windows (SurfaceEdge; colours: Theme.elevation*). Level 1,
    // every surface born from the frame or floating over the windows: the hairline (strokeHair)
    // and, without Hyprland's shadows, a light shadow of two steps reaching these distances out of
    // the edge. With Hyprland's shadows, the frame's group draws the real one instead.
    readonly property real elevationShadowNear: 1.5
    readonly property real elevationShadowFar: 3

    // Type scale (pixels, before SettingsService.fontScale). typeCaption is the floor: no text of
    // the HUD is smaller (ThemedText enforces it).
    readonly property int typeCaption: 11
    readonly property int typeBody: 13
    readonly property int typeTitle: 16
    readonly property int typeHeading: 20
    readonly property int typeDisplay: 32

    // Motion: one duration, two curves, and no overshoot for what moves in space (retours-7:
    // « aligne tout sur 220 ms »). 220 ms IS toile's camera glide (glide_ms, OutCubic), and the
    // toile session sets Hyprland's window animations to it too: hovers, highlights, fades, a
    // panel opening or folding, the overview, all run for as long as the camera. The three names
    // stay, so that a use says what it is. All scaled by durationFactor (0: animations off, power
    // saver, game mode: instant).
    readonly property int motionMs: 220
    readonly property int motionShort: Math.round(motionMs * durationFactor)
    readonly property int motionMedium: Math.round(motionMs * durationFactor)
    readonly property int motionLong: Math.round(motionMs * durationFactor)
    // Paces, not transitions (retours-7 review): spinners, pulses, a float, a shake, a smoothing
    // keep their own rhythm, the motion values they had before (a long and a short one), and a use
    // scales them (Constants.paceMs * 2: a spinner's turn).
    readonly property int paceMs: Math.round(400 * durationFactor)
    readonly property int paceShortMs: Math.round(120 * durationFactor)
    // Everything that moves or resizes, in and out (= bezier 0.33, 1, 0.68, 1: toile's glide).
    readonly property int easeStandard: Easing.OutCubic
    // Openings of the morphs only (= bezier 0.22, 1, 0.36, 1): fast start, long settle.
    readonly property int easeEnter: Easing.OutQuint

    // The former names, on the three durations (every existing use follows the language).
    property int animUltraFast: motionShort
    property int animFast: motionShort
    property int animNormal: motionMedium
    property int animSlow: motionLong
    property int animUltraSlow: motionLong
    property int animExpressive: motionLong

    // The French or the English text, in the HUD's language.
    function pick(fr, en) {
        return lang === "fr" ? fr : en;
    }

    // A count and its noun (« 2 notifications », "1 file"; lang.js count).
    function countText(n, frOne, frMany, enOne, enMany) {
        return Lang.count(lang, n, frOne, frMany, enOne, enMany);
    }

    // A percentage (« 42 % », "42%").
    function percent(n) {
        return Lang.percent(lang, n);
    }

    // A measure from the system scripts ("3.92 GHz" -> « 3,92 GHz »; lang.js measure).
    function measure(text) {
        return Lang.measure(lang, text);
    }
}
