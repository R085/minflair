import QtQuick
import QtTest
import "../../../config/quickshell/Modules/Bar/Styles/Convex"

// retours-6 audit D n° 2: with a window maximized by toile, the band between the capsules fills
// down to the bar's base (`bandFill` 1), the frame's colour above the window; the capsules'
// flares and bottom corners melt into it, their outlines do not move. At rest (`bandFill` 0) the
// path is the 8 px band as before.
Item {
    id: scene

    width: 1280
    height: 120

    ConvexShape {
        id: shape

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 40
        enableShadow: false
        topBezel: 8
        baseHeight: 40
        flareWidth: 18
        flareHeight: 16
        bottomRadius: 16
        leftW: 120
        centerX: 540
        centerW: 200
        centerHeight: 40
        rightW: 140
    }

    TestCase {
        name: "ConvexShape"

        // The path's points, as [x, y] pairs (control points included).
        function points(path) {
            const n = path.replace(/[MLCZ,]/g, " ").trim().split(/\s+/).filter((t) => t !== "").map(Number);
            let out = [];
            for (let i = 0; i + 1 < n.length; i += 2)
                out.push([n[i], n[i + 1]]);
            return out;
        }

        function pathAt(fill, cH) {
            return shape.getPath(1280, Math.max(40, cH), 120, 540, 200, 140, 8, 18, 16, 16, cH, 40, 16, fill);
        }

        function test_rest_is_the_8_px_band() {
            const p = pathAt(0, 40);
            compare(pathAt(undefined, 40), p, "no fill is the rest");
            verify(p.indexOf("L 540 8 ") >= 0, "first bridge at the band: " + p);
            verify(p.indexOf("L 1140 8 ") >= 0, "second bridge at the band: " + p);
            verify(p.indexOf("L 86 40 ") >= 0, "left notch's bottom up to its corner: " + p);
        }

        function test_filled_is_flat_at_the_base() {
            const pts = points(pathAt(1, 40));
            verify(pts.length > 10);
            for (const [x, y] of pts)
                verify(y === 0 || Math.abs(y - 40) < 1e-9, "a point off the top edge and the base: " + x + "," + y);
        }

        function test_halfway_nothing_above_the_ceiling() {
            const pts = points(pathAt(0.5, 40));
            for (const [x, y] of pts)
                verify(y === 0 || y >= 24 - 1e-9, "above the ceiling at 24: " + x + "," + y);
            verify(pathAt(0.5, 40).indexOf("L 540 24 ") >= 0, "the bridge at 24");
        }

        function test_capsule_outlines_do_not_move() {
            // The notches' sides stay where they are at every step (x = lW - fw, cX + fw, ...).
            for (const f of [0, 0.3, 0.7]) {
                const p = pathAt(f, 40);
                verify(p.indexOf(" 102 ") >= 0 && p.indexOf(" 558 ") >= 0 && p.indexOf(" 722 ") >= 0 && p.indexOf(" 1158 ") >= 0, "sides moved at " + f + ": " + p);
            }
        }

        function test_centre_hanging_lower_keeps_its_flares() {
            // A notification in the capsule: the notch hangs to 96, its flares whole under the band.
            const p = pathAt(1, 96);
            verify(p.indexOf("L 540 40 ") >= 0, "the band at the base: " + p);
            verify(p.indexOf("558 56") >= 0, "the centre's flare whole (16 px) under the band: " + p);
            verify(p.indexOf(" 96 ") >= 0, "its bottom where it was: " + p);
        }

        function test_centre_edge_follows_the_band() {
            compare(shape.centerEdgePath(8, 18, 16, 16, 540, 200, 40, 40, 16, 1), "", "a capsule flush with the filled band has no free edge");
            const e = shape.centerEdgePath(8, 18, 16, 16, 540, 200, 96, 40, 16, 1);
            verify(e.indexOf("M 540 40 ") === 0, "the free edge starts on the filled band: " + e);
            compare(shape.centerEdgePath(8, 18, 16, 16, 540, 200, 96, 40, 16, 0), shape.centerEdgePath(8, 18, 16, 16, 540, 200, 96, 40, 16), "rest unchanged");
            verify(shape.centerEdgePath(8, 18, 16, 16, 540, 200, 96, 40, 16, 0).indexOf("M 540 8 ") === 0);
        }

        function test_band_fill_reaches_the_shape() {
            // What the shape fills (shapePath, its PathSvg's), not a path computed here.
            const rest = shape.shapePath;
            verify(rest.indexOf("L 540 8 ") >= 0, "at rest: " + rest);
            shape.bandFill = 1;
            verify(shape.shapePath !== rest, "bandFill never reached the shape");
            for (const [x, y] of points(shape.shapePath))
                verify(y === 0 || Math.abs(y - 40) < 1e-9, x + "," + y);
            shape.bandFill = 0.5;
            verify(shape.shapePath.indexOf("L 540 24 ") >= 0, "halfway: " + shape.shapePath);
            shape.bandFill = 0;
            compare(shape.shapePath, rest);
        }
    }
}
