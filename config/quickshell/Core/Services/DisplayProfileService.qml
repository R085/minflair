import QtQuick
import Quickshell
import Quickshell.Io
import qs.Core.Services
pragma Singleton

Item {
    id: displayProfileService

    property bool nightLightActive: false
    property int nightLightTemperature: 4500
    property bool caffeineActive: false
    property bool gameModeActive: false
    property bool gameModeDaemonDetected: false
    property bool autoActivatedByDaemon: false
    property bool _gameModeQueryAgain: false
    property real _watchStartedAt: Date.now()
    property int _watchFailures: 0
    readonly property string gameModeSubtitle: {
        if (!gameModeActive)
            return "Off";

        if (gameModeDaemonDetected)
            return "Playing (gamemoded)";

        return "Max Perf & Scanout";
    }

    function applyNightLight(state) {
        if (state) {
            nightLightProc.command = ["hyprsunset", "-t", displayProfileService.nightLightTemperature.toString()];
            nightLightProc.running = false;
            nightLightProc.running = true;
        } else {
            nightLightProc.running = false;
            pkillSunsetProc.running = false;
            pkillSunsetProc.running = true;
        }
    }

    function applyCaffeine(state) {
        caffeineProc.running = false;
        if (state)
            caffeineProc.running = true;

    }

    function applyGameMode(enable) {
        gameModePwrProc.command = ["python3", Quickshell.shellDir + "/Core/Services/scripts/game_mode.py", enable ? "apply" : "revert"];
        gameModePwrProc.running = false;
        gameModePwrProc.running = true;
        displayProfileService.caffeineActive = enable;
        if (enable) {
            let evalLua = "hl.config({ animations = { enabled = false }, decoration = { rounding = 0, blur = { enabled = false }, shadow = { enabled = false } }, render = { direct_scanout = 1 }, misc = { vrr = 1 } })";
            hyprGameProc.command = ["hyprctl", "eval", evalLua];
            hyprGameProc.running = false;
            hyprGameProc.running = true;
        } else {
            hyprGameProc.command = ["hyprctl", "reload"];
            hyprGameProc.running = false;
            hyprGameProc.running = true;
        }
    }

    Component.onCompleted: {
        if (gameModeActive)
            applyGameMode(true);

    }
    onNightLightActiveChanged: {
        if (SettingsService.settingsLoaded)
            SettingsService.saveSettings();

        applyNightLight(nightLightActive);
    }
    onNightLightTemperatureChanged: {
        if (SettingsService.settingsLoaded)
            SettingsService.saveSettings();

        if (nightLightActive)
            applyNightLight(true);

    }
    onCaffeineActiveChanged: {
        if (SettingsService.settingsLoaded)
            SettingsService.saveSettings();

        applyCaffeine(caffeineActive);
    }
    onGameModeActiveChanged: {
        if (SettingsService.settingsLoaded)
            SettingsService.saveSettings();

        applyGameMode(gameModeActive);
    }

    // GameMode's daemon (gamemoded), watched on the session bus, never polled (perf audit 7): one
    // long dbus-monitor hears the daemon's name come and go and its signals (a game registered or
    // left, its client count), and each asks the client count once. Nothing starts the daemon: the
    // count is read only while the name has an owner. Without the tools or a bus, nothing runs.
    function _gameModeSignal(line) {
        // --profile: "sig <time> <serial> <sender> <destination> <path> <interface> <member>".
        const f = String(line).split("\t");
        if (f[0] !== "sig" || f.length < 8)
            return ;

        if (f[7] !== "NameOwnerChanged" && f[3] === "org.freedesktop.DBus")
            return ;

        displayProfileService._queryGameMode();
    }

    function _queryGameMode() {
        if (gameModeQueryProc.running) {
            displayProfileService._gameModeQueryAgain = true;
            return ;
        }
        gameModeQueryProc.running = true;
    }

    function _applyGameModeDaemon(active) {
        if (active) {
            displayProfileService.gameModeDaemonDetected = true;
            if (!displayProfileService.gameModeActive) {
                displayProfileService.autoActivatedByDaemon = true;
                displayProfileService.gameModeActive = true;
            }
        } else {
            displayProfileService.gameModeDaemonDetected = false;
            if (displayProfileService.gameModeActive && displayProfileService.autoActivatedByDaemon) {
                displayProfileService.autoActivatedByDaemon = false;
                displayProfileService.gameModeActive = false;
            }
        }
    }

    Process {
        id: gameModeWatchProc

        command: ["dbus-monitor", "--session", "--profile", "type=signal,sender=org.freedesktop.DBus,member=NameOwnerChanged,arg0=com.feralinteractive.GameMode", "type=signal,sender=com.feralinteractive.GameMode"]
        running: true
        onStarted: displayProfileService._queryGameMode()
        // Killed or crashed: watched again after a backoff (1 s doubling to 60 s; a watch that
        // lasted a minute starts over at 1 s). Nothing runs in between.
        onExited: {
            const lived = Date.now() - displayProfileService._watchStartedAt;
            displayProfileService._watchFailures = lived > 60000 ? 1 : displayProfileService._watchFailures + 1;
            // No bus or no dbus-monitor: given up after 8 quick ends, never polled.
            if (displayProfileService._watchFailures > 8)
                return ;

            gameModeWatchRetry.interval = Math.min(60000, 1000 * Math.pow(2, displayProfileService._watchFailures - 1));
            gameModeWatchRetry.restart();
        }

        stdout: SplitParser {
            onRead: (data) => {
                displayProfileService._gameModeSignal(data);
            }
        }

    }

    Timer {
        id: gameModeWatchRetry

        repeat: false
        onTriggered: {
            displayProfileService._watchStartedAt = Date.now();
            gameModeWatchProc.running = true;
        }
    }

    // "i <count>" while the daemon runs; nothing (and no daemon started) otherwise: the count is
    // asked of the daemon's unique name (GetNameOwner), which D-Bus never activates, so a daemon
    // gone between the two calls is not started again.
    Process {
        id: gameModeQueryProc

        command: ["sh", "-c", "o=$(busctl --user --auto-start=no call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus GetNameOwner s com.feralinteractive.GameMode 2>/dev/null) || exit 1; set -- $o; u=${2#?}; u=${u%?}; exec busctl --user --auto-start=no get-property $u /com/feralinteractive/GameMode com.feralinteractive.GameMode ClientCount 2>/dev/null"]
        onExited: {
            const m = /^i\s+(\d+)/.exec(String(gameModeCount.text).trim());
            displayProfileService._applyGameModeDaemon(m !== null && parseInt(m[1]) > 0);
            if (displayProfileService._gameModeQueryAgain) {
                displayProfileService._gameModeQueryAgain = false;
                displayProfileService._queryGameMode();
            }
        }

        stdout: StdioCollector {
            id: gameModeCount
        }

    }

    Process {
        id: gameModePwrProc
    }

    Process {
        id: hyprGameProc

        onExited: (code) => {
            if (!displayProfileService.gameModeActive)
                HyprlandService.reloadHyprPrefs();

        }
    }

    Process {
        id: nightLightProc
    }

    Process {
        id: pkillSunsetProc

        command: ["pkill", "hyprsunset"]
    }

    Process {
        id: caffeineProc

        command: ["systemd-inhibit", "--what=idle", "--who=quickshell", "--why=Keep screen active", "--mode=block", "sleep", "infinity"]
    }

}
