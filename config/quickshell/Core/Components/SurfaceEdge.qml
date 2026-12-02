import QtQuick
import QtQuick.Shapes
import qs.Core
import qs.Core.Services

// The edge of a surface over the windows (retours-6 MD, design audit 1.5 and 2.4): a hairline in
// Theme.outline, and a light shadow when Hyprland's own are off (the frame's group draws the real
// one otherwise). Without it a panel of bg on a black terminal (1.01:1) loses its shape.
//
// It goes UNDER the surface, at the surface's place and size, with the surface's own path (the
// one its background fills): the strokes are centred on that path and the surface covers their
// inner half, so only the outer half shows, outside the surface, never over its content, and the
// surface's clip never cuts it. Where the path runs along the frame's band (a panel's root), the
// band, drawn above the panels, covers it: only the free edges show.
//
// Cost: a stroke of the path the surface already has, redrawn only when that path changes (a
// morph); nothing at rest.
Shape {
    id: root

    property string path: ""
    property color outlineColor: Theme.outline
    readonly property bool _shadow: !HyprlandService.hyprShadow || DisplayProfileService.gameModeActive || SystemInfoService.powerProfile === "power-saver"

    preferredRendererType: Shape.CurveRenderer

    // The light shadow: two strokes, Constants.elevationShadowFar and ...Near out of the edge
    // (a stroke is centred on the path: twice as wide).
    ShapePath {
        strokeWidth: root._shadow ? Constants.elevationShadowFar * 2 : 0
        strokeColor: root._shadow ? Theme.elevationShadowFar : "transparent"
        fillColor: "transparent"
        joinStyle: ShapePath.RoundJoin

        PathSvg {
            path: root._shadow ? root.path : ""
        }
    }

    ShapePath {
        strokeWidth: root._shadow ? Constants.elevationShadowNear * 2 : 0
        strokeColor: root._shadow ? Theme.elevationShadowNear : "transparent"
        fillColor: "transparent"
        joinStyle: ShapePath.RoundJoin

        PathSvg {
            path: root._shadow ? root.path : ""
        }
    }

    // The hairline: Constants.strokeHair out of the edge.
    ShapePath {
        strokeWidth: Constants.strokeHair * 2
        strokeColor: root.outlineColor
        fillColor: "transparent"
        joinStyle: ShapePath.RoundJoin

        PathSvg {
            path: root.path
        }
    }
}
