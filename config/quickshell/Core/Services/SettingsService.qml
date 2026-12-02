import QtQuick
import Quickshell
import Quickshell.Io
import qs.Core
import "../Utils/start_menu.js" as StartMenu
pragma Singleton

Item {
    id: settingsService

    property bool settingsLoaded: false
    property string packageManagerMode: "install"
    property string aurHelper: "yay"
    property int clipboardMaxItems: 100
    property var enabledKbLayouts: ["us", "latam"]
    property string githubUsername: ""
    property string githubToken: ""
    property string musicPlayer: "none"
    property string musicPlayerCommand: ""
    property var availableBrowsers: []
    property string launcherBrowser: ""
    property bool isSettingsLoading: settingsLoader.running
    property string quoteCategory: "All"
    property string fontFamily: "Geist"
    property real fontScale: 1
    // The terminal font is a setting of its own, because a terminal needs a
    // monospace font while the system font does not have to be one.
    property string kittyFontFamily: "JetbrainsMono NF"
    property real hyprScale: 1
    property bool clock24h: true
    property bool clockSeconds: false
    property bool clockShowDate: true
    property string cursorTheme: "Bibata-Modern-Classic"
    // A literal (Constants.size2Xl), not a binding: Constants reads SettingsService (fontFamily),
    // and a binding back makes the two singletons a cycle (tests/test_singleton_cycles.py).
    property int cursorSize: 24
    property string barStyle: "convex"
    property bool barIslandMode: barStyle === "island"
    property bool barConvexMode: barStyle === "convex"
    property string islandRightMode: "auto"
    property bool islandShowWorkspaces: false
    property bool islandShowTray: false
    property bool islandSinglePill: false
    readonly property int barWidgetHeight: 28
    property int numberOfWorkspaces: 10
    // How a notification's time left shows under it (Settings > Notifications): "bar", the
    // continuous bar (the default), or "dashes", a dash per second going out one by one (fewer
    // redraws). Anything else reads as "bar". Kept in settings_prefs.json with the other
    // preferences: an older installed Minflair that rewrites the file from its own keys drops it,
    // and the bubbles fall back to the bar, the default (harmless; the start menu's lists, which
    // would be lost, have their own file for that reason).
    property string notifProgressStyle: "bar"
    // The start menu's applications ({name, exec, icon, terminal}, start_menu.js): pinned in the
    // user's order, recent newest first (launches from the start menu and the launcher). Kept in a
    // file of their own, ~/.cache/quickshell/start_menu.json: the installed Minflair rewrites
    // settings_prefs.json from its own keys and would drop them.
    property var startPinned: []
    property var startRecent: []
    readonly property string startMenuPath: Quickshell.env("HOME") + "/.cache/quickshell/start_menu.json"
    // "unknown" until the file was read, then "loaded" or "missing" (nothing is written before).
    property string _startFile: "unknown"
    property bool _startApplying: false
    // The lists an older beta kept in settings_prefs.json, moved to the file once (if it is missing).
    property var _legacyStart: null

    function saveSettings() {
        saveTimer.restart();
    }

    function noteLaunch(app) {
        settingsService.startRecent = StartMenu.pushRecent(settingsService.startRecent, app, StartMenu.RECENT_MAX);
    }

    function togglePin(app) {
        settingsService.startPinned = StartMenu.togglePin(settingsService.startPinned, app, StartMenu.PINNED_MAX);
    }

    function saveStartMenu() {
        if (settingsService._startFile !== "unknown" && !settingsService._startApplying)
            startSaveTimer.restart();

    }

    function _applyStart(pinned, recent) {
        settingsService._startApplying = true;
        settingsService.startPinned = StartMenu.cleanApps(pinned, StartMenu.PINNED_MAX);
        settingsService.startRecent = StartMenu.cleanApps(recent, StartMenu.RECENT_MAX);
        settingsService._startApplying = false;
    }

    // First load without the file: the lists settings_prefs.json held, if any, move to it.
    function _migrateStart() {
        if (settingsService._startFile !== "missing" || !settingsService.settingsLoaded || settingsService._legacyStart === null)
            return ;

        let legacy = settingsService._legacyStart;
        settingsService._legacyStart = null;
        settingsService._applyStart(legacy.pinned, legacy.recent);
        settingsService.saveStartMenu();
    }

    function load() {
        if (!settingsLoaded && !isSettingsLoading)
            settingsLoader.running = true;

    }

    function applyCursor(theme, size) {
        let t = theme !== undefined ? theme : cursorTheme;
        let s = size !== undefined ? size : cursorSize;
        applyCursorProc.command = ["python3", Quickshell.shellDir + "/Scripts/theme/apply_cursor.py", t, s.toString()];
        applyCursorProc.running = false;
        applyCursorProc.running = true;
    }

    function applyFont(font, size) {
        let f = font !== undefined ? font : fontFamily;
        let s = size !== undefined ? size : Math.round(11 * fontScale);
        applyFontProc.command = ["python3", Quickshell.shellDir + "/Scripts/theme/apply_font.py", f, s.toString()];
        applyFontProc.running = false;
        applyFontProc.running = true;
    }

    // The terminal font is a setting of its own, so it is applied on its own
    // instead of together with the global font.
    function applyKittyFont(family) {
        let f = family !== undefined ? family : kittyFontFamily;
        applyKittyFontProc.command = ["python3", Quickshell.shellDir + "/Scripts/theme/apply_font.py", "--kitty", f];
        applyKittyFontProc.running = false;
        applyKittyFontProc.running = true;
    }

    // Drops a saved browser that is no longer installed, falling back to the
    // system default instead of opening a stale command.
    function syncLauncherBrowser() {
        if (!launcherBrowser)
            return ;

        let list = availableBrowsers || [];
        if (list.length === 0)
            return ;

        for (let i = 0; i < list.length; i++) {
            if (list[i].id === launcherBrowser)
                return ;

        }
        launcherBrowser = "";
    }

    Component.onCompleted: {
        load();
        browsersProc.running = true;
        aurHelperProc.running = true;
    }
    onClipboardMaxItemsChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onEnabledKbLayoutsChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onGithubUsernameChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onGithubTokenChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onMusicPlayerChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onMusicPlayerCommandChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onLauncherBrowserChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onQuoteCategoryChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onFontFamilyChanged: {
        if (settingsLoaded) {
            saveSettings();
            applyFont(fontFamily, Math.round(11 * fontScale));
        }
    }
    onFontScaleChanged: {
        if (settingsLoaded) {
            saveSettings();
            applyFont(fontFamily, Math.round(11 * fontScale));
        }
    }
    onKittyFontFamilyChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onHyprScaleChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onClock24hChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onClockSecondsChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onClockShowDateChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onCursorThemeChanged: {
        if (settingsLoaded) {
            saveSettings();
            applyCursor(cursorTheme, cursorSize);
        }
    }
    onCursorSizeChanged: {
        if (settingsLoaded) {
            saveSettings();
            applyCursor(cursorTheme, cursorSize);
        }
    }
    onBarStyleChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onIslandRightModeChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onIslandShowWorkspacesChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onIslandShowTrayChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onIslandSinglePillChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onNumberOfWorkspacesChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onNotifProgressStyleChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onStartPinnedChanged: saveStartMenu()
    onStartRecentChanged: saveStartMenu()

    Timer {
        id: saveTimer

        interval: 500
        repeat: false
        onTriggered: {
            let data = {
                "performanceInterval": SystemInfoService.performanceInterval,
                "powerProfile": SystemInfoService.powerProfile,
                "packageManagerChecksEnabled": UpdateService.packageManagerChecksEnabled,
                "packageManagerCheckInterval": UpdateService.packageManagerCheckInterval,
                "clipboardMaxItems": settingsService.clipboardMaxItems,
                "enabledKbLayouts": settingsService.enabledKbLayouts,
                "animationSpeedFactor": HyprlandService.animationSpeedFactor,
                "githubUsername": settingsService.githubUsername,
                "githubToken": settingsService.githubToken,
                "musicPlayer": settingsService.musicPlayer,
                "musicPlayerCommand": settingsService.musicPlayerCommand,
                "launcherBrowser": settingsService.launcherBrowser,
                "nightLightActive": DisplayProfileService.nightLightActive,
                "caffeineActive": DisplayProfileService.caffeineActive,
                "gameModeActive": DisplayProfileService.gameModeActive,
                "nightLightTemperature": DisplayProfileService.nightLightTemperature,
                "keyboardLayout": HyprlandService.keyboardLayout,
                "wpAutoShuffle": HyprlandService.wpAutoShuffle,
                "wpShuffleInterval": HyprlandService.wpShuffleInterval,
                "wpEnableTransitions": HyprlandService.wpEnableTransitions,
                "wpTransitionType": HyprlandService.wpTransitionType,
                "wpTransitionPos": HyprlandService.wpTransitionPos,
                "wpTransitionStep": HyprlandService.wpTransitionStep,
                "wpTransitionFps": HyprlandService.wpTransitionFps,
                "wpTransitionAngle": HyprlandService.wpTransitionAngle,
                "wpResizeMode": HyprlandService.wpResizeMode,
                "wpCropGravity": HyprlandService.wpCropGravity,
                "micMuted": AudioService.micMuted,
                "micVolume": AudioService.micVolume,
                "quoteCategory": settingsService.quoteCategory,
                "fontFamily": settingsService.fontFamily,
                "fontScale": settingsService.fontScale,
                "kittyFontFamily": settingsService.kittyFontFamily,
                "hyprScale": settingsService.hyprScale,
                "clock24h": settingsService.clock24h,
                "clockSeconds": settingsService.clockSeconds,
                "clockShowDate": settingsService.clockShowDate,
                "cursorTheme": settingsService.cursorTheme,
                "cursorSize": settingsService.cursorSize,
                "barStyle": settingsService.barStyle,
                "islandRightMode": settingsService.islandRightMode,
                "islandShowWorkspaces": settingsService.islandShowWorkspaces,
                "islandShowTray": settingsService.islandShowTray,
                "islandSinglePill": settingsService.islandSinglePill,
                "numberOfWorkspaces": settingsService.numberOfWorkspaces,
                "notifProgressStyle": settingsService.notifProgressStyle
            };
            // SDDM only reads fontFamily from its preferences file, so credentials
            // are never written to /var/tmp (it is world readable and persists
            // across reboots).
            let sddmData = {
                "fontFamily": settingsService.fontFamily
            };
            settingsSaver.running = false;
            // The file holds the GitHub token, so it is created with a
            // restrictive umask instead of being tightened afterwards. The
            // umask applies to the temporary file as well, so the token is
            // never readable by another user, not even for an instant.
            settingsSaver.command = ["sh", "-c", "umask 077 && mkdir -p ~/.cache/quickshell && cat << 'EOF' > ~/.cache/quickshell/settings_prefs.json.tmp
" + JSON.stringify(data) + "
EOF
mv -f ~/.cache/quickshell/settings_prefs.json.tmp ~/.cache/quickshell/settings_prefs.json
chmod 600 ~/.cache/quickshell/settings_prefs.json
if ! grep -qxF sddm \"$HOME/.config/minflair/preferences.conf\" 2>/dev/null; then
  umask 022 && mkdir -p /var/tmp/sddm-theme
  cat << 'EOF' > /var/tmp/sddm-theme/settings_prefs.json.tmp
" + JSON.stringify(sddmData) + "
EOF
  mv -f /var/tmp/sddm-theme/settings_prefs.json.tmp /var/tmp/sddm-theme/settings_prefs.json
  chmod 644 /var/tmp/sddm-theme/settings_prefs.json || true
fi"];
            settingsSaver.running = true;
        }
    }

    Process {
        id: settingsLoader

        command: ["cat", Quickshell.env("HOME") + "/.cache/quickshell/settings_prefs.json"]
        onExited: function(exitCode) {
            if (exitCode === 0) {
                let raw = settingsOutput.text ? settingsOutput.text.trim() : "";
                if (raw.length > 0) {
                    try {
                        let prefs = JSON.parse(raw);
                        if (prefs.powerProfile !== undefined) {
                            SystemInfoService.powerProfile = prefs.powerProfile;
                            SystemInfoService.applyProfile(prefs.powerProfile);
                        } else {
                            SystemInfoService.applyProfile("balanced");
                        }
                        if (prefs.performanceInterval !== undefined)
                            SystemInfoService.performanceInterval = prefs.performanceInterval;

                        if (prefs.packageManagerChecksEnabled !== undefined)
                            UpdateService.packageManagerChecksEnabled = prefs.packageManagerChecksEnabled;

                        if (prefs.packageManagerCheckInterval !== undefined)
                            UpdateService.packageManagerCheckInterval = prefs.packageManagerCheckInterval;

                        if (prefs.clipboardMaxItems !== undefined)
                            settingsService.clipboardMaxItems = prefs.clipboardMaxItems;

                        if (prefs.animationSpeedFactor !== undefined)
                            HyprlandService.animationSpeedFactor = prefs.animationSpeedFactor;

                        if (prefs.githubUsername !== undefined)
                            settingsService.githubUsername = prefs.githubUsername;

                        if (prefs.githubToken !== undefined)
                            settingsService.githubToken = prefs.githubToken;

                        if (prefs.musicPlayer !== undefined)
                            settingsService.musicPlayer = prefs.musicPlayer;

                        if (prefs.musicPlayerCommand !== undefined)
                            settingsService.musicPlayerCommand = prefs.musicPlayerCommand;

                        if (prefs.launcherBrowser !== undefined)
                            settingsService.launcherBrowser = prefs.launcherBrowser;

                        if (prefs.nightLightActive !== undefined)
                            DisplayProfileService.nightLightActive = prefs.nightLightActive;

                        if (prefs.caffeineActive !== undefined)
                            DisplayProfileService.caffeineActive = prefs.caffeineActive;

                        if (prefs.gameModeActive !== undefined)
                            DisplayProfileService.gameModeActive = prefs.gameModeActive;

                        if (prefs.nightLightTemperature !== undefined)
                            DisplayProfileService.nightLightTemperature = prefs.nightLightTemperature;

                        if (prefs.keyboardLayout !== undefined)
                            HyprlandService.keyboardLayout = prefs.keyboardLayout;

                        if (prefs.enabledKbLayouts !== undefined)
                            settingsService.enabledKbLayouts = prefs.enabledKbLayouts;

                        if (prefs.wpAutoShuffle !== undefined)
                            HyprlandService.wpAutoShuffle = prefs.wpAutoShuffle;

                        if (prefs.wpShuffleInterval !== undefined)
                            HyprlandService.wpShuffleInterval = prefs.wpShuffleInterval;

                        if (prefs.wpEnableTransitions !== undefined)
                            HyprlandService.wpEnableTransitions = prefs.wpEnableTransitions;

                        if (prefs.wpTransitionType !== undefined)
                            HyprlandService.wpTransitionType = prefs.wpTransitionType;

                        if (prefs.wpTransitionPos !== undefined)
                            HyprlandService.wpTransitionPos = prefs.wpTransitionPos;

                        if (prefs.wpTransitionStep !== undefined)
                            HyprlandService.wpTransitionStep = prefs.wpTransitionStep;

                        if (prefs.wpTransitionFps !== undefined)
                            HyprlandService.wpTransitionFps = prefs.wpTransitionFps;

                        if (prefs.wpTransitionAngle !== undefined)
                            HyprlandService.wpTransitionAngle = prefs.wpTransitionAngle;

                        if (prefs.wpResizeMode !== undefined)
                            HyprlandService.wpResizeMode = prefs.wpResizeMode;

                        if (prefs.wpCropGravity !== undefined)
                            HyprlandService.wpCropGravity = prefs.wpCropGravity;

                        // The microphone can appear after the settings were
                        // read, so the values are handed over and applied
                        // as soon as the device exists.
                        if (prefs.micVolume !== undefined || prefs.micMuted !== undefined)
                            AudioService.restoreMic(prefs.micVolume, prefs.micMuted);

                        if (prefs.quoteCategory !== undefined)
                            settingsService.quoteCategory = prefs.quoteCategory;

                        if (prefs.fontFamily !== undefined)
                            settingsService.fontFamily = prefs.fontFamily;

                        if (prefs.fontScale !== undefined)
                            settingsService.fontScale = prefs.fontScale;

                        if (prefs.kittyFontFamily !== undefined)
                            settingsService.kittyFontFamily = prefs.kittyFontFamily;

                        if (prefs.hyprScale !== undefined) {
                            settingsService.hyprScale = prefs.hyprScale;
                            hyprScaleApplyProc.running = true;
                        }
                        if (prefs.clock24h !== undefined)
                            settingsService.clock24h = prefs.clock24h;

                        if (prefs.clockSeconds !== undefined)
                            settingsService.clockSeconds = prefs.clockSeconds;

                        if (prefs.clockShowDate !== undefined)
                            settingsService.clockShowDate = prefs.clockShowDate;

                        if (prefs.cursorTheme !== undefined)
                            settingsService.cursorTheme = prefs.cursorTheme;

                        if (prefs.cursorSize !== undefined)
                            settingsService.cursorSize = prefs.cursorSize;

                        applyCursor(settingsService.cursorTheme, settingsService.cursorSize);
                        applyFont(settingsService.fontFamily, Math.round(11 * settingsService.fontScale));
                        applyKittyFont(settingsService.kittyFontFamily);
                        if (prefs.barStyle !== undefined) {
                            if (prefs.barStyle === "island")
                                settingsService.barStyle = "island";
                            else
                                settingsService.barStyle = "convex";
                        }
                        if (prefs.islandRightMode !== undefined)
                            settingsService.islandRightMode = prefs.islandRightMode;

                        if (prefs.islandShowWorkspaces !== undefined)
                            settingsService.islandShowWorkspaces = prefs.islandShowWorkspaces;

                        if (prefs.islandShowTray !== undefined)
                            settingsService.islandShowTray = prefs.islandShowTray;

                        if (prefs.islandSinglePill !== undefined)
                            settingsService.islandSinglePill = prefs.islandSinglePill;

                        if (prefs.numberOfWorkspaces !== undefined)
                            settingsService.numberOfWorkspaces = prefs.numberOfWorkspaces;

                        if (prefs.notifProgressStyle !== undefined)
                            settingsService.notifProgressStyle = prefs.notifProgressStyle === "dashes" ? "dashes" : "bar";

                        if (prefs.startPinned !== undefined || prefs.startRecent !== undefined)
                            settingsService._legacyStart = {
                            "pinned": prefs.startPinned,
                            "recent": prefs.startRecent
                        };


                    } catch (e) {
                        console.error("Error loading settings: " + e);
                        SystemInfoService.applyProfile("balanced");
                    }
                } else {
                    SystemInfoService.applyProfile("balanced");
                    settingsService.saveSettings();
                    // An empty file is handled like a missing one, so the
                    // cursor theme and the fonts are applied either way.
                    settingsService.applyCursor(settingsService.cursorTheme, settingsService.cursorSize);
                    settingsService.applyFont(settingsService.fontFamily, Math.round(11 * settingsService.fontScale));
                    settingsService.applyKittyFont(settingsService.kittyFontFamily);
                }
            } else {
                SystemInfoService.applyProfile("balanced");
                settingsService.saveSettings();
                settingsService.applyCursor(settingsService.cursorTheme, settingsService.cursorSize);
                settingsService.applyFont(settingsService.fontFamily, Math.round(11 * settingsService.fontScale));
                settingsService.applyKittyFont(settingsService.kittyFontFamily);
            }
            settingsService.settingsLoaded = true;
            settingsService._migrateStart();
            settingsService.syncLauncherBrowser();
            HyprlandService.triggerStartupTimer();
        }

        stdout: StdioCollector {
            id: settingsOutput
        }

    }

    Process {
        id: settingsSaver
    }

    // The start menu's file: read once at start (no watch), written by startSaver.
    FileView {
        id: startFile

        path: settingsService.startMenuPath
        preload: true
        printErrors: false
        onLoaded: {
            let store = StartMenu.parseStore(startFile.text());
            settingsService._startFile = "loaded";
            settingsService._legacyStart = null;
            if (store !== null)
                settingsService._applyStart(store.pinned, store.recent);

        }
        onLoadFailed: (error) => {
            // Only a file that is not there may be created; any other error leaves it alone.
            if (error !== FileViewError.FileNotFound)
                return ;

            settingsService._startFile = "missing";
            settingsService._migrateStart();
        }
    }

    Timer {
        id: startSaveTimer

        interval: 500
        repeat: false
        onTriggered: {
            startSaver.running = false;
            // Atomic (a temporary file renamed over it) and private (umask 077). The JSON and the path
            // are arguments, never part of the script.
            startSaver.command = ["sh", "-c", "umask 077 && mkdir -p \"${1%/*}\" && printf '%s\\n' \"$2\" > \"$1.tmp\" && mv -f \"$1.tmp\" \"$1\"", "minflair-start-menu", settingsService.startMenuPath, StartMenu.storeText(settingsService.startPinned, settingsService.startRecent)];
            startSaver.running = true;
        }
    }

    Process {
        id: startSaver
    }

    Process {
        id: aurHelperProc

        command: ["python3", Quickshell.shellDir + "/Scripts/aur_helper.py"]

        stdout: SplitParser {
            onRead: data => {
                let value = data.trim();
                if (value === "yay" || value === "paru")
                    settingsService.aurHelper = value;

            }
        }

    }

    Process {
        id: browsersProc

        command: ["python3", Quickshell.shellDir + "/Modules/Launcher/scripts/get_browsers.py"]
        onExited: function(exitCode) {
            if (exitCode !== 0)
                return ;

            try {
                let parsed = JSON.parse(browsersOutput.text ? browsersOutput.text.trim() : "[]");
                if (Array.isArray(parsed)) {
                    settingsService.availableBrowsers = parsed;
                    settingsService.syncLauncherBrowser();
                }
            } catch (e) {
                console.error("Error parsing browsers JSON: " + e);
            }
        }

        stdout: StdioCollector {
            id: browsersOutput
        }

    }

    Process {
        id: hyprScaleApplyProc

        // In the beta: applied live, never saved into ~/.config/hypr.
        environment: HyprlandService.hyprConfigEnv
        command: ["sh", "-c", "\"$1\" \"$2\"", "minflair-hypr-scale", Quickshell.shellDir + "/Scripts/system/hypr_scale.sh", "" + settingsService.hyprScale]
    }

    Process {
        id: applyCursorProc

        environment: HyprlandService.hyprConfigEnv
    }

    Process {
        id: applyFontProc

        environment: HyprlandService.hyprConfigEnv
    }

    Process {
        id: applyKittyFontProc
    }

}
