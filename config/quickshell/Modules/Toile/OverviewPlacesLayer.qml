pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Core
import qs.Core.Services
import qs.Modules.Bar

// One layer of the overview's places (OverviewPlaces.qml): their outlines in the Bottom layer, under
// the windows, or their numbers in the Top layer, above them. Full screen, transparent, mapped only
// during the overview. The outlines take no input (toile handles the overview's clicks); the numbers
// take clicks on their pills only (retours-7 parked: once goes there, twice renames the workspace,
// OverviewPlacesView), toile still every other one (a screen surface under the cursor is never its
// pick). The keyboard only while a name is edited, and the grab then: a click beside the field
// cancels (it reaches nothing else), as the minimap's field does.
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

    readonly property bool editing: placesView.editing !== 0
    readonly property var rects: placesView.badgeRects

    color: "transparent"
    focusable: surface.editing
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: surface.outlinesLayer ? WlrLayer.Bottom : WlrLayer.Top
    WlrLayershell.namespace: surface.outlinesLayer ? "minflair-overview-places" : "minflair-overview-labels"
    WlrLayershell.keyboardFocus: surface.editing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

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
        interactive: !surface.outlinesLayer
        canRename: ToileService.has("names")
        lang: ToileService.lang
        onGotoRequested: (n) => ToileService.gotoPlace(n)
        onRenameRequested: (n, text) => ToileService.renamePlace(n, text)
    }

    // While a name is edited: a click outside this layer cancels (and reaches nothing else).
    HyprlandFocusGrab {
        active: surface.editing
        windows: [surface]
        onCleared: placesView.endEditing(false, "")
    }

    // The pills, at most nine (one per workspace); nothing for the outlines.
    mask: Region {
        Region {
            readonly property var r: surface.rects[0]

            x: r ? r.x : 0
            y: r ? r.y : 0
            width: r ? r.w : 0
            height: r ? r.h : 0
        }

        Region {
            readonly property var r: surface.rects[1]

            x: r ? r.x : 0
            y: r ? r.y : 0
            width: r ? r.w : 0
            height: r ? r.h : 0
        }

        Region {
            readonly property var r: surface.rects[2]

            x: r ? r.x : 0
            y: r ? r.y : 0
            width: r ? r.w : 0
            height: r ? r.h : 0
        }

        Region {
            readonly property var r: surface.rects[3]

            x: r ? r.x : 0
            y: r ? r.y : 0
            width: r ? r.w : 0
            height: r ? r.h : 0
        }

        Region {
            readonly property var r: surface.rects[4]

            x: r ? r.x : 0
            y: r ? r.y : 0
            width: r ? r.w : 0
            height: r ? r.h : 0
        }

        Region {
            readonly property var r: surface.rects[5]

            x: r ? r.x : 0
            y: r ? r.y : 0
            width: r ? r.w : 0
            height: r ? r.h : 0
        }

        Region {
            readonly property var r: surface.rects[6]

            x: r ? r.x : 0
            y: r ? r.y : 0
            width: r ? r.w : 0
            height: r ? r.h : 0
        }

        Region {
            readonly property var r: surface.rects[7]

            x: r ? r.x : 0
            y: r ? r.y : 0
            width: r ? r.w : 0
            height: r ? r.h : 0
        }

        Region {
            readonly property var r: surface.rects[8]

            x: r ? r.x : 0
            y: r ? r.y : 0
            width: r ? r.w : 0
            height: r ? r.h : 0
        }

    }

}
