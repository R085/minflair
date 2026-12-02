pragma Singleton
import QtQuick

// The popups open now in the HUD's windows (a select's list), each with the window it is drawn in
// and its rect in that window (logical pixels). A popup can spill past its panel (the control
// centre's last select opens below the panel's edge): the split HUD's layer adds these rects to
// its input region (ConvexDesktop), or a click on an option would land on the outside catcher
// and close the panel. Reads no other singleton (tests/test_singleton_cycles.py).
QtObject {
    id: popups

    // [{owner, window, x, y, w, h}], at most one per owner.
    property var entries: []

    // `owner` (the item the popup belongs to) shows its popup at `rect` ({x, y, w, h}) in `window`.
    function show(owner, window, rect) {
        const kept = popups.entries.filter((e) => e.owner !== owner);
        if (owner && window && rect && rect.w > 0 && rect.h > 0)
            kept.push({
                "owner": owner,
                "window": window,
                "x": rect.x,
                "y": rect.y,
                "w": rect.w,
                "h": rect.h
            });

        popups.entries = kept;
    }

    function hide(owner) {
        if (popups.entries.some((e) => e.owner === owner))
            popups.entries = popups.entries.filter((e) => e.owner !== owner);

    }

    // The union of the rects open in `window`, or null.
    function unionIn(window) {
        let u = null;
        for (const e of popups.entries) {
            if (e.window !== window)
                continue;

            if (!u) {
                u = {
                    "x": e.x,
                    "y": e.y,
                    "w": e.w,
                    "h": e.h
                };
            } else {
                const x = Math.min(u.x, e.x), y = Math.min(u.y, e.y);
                u = {
                    "x": x,
                    "y": y,
                    "w": Math.max(u.x + u.w, e.x + e.w) - x,
                    "h": Math.max(u.y + u.h, e.y + e.h) - y
                };
            }
        }
        return u;
    }
}
