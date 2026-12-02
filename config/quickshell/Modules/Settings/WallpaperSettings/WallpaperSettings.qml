import "Components"
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Settings.Components

AppContainer {
    id: wallpaperRoot

    AppGroup {
        title: Constants.pick("Cadrage", "Framing")
        icon: "picture-spark"
        showDividers: false

        WallpaperCropPreview {
            Layout.fillWidth: true
        }

        SettingSegmented {
            label: Constants.pick("Mise à l'échelle", "Scaling")
            description: Constants.pick("Selon le format de l'écran", "Across aspect ratios")
            model: [{
                "text": Constants.pick("Rogner", "Crop"),
                "value": "crop"
            }, {
                "text": Constants.pick("Ajuster", "Fit"),
                "value": "fit"
            }, {
                "text": Constants.pick("Étirer", "Stretch"),
                "value": "stretch"
            }]
            currentValue: HyprlandService.wpResizeMode
            onActivated: (val) => {
                HyprlandService.wpResizeMode = val;
            }
        }

    }

    AppGroup {
        title: Constants.pick("Diaporama et transitions", "Shuffle & transitions")
        icon: "sparkles"

        SettingToggle {
            label: Constants.pick("Changer de fond automatiquement", "Shuffle wallpapers")
            bindTarget: HyprlandService
            bindProperty: "wpAutoShuffle"
        }

        SettingSpinBox {
            enabled: HyprlandService.wpAutoShuffle
            opacity: enabled ? 1 : 0.5
            label: Constants.pick("Intervalle", "Interval")
            from: 1
            to: 60
            stepSize: 1
            value: HyprlandService.wpShuffleInterval
            suffix: Constants.pick("\u00a0min", " min")
            decimals: 0
            onMoved: (val) => {
                HyprlandService.wpShuffleInterval = Math.round(val);
            }
        }

        ThemedSelect {
            label: "Transition"
            model: ["none", "grow", "fade", "wipe", "wave", "random"]
            textMap: ({
                "none": Constants.pick("Aucune", "None"),
                "grow": Constants.pick("Agrandissement", "Grow"),
                "fade": Constants.pick("Fondu", "Fade"),
                "wipe": Constants.pick("Balayage", "Wipe"),
                "wave": Constants.pick("Vague", "Wave"),
                "random": Constants.pick("Au hasard", "Random")
            })
            currentIndex: {
                if (!HyprlandService.wpEnableTransitions)
                    return 0;

                let idx = model.indexOf(HyprlandService.wpTransitionType);
                return idx !== -1 ? idx : 1;
            }
            onActivated: (index) => {
                let val = model[index];
                if (val === "none") {
                    HyprlandService.wpEnableTransitions = false;
                } else {
                    HyprlandService.wpEnableTransitions = true;
                    HyprlandService.wpTransitionType = val;
                }
            }
        }

        ThemedSelect {
            label: Constants.pick("Origine de la transition", "Transition origin")
            model: ["top-left", "top", "top-right", "left", "center", "right", "bottom-left", "bottom", "bottom-right"]
            textMap: ({
                "top-left": Constants.pick("En haut à gauche", "Top left"),
                "top": Constants.pick("En haut", "Top"),
                "top-right": Constants.pick("En haut à droite", "Top right"),
                "left": Constants.pick("À gauche", "Left"),
                "center": Constants.pick("Au centre", "Center"),
                "right": Constants.pick("À droite", "Right"),
                "bottom-left": Constants.pick("En bas à gauche", "Bottom left"),
                "bottom": Constants.pick("En bas", "Bottom"),
                "bottom-right": Constants.pick("En bas à droite", "Bottom right")
            })
            currentIndex: {
                let idx = model.indexOf(HyprlandService.wpTransitionPos);
                return idx !== -1 ? idx : 4;
            }
            onActivated: (index) => {
                HyprlandService.wpTransitionPos = model[index];
            }
            enabled: HyprlandService.wpEnableTransitions && HyprlandService.wpTransitionType !== "random"
            opacity: enabled ? 1 : 0.5

            Behavior on opacity {
                NumberAnimation {
                    duration: Constants.animFast
                }

            }

        }

        ColumnLayout {
            spacing: Constants.sizeLg
            Layout.fillWidth: true
            enabled: HyprlandService.wpEnableTransitions
            opacity: enabled ? 1 : 0.5

            SettingSegmented {
                label: Constants.pick("Vitesse", "Speed")
                model: [{
                    "text": Constants.pick("Lente", "Slow"),
                    "value": 60
                }, {
                    "text": Constants.pick("Normale", "Normal"),
                    "value": 120
                }, {
                    "text": Constants.pick("Rapide", "Fast"),
                    "value": 180
                }, {
                    "text": "Ultra",
                    "value": 240
                }]
                currentValue: HyprlandService.wpTransitionStep
                onActivated: (val) => {
                    HyprlandService.wpTransitionStep = val;
                }
            }

            Divider {
            }

            SettingSegmented {
                label: Constants.pick("Images par seconde", "Frame rate")
                model: [{
                    "text": "30",
                    "value": 30
                }, {
                    "text": "60",
                    "value": 60
                }, {
                    "text": "120",
                    "value": 120
                }, {
                    "text": "144",
                    "value": 144
                }]
                currentValue: HyprlandService.wpTransitionFps
                onActivated: (val) => {
                    HyprlandService.wpTransitionFps = val;
                }
            }

            Divider {
                visible: HyprlandService.wpTransitionType === "wipe" || HyprlandService.wpTransitionType === "wave"
            }

            ThemedSlider {
                label: "Angle"
                from: 0
                to: 360
                stepSize: 10
                value: HyprlandService.wpTransitionAngle
                suffix: "°"
                decimals: 0
                visible: HyprlandService.wpTransitionType === "wipe" || HyprlandService.wpTransitionType === "wave"
                onMoved: (val) => {
                    HyprlandService.wpTransitionAngle = Math.round(val);
                }
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: Constants.animFast
                }

            }

        }

    }

}
