.pragma library
// AppState's slot rule, its pure half (Core/Services/AppState.qml: getSlot, openWidgetInternal;
// tests/toile/widget_slots.test.mjs): which widgets stay open when another one opens.
//
// - A focus widget (the bottom drawer's: launcher, clipboard...) closes the other focus widgets
//   and keeps the bar's.
// - A bar widget closes the widgets of its slot (convex: "left" the start menu, "center" the
//   capsule's panels, "right" the right sidebar; island: one "center" for all) and keeps the focus
//   widgets.
// - The capsule's mini launcher (CAPSULE, its row with the keyboard) is the capsule panels' slot,
//   and folds whenever ANY other widget opens: it holds the shell's keyboard, which the widget
//   opened next must get (or give back to the windows).
//
// Top-level declarations are `var` and `function` only (tests/toile/load_qmljs.mjs).

var CAPSULE = "capsule";
var FOCUS_WIDGETS = ["launcher", "clipboard", "wallpaper", "screenshot", "powerMenu"];
var CENTER_SLOT = ["music", "calendar", "systemUsage", CAPSULE];

function isFocus(id) {
    return FOCUS_WIDGETS.indexOf(id) !== -1;
}

// The slot of a widget in a bar style ("convex", "island"...): "focus", "left", "center", "right",
// or the widget's own id (a slot of its own).
function slotOf(id, barStyle) {
    if (isFocus(id))
        return "focus";
    if (barStyle === "island")
        return "center";
    if (id === "dashboard")
        return "left";
    if (CENTER_SLOT.indexOf(id) !== -1)
        return "center";
    if (id === "controlCenter" || id === "notificationsCenter" || (typeof id === "string" && id.indexOf("systemTray_") === 0))
        return "right";
    return id;
}

// The widgets open once `id` opens, from `list` (those open now): a new array, `id` last.
function nextOpen(list, id, barStyle) {
    var src = Array.isArray(list) ? list : [];
    var focus = slotOf(id, barStyle) === "focus";
    var slot = slotOf(id, barStyle);
    var next = [];
    for (var i = 0; i < src.length; i++) {
        var item = src[i];
        if (item === CAPSULE && id !== CAPSULE)
            continue;
        if (focus ? isFocus(item) : slotOf(item, barStyle) === slot)
            continue;
        next.push(item);
    }
    if (next.indexOf(id) === -1)
        next.push(id);
    return next;
}

// The widgets open once a window of its own (settings, shortcuts...) opens: the same, the
// capsule's row folded.
function withoutCapsule(list) {
    var src = Array.isArray(list) ? list : [];
    var next = [];
    for (var i = 0; i < src.length; i++) {
        if (src[i] !== CAPSULE)
            next.push(src[i]);
    }
    return next;
}
