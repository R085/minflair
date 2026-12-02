import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Core.Services

QuickSettingsTile {
    id: root

    isActive: DisplayProfileService.gameModeActive
    icon: isActive ? "gamepad-filled" : "gamepad"
    label: Constants.pick("Mode jeu", "Game mode")
    // DisplayProfileService.gameModeSubtitle's states, in the HUD's language (the service cannot
    // read Constants: Constants reads it).
    subtitle: !DisplayProfileService.gameModeActive ? Constants.pick("Désactivé", "Off") : (DisplayProfileService.gameModeDaemonDetected ? Constants.pick("En jeu (gamemoded)", "Playing (gamemoded)") : Constants.pick("Perf. max.", "Max performance"))
    onMenuClicked: clicked()
    onClicked: {
        DisplayProfileService.autoActivatedByDaemon = false;
        DisplayProfileService.gameModeActive = !DisplayProfileService.gameModeActive;
    }
}
