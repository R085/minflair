.pragma library
// The capsule's mini launcher, its pure half (Modules/Bar/Styles/Convex/CapsuleLauncher.qml,
// ConvexCenter.qml; tests/toile/capsule_launcher.test.mjs): the row of Minflair's widgets the top
// centre capsule unfolds into, their texts in the OS's language (Core/Utils/lang.js), the
// keyboard's way along the row, and what a choice opens.
//
// The widgets are those that open on their own (an AppState widget id or a standalone window),
// in Minflair's order: the capsule's own panels first (they morph out of the capsule itself), then
// the sidebars, the drawer's, and the windows.
//
// Top-level declarations are `var` and `function` only (tests/toile/load_qmljs.mjs).

// The capsule's own widget id: its socket is quickshell_capsule (WidgetLoader), its AppState slot
// is the capsule panels' ("center"), so that opening one of them folds the row and the other way
// round.
var WIDGET_ID = "capsule";

// kind: "center" a panel of the capsule, "side" a sidebar, "drawer" the bottom drawer's (it takes
// the keyboard), "window" a window of its own.
var ITEMS = [
    { id: "calendar", icon: "calendar", kind: "center", fr: "Ouvrir l'agenda", en: "Open calendar" },
    { id: "music", icon: "music", kind: "center", fr: "Contrôler la musique", en: "Control the music" },
    { id: "systemUsage", icon: "cpu", kind: "center", fr: "Voir l'état du système", en: "View system usage" },
    { id: "notificationsCenter", icon: "bell", kind: "side", fr: "Voir les notifications", en: "View notifications" },
    { id: "controlCenter", icon: "slider", kind: "side", fr: "Ouvrir les réglages rapides", en: "Open quick settings" },
    { id: "clipboard", icon: "clipboard", kind: "drawer", fr: "Ouvrir le presse-papiers", en: "Open the clipboard" },
    { id: "wallpaper", icon: "picture", kind: "drawer", fr: "Changer le fond d'écran", en: "Change the wallpaper" },
    { id: "screenshot", icon: "capture", kind: "drawer", fr: "Capturer l'écran", en: "Capture the screen" },
    { id: "pomodoro", icon: "alarm", kind: "window", fr: "Lancer un minuteur", en: "Start a timer" },
    { id: "minflair_keybinds", icon: "keyboard", kind: "window", fr: "Voir les raccourcis", en: "View shortcuts" },
    { id: "minflair_settings", icon: "tune", kind: "window", fr: "Ouvrir les réglages", en: "Open settings" }
];

// The row in `lang` ("fr" or "en"): [{id, icon, kind, label}].
function items(lang) {
    var out = [];
    for (var i = 0; i < ITEMS.length; i++) {
        var it = ITEMS[i];
        out.push({ id: it.id, icon: it.icon, kind: it.kind, label: lang === "fr" ? it.fr : it.en });
    }
    return out;
}

function indexOf(id) {
    for (var i = 0; i < ITEMS.length; i++) {
        if (ITEMS[i].id === id)
            return i;
    }
    return -1;
}

// The texts of the capsule itself in `lang`: its accessible name, and the hint of the bar's click.
function texts(lang) {
    return lang === "fr"
        ? { name: "Lanceur de widgets", open: "Afficher les widgets" }
        : { name: "Widget launcher", open: "Show the widgets" };
}

// The keyboard's way along a row of `count` items from `index`, for a key name ("left", "right",
// "home", "end", "next", "prev"; Tab and SHIFT + Tab are next and prev): wraps at both ends. An
// unknown key, or an index outside the row, gives the row's first item (none: -1).
function step(index, count, key) {
    if (!(count > 0))
        return -1;
    var i = (index >= 0 && index < count) ? Math.floor(index) : -1;
    switch (key) {
    case "right":
    case "next":
        return i < 0 ? 0 : (i + 1) % count;
    case "left":
    case "prev":
        return i < 0 ? count - 1 : (i - 1 + count) % count;
    case "home":
        return 0;
    case "end":
        return count - 1;
    default:
        return i < 0 ? 0 : i;
    }
}

// Opens the widget `id` from the row and folds the row: `app` is AppState (openWidget,
// isWidgetOpen, closeWidget). The widget first, then the row: a widget that takes the keyboard (the
// drawer's) has it before the row lets it go. A capsule panel shares the row's slot, so opening it
// has folded the row already. Returns false for an id that is not in the row (nothing happens).
function launch(app, id) {
    if (!app || indexOf(id) === -1)
        return false;
    app.openWidget(id);
    if (app.isWidgetOpen(WIDGET_ID))
        app.closeWidget(WIDGET_ID);
    return true;
}
