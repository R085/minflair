import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.Core
import qs.Core.Components
import qs.Core.Services

QuickSettingsTile {
    id: root

    isActive: DisplayProfileService.caffeineActive
    icon: !isActive ? "coffee" : "coffee-filled"
    label: Constants.pick("Anti-veille", "Caffeine")
    subtitle: isActive ? Constants.pick("Écran allumé", "Screen on") : Constants.pick("Désactivé", "Off")
    onMenuClicked: clicked()
    onClicked: {
        DisplayProfileService.caffeineActive = !DisplayProfileService.caffeineActive;
    }
}
