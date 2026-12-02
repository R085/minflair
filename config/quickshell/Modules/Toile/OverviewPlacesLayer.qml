pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Core
import qs.Core.Services
import qs.Modules.Bar

// One layer of the overview's places (OverviewPlaces.qml): their outlines in the Bottom layer, under
// the windows, or their numbers in the Top layer, above them. Full screen, transparent, no input
// (toile handles the overview's clicks), no keyboard; mapped only during the overview.
PanelWindow {
    id: surface

    required property bool outlinesLayer
    property bool shown: false
    readonly property real appear: placesView.appear
    // What the canvas shows (the frame's hole: under the bar's band, inside the side and bottom
    // bands of the convex frame) and what the HUD draws over it (the capsule, the minimap): the
    // numbers keep to the one and clear of the others. A panel open during the overview takes the
    // numbers away (its place on screen is its own).
    readonly property bool _convex: SettingsService.barStyle === "convex"
    readonly property int _top: BarStyleConfig.barHeight(SettingsService.barStyle) + BarStyleConfig.barMarginTop(SettingsService.barStyle)
    readonly property int _band: surface._convex ? Constants.sizeXs : 0
    readonly property var safeRect: ({
        "x": surface._band,
        "y": surface._top,
        "w": Math.max(0, surface.width - 2 * surface._band),
        "h": Math.max(0, surface.height - surface._top - surface._band)
    })
    readonly property var avoidRects: [AppState.minimapRect, surface._convex ? {
        "x": (surface.width - AppState.barConvexWidth) / 2,
        "y": 0,
        "w": AppState.barConvexWidth,
        "h": AppState.barConvexHeight
    } : null]

    color: "transparent"
    focusable: false
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: surface.outlinesLayer ? WlrLayer.Bottom : WlrLayer.Top
    WlrLayershell.namespace: surface.outlinesLayer ? "minflair-overview-places" : "minflair-overview-labels"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    OverviewPlacesView {
        id: placesView

        anchors.fill: parent
        scene: ToileService.scene
        view: ToileService.view
        names: ToileService.placeNames
        shown: surface.shown
        outlines: surface.outlinesLayer
        badges: !surface.outlinesLayer && AppState.activeWidget === ""
        safeRect: surface.safeRect
        avoidRects: surface.avoidRects
    }

    mask: Region {
    }

}
