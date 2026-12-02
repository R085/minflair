import QtQuick
import qs.Core

// Launcher quick commands: applications shipped with Minflair that are opened
// through AppState instead of their .desktop entry. They are rendered as plain
// text rows (no icon) and matched by name and keywords.
QtObject {
    id: root

    readonly property var items: [{
        "name": Constants.pick("Réglages", "Settings"),
        "subtitle": "Minflair",
        "widgetId": "minflair_settings",
        "keywords": ["config", "configuration", "settings", "réglages", "paramètres", "ajustes", "configuracion", "preferences"]
    }, {
        "name": Constants.pick("Raccourcis", "Keybinds"),
        "subtitle": "Minflair",
        "widgetId": "minflair_keybinds",
        "keywords": ["keybinds", "keybindings", "shortcuts", "raccourcis", "clavier", "atajos", "teclas"]
    }, {
        "name": Constants.pick("Paquets", "Package manager"),
        "subtitle": "Minflair",
        "widgetId": "packagemanager",
        "keywords": ["package", "packages", "paquets", "logiciels", "paquetes", "pacman", "yay", "install", "installer", "instalar"]
    }, {
        "name": "Pomodoro",
        "subtitle": "Minflair",
        "widgetId": "pomodoro",
        "keywords": ["pomodoro", "timer", "minuteur", "temporizador", "focus", "enfoque"]
    }]
}
