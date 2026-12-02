import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.Core
import qs.Core.Components
import qs.Core.Services
import "../../../../Core/Utils/FrameMotion.js" as FrameMotion

Item {
    id: root

    property bool enableShadow: true
    property color color: Theme.bg
    property color borderColor: "transparent"
    property real borderWidth: 0
    property real flareWidth: Constants.sizeLg + 2
    property real flareHeight: Constants.sizeLg
    property real bottomRadius: Constants.sizeLg
    property real centerBottomRadius: bottomRadius
    // The cubic handle of the centre's bottom corners: the frame's curve (Constants.frameKappa), as
    // they grow to the frame's radius with the capsule's panel.
    property real centerKappa: Constants.frameKappa
    property real topBezel: Constants.sizeXs
    property real baseHeight: 44
    property real leftW: 0
    property real centerX: 0
    property real centerW: 0
    property real rightW: 0
    property real centerHeight: height
    // A window maximized by toile (ConvexBar): 0 the band between the capsules at `topBezel`, 1
    // filled down to `baseHeight`, the capsules' flares and bottom corners melted into it
    // (FrameMotion.bandCeiling, notchScale). The capsules' outlines do not move.
    property real bandFill: 0
    // The outline the shape fills, at its current geometry.
    readonly property string shapePath: getPath(width, height, leftW, centerX, centerW, rightW, topBezel, flareWidth, flareHeight, bottomRadius, centerHeight, baseHeight, centerBottomRadius, bandFill)

    // The centre notch alone, open at the band (its flares start on the band's edge): the capsule's
    // free edge, which SurfaceEdge strokes while the capsule is more than its idle pill.
    function centerEdgePath(tb, fw, fh, br, cX, cW, cH, baseH, cbr, fill) {
        let baseR = (cbr !== undefined && cbr > 0) ? cbr : br;
        // The band's ceiling (the band itself while it fills: getPath's), and what is left of the
        // flares and the bottom corners under it.
        tb = FrameMotion.bandCeiling(tb, baseH > 0 ? baseH : cH, fill || 0);
        let cs = FrameMotion.notchScale(fill || 0, cH - tb, fh, baseR);
        if (cW <= 2 * fw || cH <= tb)
            return "";

        fh = fh * cs;
        let centerR = baseR * cs;
        let ck = 1 - root.centerKappa;
        let p = `M ${cX} ${tb} `;
        p += `C ${cX + fw * 0.55} ${tb}, ${cX + fw} ${fh * 0.45 + tb}, ${cX + fw} ${fh + tb} `;
        if (cH - centerR > fh + tb)
            p += `L ${cX + fw} ${cH - centerR} `;

        p += `C ${cX + fw} ${cH - centerR * ck}, ${cX + fw + centerR * ck} ${cH}, ${cX + fw + centerR} ${cH} `;
        p += `L ${cX + cW - fw - centerR} ${cH} `;
        p += `C ${cX + cW - fw - centerR * ck} ${cH}, ${cX + cW - fw} ${cH - centerR * ck}, ${cX + cW - fw} ${cH - centerR} `;
        if (cH - centerR > fh + tb)
            p += `L ${cX + cW - fw} ${fh + tb} `;

        p += `C ${cX + cW - fw} ${fh * 0.45 + tb}, ${cX + cW - fw * 0.55} ${tb}, ${cX + cW} ${tb}`;
        return p;
    }

    function getPath(w, h, lW, cX, cW, rW, tb, fw, fh, br, cH, baseH, cbr, fill) {
        if (w <= 0 || h <= 0)
            return "";

        let bh = baseH > 0 ? baseH : h;
        let baseR = (cbr !== undefined && cbr > 0) ? cbr : br;
        // The band between the capsules fills down to the bar's base: its bridges go down with it,
        // the flares and the bottom corners of the side notches (and the centre's, as far as its
        // room under the band asks) shrink to nothing, all three bottoms in line at the base.
        let f = fill || 0;
        tb = FrameMotion.bandCeiling(tb, bh, f);
        let ss = FrameMotion.notchScale(f, bh - tb, fh, br);
        let cs = FrameMotion.notchScale(f, cH - tb, fh, baseR);
        let cfh = fh * cs;
        let centerR = baseR * cs;
        fh = fh * ss;
        br = br * ss;
        let ck = 1 - root.centerKappa;
        let p = `M 0 0 `;
        // 1. Left notch
        p += `L 0 ${bh} `;
        p += `L ${lW - fw - br} ${bh} `;
        p += `C ${lW - fw - br * 0.45} ${bh}, ${lW - fw} ${bh - br * 0.45}, ${lW - fw} ${bh - br} `;
        if (bh - br > fh + tb)
            p += `L ${lW - fw} ${fh + tb} `;

        p += `C ${lW - fw} ${fh * 0.45 + tb}, ${lW - fw * 0.55} ${tb}, ${lW} ${tb} `;
        // 2. Bridge 1
        p += `L ${cX} ${tb} `;
        // 3. Flare into center notch
        p += `C ${cX + fw * 0.55} ${tb}, ${cX + fw} ${cfh * 0.45 + tb}, ${cX + fw} ${cfh + tb} `;
        if (cH - centerR > cfh + tb)
            p += `L ${cX + fw} ${cH - centerR} `;

        p += `C ${cX + fw} ${cH - centerR * ck}, ${cX + fw + centerR * ck} ${cH}, ${cX + fw + centerR} ${cH} `;
        // 4. Center notch bottom
        p += `L ${cX + cW - fw - centerR} ${cH} `;
        p += `C ${cX + cW - fw - centerR * ck} ${cH}, ${cX + cW - fw} ${cH - centerR * ck}, ${cX + cW - fw} ${cH - centerR} `;
        if (cH - centerR > cfh + tb)
            p += `L ${cX + cW - fw} ${cfh + tb} `;

        p += `C ${cX + cW - fw} ${cfh * 0.45 + tb}, ${cX + cW - fw * 0.55} ${tb}, ${cX + cW} ${tb} `;
        // 5. Bridge 2
        let rX = w - rW;
        p += `L ${rX} ${tb} `;
        // 6. Flare into right notch
        p += `C ${rX + fw * 0.55} ${tb}, ${rX + fw} ${fh * 0.45 + tb}, ${rX + fw} ${fh + tb} `;
        if (bh - br > fh + tb)
            p += `L ${rX + fw} ${bh - br} `;

        p += `C ${rX + fw} ${bh - br * 0.45}, ${rX + fw + br * 0.45} ${bh}, ${rX + fw + br} ${bh} `;
        // 7. Right notch and close
        p += `L ${w} ${bh} `;
        p += `L ${w} 0 `;
        p += `Z`;
        return p;
    }

    Shape {
        id: visibleShape

        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        layer.enabled: root.enableShadow && HyprlandService.hyprShadow && root.opacity > 0.001
        layer.smooth: root.enableShadow
        layer.samples: root.enableShadow ? 4 : 1

        ShapePath {
            strokeWidth: root.borderWidth
            strokeColor: root.borderColor
            fillColor: root.color

            PathSvg {
                path: root.shapePath
            }

        }

        layer.effect: MultiEffect {
            shadowEnabled: root.enableShadow && HyprlandService.hyprShadow && !DisplayProfileService.gameModeActive && (SystemInfoService.powerProfile !== "power-saver") && root.opacity > 0.001
            shadowColor: Qt.rgba(Theme.shadow.r, Theme.shadow.g, Theme.shadow.b, Theme.isDark ? 1 : Math.min(1, Theme.shadow.a * 1.6))
            blurMax: HyprlandService.hyprShadowRange
            shadowBlur: 1
            shadowVerticalOffset: 0
            shadowHorizontalOffset: 0
        }

    }

    Behavior on color {
        ColorAnimation {
            duration: Constants.animNormal
        }

    }

}
