.pragma library
// Where the overview draws a place's number (OverviewPlacesView, retours-6 MD): at the place's
// top-left corner, inside its outline, but always in the part of the screen the canvas shows: never
// under the frame's bands (`safe`: the frame's hole), never under what the HUD draws over the
// canvas (`avoid`: the capsule, the minimap, an open panel). The numbers are in a layer above the
// windows and above the HUD's: without this, a place under the band would paint its number on it.
//
// Pure (tests/toile/overview_badge.test.mjs). Rects are {x, y, w, h}, in the screen's pixels.
// Top-level declarations are `var` and `function` only (tests/toile/load_qmljs.mjs).

function _meet(a, b) {
    var x = Math.max(a.x, b.x);
    var y = Math.max(a.y, b.y);
    var r = Math.min(a.x + a.w, b.x + b.w);
    var d = Math.min(a.y + a.h, b.y + b.h);
    return (r > x && d > y) ? { x: x, y: y, w: r - x, h: d - y } : null;
}

function _hitsAny(b, avoid, gap) {
    for (var i = 0; i < avoid.length; i++) {
        var r = avoid[i];
        if (!r)
            continue;
        if (_meet(b, { x: r.x - gap, y: r.y - gap, w: r.w + 2 * gap, h: r.h + 2 * gap }))
            return r;
    }
    return null;
}

// The badge's top-left corner on the screen, or null when the place shows no room for it.
// place: the place's outline on the screen; w, h: the badge's size; inset: its distance from the
// outline's corner and from the edges of what shows; safe: the frame's hole (null: the screen);
// avoid: rects it must keep clear of, by `inset` (nulls ignored).
function place(placeRect, w, h, inset, safe, avoid) {
    if (!placeRect || w <= 0 || h <= 0)
        return null;
    var shown = safe ? _meet(placeRect, safe) : placeRect;
    if (!shown || shown.w < w + 2 * inset || shown.h < h + 2 * inset)
        return null;
    var minX = shown.x + inset;
    var minY = shown.y + inset;
    var maxX = shown.x + shown.w - inset - w;
    var maxY = shown.y + shown.h - inset - h;
    var b = { x: Math.min(maxX, Math.max(minX, placeRect.x + inset)), y: Math.min(maxY, Math.max(minY, placeRect.y + inset)), w: w, h: h };
    var list = avoid || [];
    // Clear of each thing in the way: moved down under it, else right of it, else up over it,
    // else left of it, staying inside what shows; no room at all: no badge.
    for (var tries = 0; tries < 4; tries++) {
        var r = _hitsAny(b, list, inset);
        if (!r)
            return { x: b.x, y: b.y };
        var options = [
            { x: b.x, y: r.y + r.h + inset },
            { x: r.x + r.w + inset, y: b.y },
            { x: b.x, y: r.y - inset - h },
            { x: r.x - inset - w, y: b.y }
        ];
        var moved = false;
        for (var i = 0; i < options.length; i++) {
            var o = options[i];
            if (o.x < minX || o.x > maxX || o.y < minY || o.y > maxY)
                continue;
            var c = { x: o.x, y: o.y, w: w, h: h };
            if (!_hitsAny(c, list, inset)) {
                b = c;
                moved = true;
                break;
            }
        }
        if (!moved)
            return null;
    }
    return _hitsAny(b, list, inset) ? null : { x: b.x, y: b.y };
}
