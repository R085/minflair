import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.Core
import qs.Core.Services
import "../../../../Core/Utils/FrameCurve.js" as FrameCurve
import "../../../../Core/Utils/FrameMotion.js" as FrameMotion

// The convex frame: the screen's edges as bands, the bar on top, the hole they leave open with
// rounded inner corners. For a real fullscreen window it leaves with the bar (FrameMotion): its
// inner edges slide out past the screen's edges, the rounded corners with them, and its top edge
// follows the bar's base up (`frameTop`, from ConvexDesktop), all on `fsTransitionProg` (1 shown,
// 0 gone). Its opacity only fades it in when the shell starts.
Item {
    id: root

    property bool hasFrame: true
    property bool isShellReady: false
    property int barHeight: Constants.size4Xl
    property string activeBarStyle: "convex"
    property int bezelSize: DisplayProfileService.gameModeActive ? 0 : Constants.sizeXs
    // The windows' corner (Constants.frameRadius, Constants.framePower: FrameCurve.js): a window
    // maximized into the frame meets its inner corners exactly. The corners reach `cornerOverlap`
    // past the window's antialiased rim mid-arc, so that the canvas never shows between the two.
    property int innerRadius: Constants.frameRadius
    property real innerPower: Constants.framePower
    property real cornerOverlap: FrameCurve.OVERLAP
    property real fsTransitionProg: 1
    // The frame's top edge, where the bar's base meets it (it moves up with the bar).
    property real frameTop: barHeight
    property bool enableTransitionAnim: false
    // The start of the shell: the hole comes in from past the screen's edges as the frame fades in.
    property real expandOffset: (hasFrame && isShellReady) ? 0 : 28
    property real topBezelProg: 0

    anchors.fill: parent
    opacity: (hasFrame && isShellReady) ? 1 : 0
    // Gone for a fullscreen window: nothing left to draw.
    visible: opacity > 0.001 && FrameMotion.shown(root.fsTransitionProg)
    layer.enabled: false

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: Theme.bg
            fillRule: ShapePath.OddEvenFill

            PathSvg {
                path: {
                    let W = Math.round(root.width);
                    let H = Math.round(root.height);
                    let p = root.fsTransitionProg;
                    let r = root.innerRadius;
                    let off = root.expandOffset;
                    let T = root.frameTop;
                    // The bands' inner edges, from the screen's edges (past them when gone).
                    let b = FrameMotion.inset(root.bezelSize, r, p);
                    let topBezel = (root.barHeight * root.topBezelProg) * p;
                    let inX = b - off;
                    let inY = T + topBezel - off;
                    let inW = W - 2 * b + 2 * off;
                    let inH = H - b + off - inY;
                    if (W <= 0 || H <= 0)
                        return "";

                    // The outer edge lies past the screen's sides and bottom by more than the hole
                    // can go, so that the even-odd fill never paints a part of the hole.
                    let m = r + off + 1;
                    let outer = `M ${-m} ${T} L ${W + m} ${T} L ${W + m} ${H + m} L ${-m} ${H + m} Z `;
                    let inner = FrameCurve.holePath(inX, inY, inW, inH, r, root.innerPower, root.cornerOverlap);
                    return outer + inner;
                }
            }

        }

    }

    Behavior on expandOffset {
        NumberAnimation {
            duration: Constants.animNormal
            easing.type: Easing.OutCubic
        }

    }

    Behavior on opacity {
        NumberAnimation {
            duration: Constants.animNormal
            easing.type: (root.hasFrame) ? Easing.OutCubic : Easing.InCubic
        }

    }

}
