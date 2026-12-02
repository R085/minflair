import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Settings.Components

AppContainer {
    id: root

    property var availableCursors: []

    Process {
        id: fetchCursorsProc

        command: ["sh", "-c", "find /usr/share/icons ~/.local/share/icons ~/.icons -type d -name 'cursors' 2>/dev/null | awk -F'/' '{print $(NF-1)}' | sort -u"]
        Component.onCompleted: running = true

        stdout: SplitParser {
            onRead: (data) => {
                if (data) {
                    let lines = data.split('\n').map((x) => {
                        return x.trim();
                    }).filter((x) => {
                        return x !== "";
                    });
                    let arr = root.availableCursors.slice();
                    let changed = false;
                    lines.forEach((l) => {
                        if (arr.indexOf(l) === -1) {
                            arr.push(l);
                            changed = true;
                        }
                    });
                    if (arr.indexOf(SettingsService.cursorTheme) === -1 && SettingsService.cursorTheme) {
                        arr.unshift(SettingsService.cursorTheme);
                        changed = true;
                    }
                    if (changed)
                        root.availableCursors = arr;

                }
            }
        }

    }

    AppGroup {
        title: Constants.pick("Pointeur", "Pointer")
        icon: "cursor"

        SettingSpinBox {
            label: Constants.pick("Sensibilité du pointeur", "Pointer sensitivity")
            description: Constants.pick("De -1 (lent) à 1 (rapide)", "From -1 (slow) to 1 (fast)")
            from: -1
            to: 1
            stepSize: 0.05
            value: HyprlandService.mouseSensitivity
            defaultValue: 0
            decimals: 2
            onMoved: (val) => {
                HyprlandService.mouseSensitivity = Number(val.toFixed(2));
            }
        }

        SettingSegmented {
            label: Constants.pick("Accélération", "Acceleration")
            description: Constants.pick("Linéaire\u00a0: sans accélération, 1:1", "Flat: no acceleration, 1:1")
            model: [{
                "text": Constants.pick("Linéaire (1:1)", "Flat (1:1)"),
                "value": "flat"
            }, {
                "text": Constants.pick("Adaptative", "Adaptive"),
                "value": "adaptive"
            }]
            currentValue: HyprlandService.mouseAccelProfile === "flat" ? "flat" : "adaptive"
            onActivated: (val) => {
                HyprlandService.mouseAccelProfile = val;
            }
        }

        SettingToggle {
            label: Constants.pick("Souris pour gaucher", "Left-handed mouse")
            description: Constants.pick("Inverser les boutons gauche et droit", "Swap left and right buttons")
            bindTarget: HyprlandService
            bindProperty: "mouseLeftHanded"
        }

    }

    AppGroup {
        title: Constants.pick("Défilement", "Scrolling")
        icon: "reload"

        SettingToggle {
            label: Constants.pick("Défilement naturel", "Natural scrolling")
            description: Constants.pick("Inverser le sens de la molette", "Invert the wheel")
            bindTarget: HyprlandService
            bindProperty: "mouseNaturalScroll"
        }

        SettingSpinBox {
            label: Constants.pick("Vitesse de défilement", "Scroll speed")
            description: Constants.pick("Multiplie la vitesse de la molette", "Wheel speed multiplier")
            from: 0.2
            to: 3
            stepSize: 0.1
            defaultValue: 1
            suffix: "x"
            decimals: 1
            value: HyprlandService.mouseScrollFactor
            onMoved: (val) => {
                HyprlandService.mouseScrollFactor = Number(val.toFixed(1));
            }
        }

    }

    AppGroup {
        title: Constants.pick("Curseur et focus", "Cursor & focus")
        icon: "cursor"

        ThemedSelect {
            id: cursorSelect

            function updateSelection() {
                for (let i = 0; i < root.availableCursors.length; i++) {
                    if (root.availableCursors[i] === SettingsService.cursorTheme) {
                        cursorSelect.currentIndex = i;
                        return ;
                    }
                }
            }

            label: Constants.pick("Thème du curseur", "Cursor theme")
            description: Constants.pick("Pour tout le système", "System-wide")
            comboWidth: 260
            searchable: true
            model: root.availableCursors
            Component.onCompleted: updateSelection()
            onModelChanged: updateSelection()
            onActivated: (index) => {
                let newTheme = model[index];
                if (SettingsService.cursorTheme !== newTheme)
                    SettingsService.cursorTheme = newTheme;

            }

            Connections {
                function onCursorThemeChanged() {
                    cursorSelect.updateSelection();
                }

                target: SettingsService
            }

        }

        SettingSegmented {
            label: Constants.pick("Taille du curseur", "Cursor size")
            description: Constants.pick("En pixels", "In pixels")
            model: [{
                "text": "24",
                "value": 24
            }, {
                "text": "32",
                "value": 32
            }, {
                "text": "48",
                "value": 48
            }, {
                "text": "64",
                "value": 64
            }]
            currentValue: SettingsService.cursorSize
            onActivated: (value) => {
                SettingsService.cursorSize = value;
            }
        }

        SettingSpinBox {
            label: Constants.pick("Masquer le curseur après", "Hide cursor after")
            description: Constants.pick("Secondes d'inactivité (0\u00a0: jamais)", "Idle seconds (0: never)")
            from: 0
            to: 60
            stepSize: 1
            decimals: 0
            allowOff: true
            offText: Constants.pick("Jamais", "Never")
            suffix: "s"
            value: HyprlandService.cursorInactiveTimeout
            defaultValue: 5
            onMoved: (val) => {
                HyprlandService.cursorInactiveTimeout = Math.round(val);
            }
        }

        SettingSegmented {
            label: Constants.pick("Focus des fenêtres", "Window focus")
            description: Constants.pick("Suit le pointeur ou au clic", "Follows the pointer or on click")
            model: [{
                "text": Constants.pick("Suit le pointeur", "Follow mouse"),
                "value": 1
            }, {
                "text": Constants.pick("Au clic", "Click to focus"),
                "value": 0
            }]
            currentValue: HyprlandService.mouseFollowMouse
            onActivated: (val) => {
                HyprlandService.mouseFollowMouse = val;
            }
        }

        SettingToggle {
            label: Constants.pick("Ne pas déplacer le curseur", "No cursor warping")
            description: Constants.pick("Pas de saut au centre d'une fenêtre qui s'ouvre", "No jump to a new window's center")
            bindTarget: HyprlandService
            bindProperty: "cursorNoWarps"
        }

    }

    AppGroup {
        title: Constants.pick("Pavé tactile", "Touchpad")
        icon: "touchpad"

        SettingToggle {
            label: Constants.pick("Toucher pour cliquer", "Tap to click")
            description: Constants.pick("Un doigt touche, un clic", "One-finger tap clicks")
            bindTarget: HyprlandService
            bindProperty: "touchpadTapToClick"
        }

        SettingToggle {
            label: Constants.pick("Défilement naturel du pavé", "Touchpad natural scroll")
            description: Constants.pick("Le contenu suit les doigts", "Content follows the fingers")
            bindTarget: HyprlandService
            bindProperty: "touchpadNaturalScroll"
        }

        SettingToggle {
            label: Constants.pick("Couper pendant la frappe", "Disable while typing")
            description: Constants.pick("Évite les clics involontaires", "Avoids accidental clicks")
            bindTarget: HyprlandService
            bindProperty: "touchpadDisableWhileTyping"
        }

    }

}
