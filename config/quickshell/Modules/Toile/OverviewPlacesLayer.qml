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
    readonly property var rects: placesView.inputRects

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

    // The pills, at most nine (one per workspace), each its capsule (a rectangle between two
    // discs, whole pixels); nothing for the outlines.
    mask: Region {
        Region {
            id: pill0

            readonly property var r: surface.rects[0]
            readonly property int d: r ? Math.min(r.h, r.w) : 0

            x: r ? r.x + d / 2 : 0
            y: r ? r.y : 0
            width: r ? r.w - d : 0
            height: r ? r.h : 0

            Region {
                shape: RegionShape.Ellipse
                x: pill0.r ? pill0.r.x : 0
                y: pill0.r ? pill0.r.y : 0
                width: pill0.d
                height: pill0.d
            }

            Region {
                shape: RegionShape.Ellipse
                x: pill0.r ? pill0.r.x + pill0.r.w - pill0.d : 0
                y: pill0.r ? pill0.r.y : 0
                width: pill0.d
                height: pill0.d
            }

        }

        Region {
            id: pill1

            readonly property var r: surface.rects[1]
            readonly property int d: r ? Math.min(r.h, r.w) : 0

            x: r ? r.x + d / 2 : 0
            y: r ? r.y : 0
            width: r ? r.w - d : 0
            height: r ? r.h : 0

            Region {
                shape: RegionShape.Ellipse
                x: pill1.r ? pill1.r.x : 0
                y: pill1.r ? pill1.r.y : 0
                width: pill1.d
                height: pill1.d
            }

            Region {
                shape: RegionShape.Ellipse
                x: pill1.r ? pill1.r.x + pill1.r.w - pill1.d : 0
                y: pill1.r ? pill1.r.y : 0
                width: pill1.d
                height: pill1.d
            }

        }

        Region {
            id: pill2

            readonly property var r: surface.rects[2]
            readonly property int d: r ? Math.min(r.h, r.w) : 0

            x: r ? r.x + d / 2 : 0
            y: r ? r.y : 0
            width: r ? r.w - d : 0
            height: r ? r.h : 0

            Region {
                shape: RegionShape.Ellipse
                x: pill2.r ? pill2.r.x : 0
                y: pill2.r ? pill2.r.y : 0
                width: pill2.d
                height: pill2.d
            }

            Region {
                shape: RegionShape.Ellipse
                x: pill2.r ? pill2.r.x + pill2.r.w - pill2.d : 0
                y: pill2.r ? pill2.r.y : 0
                width: pill2.d
                height: pill2.d
            }

        }

        Region {
            id: pill3

            readonly property var r: surface.rects[3]
            readonly property int d: r ? Math.min(r.h, r.w) : 0

            x: r ? r.x + d / 2 : 0
            y: r ? r.y : 0
            width: r ? r.w - d : 0
            height: r ? r.h : 0

            Region {
                shape: RegionShape.Ellipse
                x: pill3.r ? pill3.r.x : 0
                y: pill3.r ? pill3.r.y : 0
                width: pill3.d
                height: pill3.d
            }

            Region {
                shape: RegionShape.Ellipse
                x: pill3.r ? pill3.r.x + pill3.r.w - pill3.d : 0
                y: pill3.r ? pill3.r.y : 0
                width: pill3.d
                height: pill3.d
            }

        }

        Region {
            id: pill4

            readonly property var r: surface.rects[4]
            readonly property int d: r ? Math.min(r.h, r.w) : 0

            x: r ? r.x + d / 2 : 0
            y: r ? r.y : 0
            width: r ? r.w - d : 0
            height: r ? r.h : 0

            Region {
                shape: RegionShape.Ellipse
                x: pill4.r ? pill4.r.x : 0
                y: pill4.r ? pill4.r.y : 0
                width: pill4.d
                height: pill4.d
            }

            Region {
                shape: RegionShape.Ellipse
                x: pill4.r ? pill4.r.x + pill4.r.w - pill4.d : 0
                y: pill4.r ? pill4.r.y : 0
                width: pill4.d
                height: pill4.d
            }

        }

        Region {
            id: pill5

            readonly property var r: surface.rects[5]
            readonly property int d: r ? Math.min(r.h, r.w) : 0

            x: r ? r.x + d / 2 : 0
            y: r ? r.y : 0
            width: r ? r.w - d : 0
            height: r ? r.h : 0

            Region {
                shape: RegionShape.Ellipse
                x: pill5.r ? pill5.r.x : 0
                y: pill5.r ? pill5.r.y : 0
                width: pill5.d
                height: pill5.d
            }

            Region {
                shape: RegionShape.Ellipse
                x: pill5.r ? pill5.r.x + pill5.r.w - pill5.d : 0
                y: pill5.r ? pill5.r.y : 0
                width: pill5.d
                height: pill5.d
            }

        }

        Region {
            id: pill6

            readonly property var r: surface.rects[6]
            readonly property int d: r ? Math.min(r.h, r.w) : 0

            x: r ? r.x + d / 2 : 0
            y: r ? r.y : 0
            width: r ? r.w - d : 0
            height: r ? r.h : 0

            Region {
                shape: RegionShape.Ellipse
                x: pill6.r ? pill6.r.x : 0
                y: pill6.r ? pill6.r.y : 0
                width: pill6.d
                height: pill6.d
            }

            Region {
                shape: RegionShape.Ellipse
                x: pill6.r ? pill6.r.x + pill6.r.w - pill6.d : 0
                y: pill6.r ? pill6.r.y : 0
                width: pill6.d
                height: pill6.d
            }

        }

        Region {
            id: pill7

            readonly property var r: surface.rects[7]
            readonly property int d: r ? Math.min(r.h, r.w) : 0

            x: r ? r.x + d / 2 : 0
            y: r ? r.y : 0
            width: r ? r.w - d : 0
            height: r ? r.h : 0

            Region {
                shape: RegionShape.Ellipse
                x: pill7.r ? pill7.r.x : 0
                y: pill7.r ? pill7.r.y : 0
                width: pill7.d
                height: pill7.d
            }

            Region {
                shape: RegionShape.Ellipse
                x: pill7.r ? pill7.r.x + pill7.r.w - pill7.d : 0
                y: pill7.r ? pill7.r.y : 0
                width: pill7.d
                height: pill7.d
            }

        }

        Region {
            id: pill8

            readonly property var r: surface.rects[8]
            readonly property int d: r ? Math.min(r.h, r.w) : 0

            x: r ? r.x + d / 2 : 0
            y: r ? r.y : 0
            width: r ? r.w - d : 0
            height: r ? r.h : 0

            Region {
                shape: RegionShape.Ellipse
                x: pill8.r ? pill8.r.x : 0
                y: pill8.r ? pill8.r.y : 0
                width: pill8.d
                height: pill8.d
            }

            Region {
                shape: RegionShape.Ellipse
                x: pill8.r ? pill8.r.x + pill8.r.w - pill8.d : 0
                y: pill8.r ? pill8.r.y : 0
                width: pill8.d
                height: pill8.d
            }

        }

    }

}
