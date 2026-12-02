import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Settings.Components

AppContainer {
    id: root

    AppGroup {
        title: "Animations"
        icon: "sparkles"

        SettingSpinBox {
            label: Constants.pick("Vitesse des animations", "Animation speed")
            description: Constants.pick("Transitions et fondus", "Transitions and fades")
            from: 0
            to: 2
            stepSize: 0.1
            value: HyprlandService.enableAnimations ? HyprlandService.animationSpeedFactor : 0
            suffix: "x"
            decimals: 1
            allowOff: true
            offText: Constants.pick("Désactivé", "Off")
            onMoved: (val) => {
                if (val <= 0.001) {
                    HyprlandService.enableAnimations = false;
                } else {
                    if (!HyprlandService.enableAnimations)
                        HyprlandService.enableAnimations = true;

                    HyprlandService.animationSpeedFactor = Number(val.toFixed(1));
                }
            }
        }

    }

    AppGroup {
        title: Constants.pick("Effets du compositeur", "Compositor effects")
        icon: "hyprland"

        SettingSpinBox {
            label: Constants.pick("Opacité", "Opacity")
            description: Constants.pick("Fenêtres et shell", "Windows and shell")
            from: 50
            to: 100
            stepSize: 5
            value: HyprlandService.hyprActiveOpacity
            defaultValue: 100
            suffix: Constants.pick("\u00a0%", "%")
            onMoved: (val) => {
                let intVal = Math.round(val);
                HyprlandService.hyprActiveOpacity = intVal;
                HyprlandService.hyprInactiveOpacity = intVal;
                HyprlandService.applyHyprlandSettings();
                Theme.bgOpacity = intVal / 100;
                Theme.saveScheme();
            }
        }

        SettingToggle {
            label: Constants.pick("Flou des fenêtres et panneaux", "Window & panel blur")
            description: Constants.pick("Coûteux sur GPU intégré", "Costly on integrated GPUs")
            bindTarget: HyprlandService
            bindProperty: "hyprBlur"
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeMd
            enabled: HyprlandService.hyprBlur
            opacity: enabled ? 1 : 0.5

            SettingSpinBox {
                label: Constants.pick("Taille du flou", "Blur size")
                from: 1
                to: 15
                stepSize: 1
                value: HyprlandService.hyprBlurSize
                defaultValue: 6
                onMoved: (val) => {
                    HyprlandService.hyprBlurSize = Math.round(val);
                }
            }

            SettingSpinBox {
                label: Constants.pick("Passes du flou", "Blur passes")
                from: 1
                to: 10
                stepSize: 1
                value: HyprlandService.hyprBlurPasses
                defaultValue: 4
                onMoved: (val) => {
                    HyprlandService.hyprBlurPasses = Math.round(val);
                }
            }

        }

        SettingToggle {
            label: Constants.pick("Ombres des fenêtres et du shell", "Window & shell shadows")
            bindTarget: HyprlandService
            bindProperty: "hyprShadow"
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeMd
            enabled: HyprlandService.hyprShadow
            opacity: enabled ? 1 : 0.5

            SettingSpinBox {
                label: Constants.pick("Portée des ombres", "Shadow range")
                from: 1
                to: 60
                stepSize: 1
                value: HyprlandService.hyprShadowRange
                defaultValue: 20
                suffix: Constants.pick("\u00a0px", "px")
                onMoved: (val) => {
                    HyprlandService.hyprShadowRange = Math.round(val);
                }
            }

            SettingSpinBox {
                label: Constants.pick("Intensité des ombres", "Shadow power")
                from: 1
                to: 4
                stepSize: 1
                value: HyprlandService.hyprShadowRenderPower
                defaultValue: 2
                onMoved: (val) => {
                    HyprlandService.hyprShadowRenderPower = Math.round(val);
                }
            }

        }

    }

}
