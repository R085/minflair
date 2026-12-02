// The overview's place numbers stay where the canvas shows (config/quickshell/Modules/Toile/
// overview_badge.js). Run: node --test tests/toile/
import { test } from "node:test";
import assert from "node:assert/strict";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { loadQmlJs } from "./load_qmljs.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const B = loadQmlJs(join(root, "config/quickshell/Modules/Toile/overview_badge.js"));
const xy = (p) => (p ? [p.x, p.y] : null);
const hole = { x: 8, y: 40, w: 1264, h: 672 };   // a 1280 x 720 screen, the convex frame

test("at_the_corner_of_the_place_when_it_shows", () => {
    assert.deepEqual(xy(B.place({ x: 100, y: 200, w: 400, h: 220 }, 32, 32, 14, hole, [])), [114, 214]);
});

test("never_under_the_frame_bands", () => {
    // Its corner under the top band and the left one: the number comes inside the hole.
    assert.deepEqual(xy(B.place({ x: -50, y: 0, w: 400, h: 300 }, 32, 32, 14, hole, [])), [22, 54]);
    // Under the right and bottom bands too.
    const p = B.place({ x: 1250, y: 690, w: 400, h: 300 }, 32, 32, 14, hole, []);
    assert.equal(p, null, "too little of it shows for a number");
    const q = B.place({ x: 1200, y: 600, w: 400, h: 300 }, 32, 32, 14, hole, []);
    assert.ok(q.x + 32 <= 8 + 1264 - 14 && q.y + 32 <= 40 + 672 - 14, JSON.stringify(q));
});

test("clear_of_the_minimap_the_capsule_and_panels", () => {
    // The capsule hanging under the top band (a notification in it): the number goes under it.
    const capsule = { x: 468, y: 0, w: 344, h: 76 };
    assert.deepEqual(xy(B.place({ x: 450, y: 30, w: 400, h: 300 }, 32, 32, 14, hole, [capsule])), [464, 90]);
    // A panel open over the place's corner: the number moves right of it, still in the place.
    const panel = { x: 0, y: 48, w: 480, h: 500 };
    assert.deepEqual(xy(B.place({ x: 300, y: 100, w: 600, h: 300 }, 32, 32, 14, hole, [panel])), [494, 114]);
    // The place's corner under the minimap, nothing of the place left around it: no number.
    const minimap = { x: 984, y: 532, w: 288, h: 180 };
    assert.equal(B.place({ x: 990, y: 540, w: 270, h: 160 }, 32, 32, 14, hole, [minimap]), null);
    // Covered whole by a panel: no number.
    assert.equal(B.place({ x: 20, y: 60, w: 300, h: 200 }, 32, 32, 14, hole, [panel]), null);
});

test("nothing_to_place", () => {
    assert.equal(B.place(null, 32, 32, 14, hole, []), null);
    assert.equal(B.place({ x: 0, y: 0, w: 10, h: 10 }, 0, 32, 14, hole, []), null);
    assert.deepEqual(xy(B.place({ x: 100, y: 100, w: 300, h: 300 }, 32, 32, 14, null, [null])), [114, 114], "no frame: the screen");
});
