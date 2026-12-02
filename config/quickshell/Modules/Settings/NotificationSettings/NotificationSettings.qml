import QtQuick
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Settings.Components

// Settings > Notifications: how a bubble shows its time left (SettingsService.notifProgressStyle,
// saved with the other preferences in ~/.cache/quickshell/settings_prefs.json). Texts in the OS's
// language.
AppContainer {
    id: root

    readonly property string lang: FileSearchService.lang

    function tr(fr, en) {
        return root.lang === "fr" ? fr : en;
    }

    AppGroup {
        title: root.tr("Bulles", "Bubbles")
        icon: "bell"

        SettingSegmented {
            objectName: "notifProgressStyle"
            label: root.tr("Temps restant", "Time left")
            description: root.tr("Barre continue, ou tirets (moins de rendus)", "Continuous bar, or dashes (fewer redraws)")
            model: [{
                "text": root.tr("Barre", "Bar"),
                "value": "bar"
            }, {
                "text": root.tr("Tirets", "Dashes"),
                "value": "dashes"
            }]
            currentValue: SettingsService.notifProgressStyle === "dashes" ? "dashes" : "bar"
            onActivated: (value) => {
                SettingsService.notifProgressStyle = value === "dashes" ? "dashes" : "bar";
            }
        }

    }

}
