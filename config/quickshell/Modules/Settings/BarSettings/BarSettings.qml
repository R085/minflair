import QtQuick
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Core.Utils
import qs.Modules.Settings.Components

AppContainer {
    id: barSettingsRoot

    AppGroup {
        title: Constants.pick("Style de barre", "Bar style")
        icon: "bar"

        SettingSegmented {
            label: "Style"
            description: Constants.pick("Convex ou Island", "Convex or Island")
            model: [{
                "text": "Convex",
                "value": "convex"
            }, {
                "text": "Island",
                "value": "island"
            }]
            currentValue: SettingsService.barStyle
            onActivated: (value) => {
                SettingsService.barStyle = value;
            }
        }

    }

    // ISLAND MODE WIDGETS
    AppGroup {
        title: Constants.pick("Widgets de la barre Island", "Island bar widgets")
        icon: "widgets"
        visible: SettingsService.barIslandMode

        SettingToggle {
            label: Constants.pick("Île unique", "Single island")
            description: Constants.pick("Seulement la pilule centrale", "Center pill only")
            bindTarget: SettingsService
            bindProperty: "islandSinglePill"
        }

        SettingSegmented {
            label: Constants.pick("Île ronde de droite", "Right round island")
            description: Constants.pick("Pochette ou réglages rapides", "Cover art or quick settings")
            visible: !SettingsService.islandSinglePill
            model: [{
                "text": "Auto",
                "value": "auto"
            }, {
                "text": Constants.pick("Musique", "Music"),
                "value": "music"
            }, {
                "text": Constants.pick("Réglages rapides", "Quick settings"),
                "value": "control_center"
            }]
            currentValue: SettingsService.islandRightMode
            onActivated: (value) => {
                SettingsService.islandRightMode = value;
            }
        }

        SettingToggle {
            label: Constants.pick("Afficher les espaces", "Show workspaces")
            description: Constants.pick("Indicateurs dans l'île de gauche", "Indicators in the left island")
            visible: !SettingsService.islandSinglePill
            bindTarget: SettingsService
            bindProperty: "islandShowWorkspaces"
        }

        SettingToggle {
            label: Constants.pick("Afficher la zone de notification", "Show system tray")
            description: Constants.pick("Icônes dans l'île de droite", "Icons in the right island")
            visible: !SettingsService.islandSinglePill
            bindTarget: SettingsService
            bindProperty: "islandShowTray"
        }

    }

    AppGroup {
        title: Constants.pick("Horloge", "Clock")
        icon: "clock"

        SettingToggle {
            label: Constants.pick("Format 24\u00a0h", "24-hour time")
            description: Constants.pick("Sinon 12\u00a0h AM/PM", "Otherwise 12-hour AM/PM")
            bindTarget: SettingsService
            bindProperty: "clock24h"
        }

        SettingToggle {
            label: Constants.pick("Afficher les secondes", "Show seconds")
            description: Constants.pick("Sur l'horloge principale", "On the main clock")
            bindTarget: SettingsService
            bindProperty: "clockSeconds"
        }

        SettingToggle {
            label: Constants.pick("Afficher la date", "Show date")
            description: Constants.pick("À côté de l'horloge", "Next to the clock")
            bindTarget: SettingsService
            bindProperty: "clockShowDate"
        }

    }

    AppGroup {
        title: Constants.pick("Espaces de travail", "Workspaces")
        icon: "slider"

        SettingSpinBox {
            label: Constants.pick("Nombre d'espaces", "Number of workspaces")
            description: Constants.pick("Affichés dans la barre", "Shown on the bar")
            value: SettingsService.numberOfWorkspaces
            from: 1
            to: 20
            stepSize: 1
            decimals: 0
            suffix: ""
            onMoved: (val) => {
                SettingsService.numberOfWorkspaces = val;
            }
        }

    }

}
