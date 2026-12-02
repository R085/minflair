import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Core
import qs.Core.Services
import "../Utils/toile_proto.js" as Proto
pragma Singleton

Item {
    id: hyprlandService

    property bool enableAnimations: true
    property real animationSpeedFactor: 1
    property string keyboardLayout: "us"
    property bool wpAutoShuffle: false
    property int wpShuffleInterval: 10
    property bool wpEnableTransitions: true
    property string wpTransitionType: "grow"
    property string wpTransitionPos: "center"
    property int wpTransitionStep: 120
    property int wpTransitionFps: 60
    property int wpTransitionAngle: 30
    property string wpResizeMode: "crop"
    property string wpCropGravity: "center"
    property bool hyprBlur: false
    // A literal, not Constants.size3Xl: Constants.frameRadius reads this, and a
    // binding back to Constants makes the two singletons a cycle (Constants undefined).
    property int hyprRounding: 32
    // decoration:rounding_power, read only (Constants.frameKappa, FrameCurve.js); a literal too.
    property real hyprRoundingPower: 2
    property int hyprActiveOpacity: 100
    property int hyprInactiveOpacity: 100
    property int hyprBlurSize: 6
    property int hyprBlurPasses: 4
    property int hyprGapsIn: 4
    property int hyprGapsOut: 8
    property int hyprBorderSize: 0
    property bool hyprShadow: true
    property int hyprShadowRange: 8
    property int hyprShadowRenderPower: 3
    property real mouseSensitivity: 0
    property string mouseAccelProfile: "flat"
    property bool mouseNaturalScroll: false
    property real mouseScrollFactor: 1
    property bool mouseLeftHanded: false
    property int mouseFollowMouse: 1
    property int cursorInactiveTimeout: 5
    property bool cursorNoWarps: false
    property bool touchpadNaturalScroll: true
    property bool touchpadTapToClick: true
    property bool touchpadDisableWhileTyping: true
    property bool hyprPrefsLoaded: false
    property bool isSyncing: false
    property bool _fullscreenCheckQueued: false
    property bool _fullscreenCheckForced: false
    // The focused window is in Hyprland's real fullscreen (mode 2, not the maximized mode 1). Read
    // from Hyprland's own data, never a process (perf audit 6): Quickshell keeps the focused
    // workspace's hasFullscreen from the events; only then is the mode read, from the active
    // window's last IPC object, which checkFullscreen() refreshes with one request on Hyprland's
    // socket (on a `fullscreen` event, or a focus change on a workspace that holds one).
    readonly property bool isTrueFullscreen: {
        const ws = Hyprland.focusedWorkspace;
        if (!ws || !ws.hasFullscreen)
            return false;

        const t = Hyprland.activeToplevel;
        const o = t ? t.lastIpcObject : null;
        return !!o && o.fullscreen === 2;
    }
    // The beta (Quickshell run from a worktree, not ~/.config/quickshell) never writes the user's
    // Hyprland configuration (~/.config/hypr): the session it runs in loads it. A setting changed
    // there applies to nothing saved, and says so.
    readonly property bool hyprConfigLocked: Proto.isBetaShell(Quickshell.shellDir, String(Quickshell.env("HOME") || ""))
    readonly property string hyprConfigLockedText: "Réglage non enregistré dans la bêta"
    // The environment of every process that may write ~/.config/hypr: in the beta, its scripts
    // write nothing there (update_hypr_prefs.py, hypr_monitors.py, apply_cursor.py, the theme's
    // Hyprland applier read MINFLAIR_HYPR_READONLY).
    readonly property var hyprConfigEnv: hyprConfigLocked ? ({
        "MINFLAIR_HYPR_READONLY": "1"
    }) : ({})
    property bool _applySilent: false

    // True when the user's Hyprland configuration may be written; else, with `notify`, a short
    // notice in the capsule.
    function mayWriteHyprConfig(notify) {
        if (!hyprConfigLocked)
            return true;

        if (notify)
            OsdService.displayNotice(hyprConfigLockedText, 3000);

        return false;
    }

    // ~/.config/hypr/userprefs.lua, through update_hypr_prefs.py (refused in the beta).
    function _patchUserPrefs(jsonArgs, notify) {
        if (!mayWriteHyprConfig(notify))
            return ;

        patchUserPrefsProc.command = ["python3", Quickshell.shellDir + "/Core/Services/scripts/update_hypr_prefs.py", JSON.stringify(jsonArgs)];
        patchUserPrefsProc.running = false;
        patchUserPrefsProc.running = true;
    }

    // Hyprland focused a window (activewindowv2 with an address): toile's held minimap folds.
    signal windowActivated(string address)

    function reloadHyprPrefs() {
        if (!readHyprPrefsProc.running)
            readHyprPrefsProc.running = true;

    }

    // At most one refresh per turn of the event loop (a focus change brings several events).
    // `always`: a window just went fullscreen (the workspace may not say so yet).
    function checkFullscreen(always) {
        if (always === true)
            hyprlandService._fullscreenCheckForced = true;

        if (hyprlandService._fullscreenCheckQueued)
            return ;

        hyprlandService._fullscreenCheckQueued = true;
        Qt.callLater(hyprlandService._refreshFullscreen);
    }

    function _refreshFullscreen() {
        const forced = hyprlandService._fullscreenCheckForced;
        hyprlandService._fullscreenCheckQueued = false;
        hyprlandService._fullscreenCheckForced = false;
        const ws = Hyprland.focusedWorkspace;
        if (forced || (ws && ws.hasFullscreen))
            Hyprland.refreshToplevels();

    }

    // `silent`: an automatic change (the power profile), never a notice in the beta.
    function applyHyprlandSettings(silent) {
        if (!hyprPrefsLoaded || isSyncing || DisplayProfileService.gameModeActive)
            return ;

        hyprlandService._applySilent = silent === true;
        applySettingsTimer.restart();
    }

    function setPowerSaverMode(enabled) {
        animationsProc.running = false;
        if (enabled) {
            let jsonArgs = {
                "animations": {
                    "enabled": false
                },
                "decoration": {
                    "blur": {
                        "enabled": false
                    },
                    "shadow": {
                        "enabled": false
                    }
                }
            };
            if (!mayWriteHyprConfig(false))
                return ;

            animationsProc.command = ["python3", Quickshell.shellDir + "/Core/Services/scripts/update_hypr_prefs.py", JSON.stringify(jsonArgs)];
            animationsProc.running = true;
        } else {
            applyHyprlandSettings(true);
        }
    }

    function startupAnimations() {
    }

    function triggerStartupTimer() {
        startupApplyTimer.start();
    }

    function applyMouseSettings() {
        if (!hyprPrefsLoaded || isSyncing)
            return ;

        applyMouseSettingsTimer.restart();
    }

    onEnableAnimationsChanged: {
        if (SettingsService.settingsLoaded && hyprPrefsLoaded && !isSyncing && !DisplayProfileService.gameModeActive) {
            animationsProc.running = false;
            animationsProc.command = ["hyprctl", "eval", "hl.config({ animations = { enabled = " + (enableAnimations ? "true" : "false") + " } })"];
            animationsProc.running = true;
            let jsonArgs = {
                "animations": {
                    "enabled": enableAnimations
                }
            };
            hyprlandService._patchUserPrefs(jsonArgs, true);
        }
    }
    onAnimationSpeedFactorChanged: {
        if (SettingsService.settingsLoaded)
            SettingsService.saveSettings();

    }
    onWpAutoShuffleChanged: {
        if (SettingsService.settingsLoaded)
            SettingsService.saveSettings();

    }
    onWpShuffleIntervalChanged: {
        if (SettingsService.settingsLoaded)
            SettingsService.saveSettings();

    }
    onWpEnableTransitionsChanged: {
        if (SettingsService.settingsLoaded)
            SettingsService.saveSettings();

    }
    onWpTransitionTypeChanged: {
        if (SettingsService.settingsLoaded)
            SettingsService.saveSettings();

    }
    onWpTransitionPosChanged: {
        if (SettingsService.settingsLoaded)
            SettingsService.saveSettings();

    }
    onWpTransitionStepChanged: {
        if (SettingsService.settingsLoaded)
            SettingsService.saveSettings();

    }
    onWpTransitionFpsChanged: {
        if (SettingsService.settingsLoaded)
            SettingsService.saveSettings();

    }
    onWpTransitionAngleChanged: {
        if (SettingsService.settingsLoaded)
            SettingsService.saveSettings();

    }
    onWpResizeModeChanged: {
        if (SettingsService.settingsLoaded) {
            SettingsService.saveSettings();
            WallpaperManager.reapplyCurrentWallpaper();
        }
    }
    onWpCropGravityChanged: {
        if (SettingsService.settingsLoaded) {
            SettingsService.saveSettings();
            WallpaperManager.reapplyCurrentWallpaper();
        }
    }
    onKeyboardLayoutChanged: {
        if (!SettingsService.settingsLoaded)
            return ;

        // The layout can change from Hyprland itself, when the user presses
        // the keybind, and that path sets isSyncing to avoid pushing the
        // value back to Hyprland. The saved value still has to be updated,
        // otherwise the startup timer would restore the previous layout on
        // the next run.
        SettingsService.saveSettings();

        if (!isSyncing) {
            changeLayoutProc.command = ["hyprctl", "eval", "hl.config({ input = { kb_layout = '" + keyboardLayout + "' } })"];
            changeLayoutProc.running = false;
            changeLayoutProc.running = true;
        }
    }
    onHyprBlurChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyHyprlandSettings();

    }
    onHyprRoundingChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyHyprlandSettings();

    }
    onHyprActiveOpacityChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyHyprlandSettings();

    }
    onHyprInactiveOpacityChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyHyprlandSettings();

    }
    onHyprBlurSizeChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyHyprlandSettings();

    }
    onHyprBlurPassesChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyHyprlandSettings();

    }
    onHyprGapsInChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyHyprlandSettings();

    }
    onHyprGapsOutChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyHyprlandSettings();

    }
    onHyprBorderSizeChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyHyprlandSettings();

    }
    onHyprShadowChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyHyprlandSettings();

    }
    onHyprShadowRangeChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyHyprlandSettings();

    }
    onHyprShadowRenderPowerChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyHyprlandSettings();

    }
    onMouseSensitivityChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyMouseSettings();

    }
    onMouseAccelProfileChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyMouseSettings();

    }
    onMouseNaturalScrollChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyMouseSettings();

    }
    onMouseScrollFactorChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyMouseSettings();

    }
    onMouseLeftHandedChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyMouseSettings();

    }
    onMouseFollowMouseChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyMouseSettings();

    }
    onCursorInactiveTimeoutChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyMouseSettings();

    }
    onCursorNoWarpsChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyMouseSettings();

    }
    onTouchpadNaturalScrollChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyMouseSettings();

    }
    onTouchpadTapToClickChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyMouseSettings();

    }
    onTouchpadDisableWhileTypingChanged: {
        if (hyprPrefsLoaded && !isSyncing)
            applyMouseSettings();

    }
    Component.onCompleted: {
        readHyprPrefsProc.running = true;
        checkFullscreen(true);
    }

    Timer {
        id: applySettingsTimer

        interval: 50
        repeat: false
        onTriggered: {
            if (!hyprPrefsLoaded || isSyncing)
                return ;

            let ao = (hyprActiveOpacity / 100).toFixed(2);
            let io = (hyprInactiveOpacity / 100).toFixed(2);
            let jsonArgs = {
                "animations": {
                    "enabled": enableAnimations
                },
                "general": {
                    "gaps_in": hyprGapsIn,
                    "gaps_out": hyprGapsOut,
                    "border_size": hyprBorderSize
                },
                "decoration": {
                    "rounding": hyprRounding,
                    "active_opacity": parseFloat(ao),
                    "inactive_opacity": parseFloat(io),
                    "blur": {
                        "enabled": hyprBlur,
                        "size": hyprBlurSize,
                        "passes": hyprBlurPasses
                    },
                    "shadow": {
                        "enabled": hyprShadow,
                        "range": hyprShadowRange,
                        "render_power": hyprShadowRenderPower
                    }
                }
            };
            hyprlandService._patchUserPrefs(jsonArgs, !hyprlandService._applySilent);
        }
    }

    Timer {
        id: applyMouseSettingsTimer

        interval: 100
        repeat: false
        onTriggered: {
            if (!hyprPrefsLoaded || isSyncing)
                return ;

            let evalCmd = "hl.config({ " + "input = { " + "sensitivity = " + mouseSensitivity.toFixed(2) + ", " + (mouseAccelProfile !== "" ? "accel_profile = '" + mouseAccelProfile + "', " : "") + "natural_scroll = " + (mouseNaturalScroll ? "true" : "false") + ", " + "scroll_factor = " + mouseScrollFactor.toFixed(2) + ", " + "left_handed = " + (mouseLeftHanded ? "true" : "false") + ", " + "follow_mouse = " + mouseFollowMouse + ", " + "touchpad = { " + "natural_scroll = " + (touchpadNaturalScroll ? "true" : "false") + ", " + "tap_to_click = " + (touchpadTapToClick ? "true" : "false") + ", " + "disable_while_typing = " + (touchpadDisableWhileTyping ? "true" : "false") + "} " + "}, " + "cursor = { " + "inactive_timeout = " + cursorInactiveTimeout + ", " + "no_warps = " + (cursorNoWarps ? "true" : "false") + "} " + "})";
            mouseApplyProc.command = ["hyprctl", "eval", evalCmd];
            mouseApplyProc.running = false;
            mouseApplyProc.running = true;
            let jsonArgs = {
                "input": {
                    "sensitivity": parseFloat(mouseSensitivity.toFixed(2)),
                    "accel_profile": mouseAccelProfile,
                    "natural_scroll": mouseNaturalScroll,
                    "scroll_factor": parseFloat(mouseScrollFactor.toFixed(2)),
                    "left_handed": mouseLeftHanded,
                    "follow_mouse": mouseFollowMouse,
                    "touchpad": {
                        "natural_scroll": touchpadNaturalScroll,
                        "tap_to_click": touchpadTapToClick,
                        "disable_while_typing": touchpadDisableWhileTyping
                    }
                },
                "cursor": {
                    "inactive_timeout": cursorInactiveTimeout,
                    "no_warps": cursorNoWarps
                }
            };
            // The live change above applies; only saving it is refused in the beta.
            hyprlandService._patchUserPrefs(jsonArgs, true);
        }
    }

    Process {
        id: mouseApplyProc
    }

    Timer {
        id: startupApplyTimer

        interval: 1000
        running: false
        repeat: false
        onTriggered: {
            changeLayoutProc.command = ["hyprctl", "eval", "hl.config({ input = { kb_layout = '" + hyprlandService.keyboardLayout + "' } })"];
            changeLayoutProc.running = false;
            changeLayoutProc.running = true;
        }
    }

    Process {
        id: animationsProc

        environment: hyprlandService.hyprConfigEnv
    }

    Process {
        id: changeLayoutProc
    }

    Process {
        id: patchUserPrefsProc

        environment: hyprlandService.hyprConfigEnv
    }

    Timer {
        id: reapplyGameModeTimer

        interval: 100
        repeat: false
        onTriggered: {
            if (DisplayProfileService.gameModeActive)
                DisplayProfileService.applyGameMode(true);

        }
    }

    Connections {
        function onRawEvent(event) {
            if (event.name === "activelayout") {
                activeLayoutProc.running = true;
            } else if (event.name === "fullscreen") {
                // "0": hasFullscreen alone says it; "1": the mode is read again.
                if (event.data !== "0")
                    hyprlandService.checkFullscreen(true);

            } else if (event.name === "activewindowv2" || event.name === "workspacev2") {
                hyprlandService.checkFullscreen();
                // A window took the focus (not "none": an empty address).
                if (event.name === "activewindowv2" && event.data !== "" && event.data !== ",")
                    hyprlandService.windowActivated(event.data);
            } else if (event.name === "configreloaded") {
                if (DisplayProfileService.gameModeActive)
                    reapplyGameModeTimer.restart();
                else
                    hyprlandService.reloadHyprPrefs();
            }
        }

        target: Hyprland
    }

    Process {
        id: activeLayoutProc

        command: ["sh", "-c", "hyprctl devices -j | jq -r '(.keyboards | (map(select(.main == true))[0] // .[0])) | (((.layout // \"\") | split(\",\"))[(.active_layout_index // 0)] // \"\") + \"|\" + (.active_keymap // \"\")'"]

        stdout: SplitParser {
            onRead: (data) => {
                if (!data)
                    return ;

                let parts = data.trim().split("|");
                let xkbCode = parts[0] ? parts[0].trim() : "";
                let raw = parts[1] ? parts[1].trim() : "";
                let code = "us";
                // Comprehensive map of Hyprland keymap display names to XKB layout codes
                const layoutMap = {
                    "Arabic": "ara",
                    "English (US)": "us",
                    "English (UK)": "gb",
                    "English": "us",
                    "Spanish (Latin American)": "latam",
                    "Spanish (Spain)": "es",
                    "Spanish": "latam",
                    "French (Canada)": "ca",
                    "French": "fr",
                    "German": "de",
                    "Italian": "it",
                    "Portuguese (Brazil)": "br",
                    "Portuguese": "pt",
                    "Russian": "ru",
                    "Ukrainian": "ua",
                    "Polish": "pl",
                    "Turkish": "tr",
                    "Japanese": "jp",
                    "Korean": "kr",
                    "Dutch": "nl",
                    "Swedish": "se",
                    "Norwegian": "no",
                    "Danish": "dk",
                    "Finnish": "fi",
                    "Czech": "cz",
                    "Greek": "gr",
                    "Hebrew": "il"
                };
                // Prefer the exact XKB layout code already reported by Hyprland
                if (xkbCode !== "" && xkbCode !== "null" && xkbCode !== "undefined") {
                    code = xkbCode;
                } else if (layoutMap[raw] !== undefined) {
                    code = layoutMap[raw];
                } else {
                    let matched = false;
                    for (let key of Object.keys(layoutMap)) {
                        if (raw.indexOf(key) !== -1) {
                            code = layoutMap[key];
                            matched = true;
                            break;
                        }
                    }
                    if (!matched) {
                        let candidate = raw.toLowerCase().split(" ")[0];
                        if (candidate.length >= 2 && candidate.length <= 4)
                            code = candidate;
                        else
                            code = "us";
                    }
                }
                if (hyprlandService.keyboardLayout !== code) {
                    hyprlandService.isSyncing = true;
                    hyprlandService.keyboardLayout = code;
                    hyprlandService.isSyncing = false;
                }
            }
        }

    }

    Process {
        id: readHyprPrefsProc

        command: ["python3", Quickshell.shellDir + "/Core/Services/scripts/read_hypr_prefs.py"]
        onExited: (code) => {
            hyprlandService.isSyncing = false;
            hyprlandService.hyprPrefsLoaded = true;
        }

        stdout: SplitParser {
            onRead: (data) => {
                if (data && data.trim() !== "") {
                    if (DisplayProfileService.gameModeActive)
                        return ;

                    try {
                        let prefs = JSON.parse(data.trim());
                        hyprlandService.isSyncing = true;
                        if (prefs["decoration:blur:enabled"] !== undefined)
                            hyprBlur = prefs["decoration:blur:enabled"];

                        if (prefs["decoration:rounding"] !== undefined)
                            hyprRounding = prefs["decoration:rounding"];

                        if (typeof prefs["decoration:rounding_power"] === "number" && isFinite(prefs["decoration:rounding_power"]))
                            hyprRoundingPower = prefs["decoration:rounding_power"];

                        if (prefs["decoration:active_opacity"] !== undefined)
                            hyprActiveOpacity = Math.round(prefs["decoration:active_opacity"] * 100);

                        if (prefs["decoration:inactive_opacity"] !== undefined)
                            hyprInactiveOpacity = Math.round(prefs["decoration:inactive_opacity"] * 100);

                        if (prefs["decoration:blur:size"] !== undefined)
                            hyprBlurSize = prefs["decoration:blur:size"];

                        if (prefs["decoration:blur:passes"] !== undefined)
                            hyprBlurPasses = prefs["decoration:blur:passes"];

                        if (prefs["general:gaps_in"] !== undefined)
                            hyprGapsIn = prefs["general:gaps_in"];

                        if (prefs["general:gaps_out"] !== undefined)
                            hyprGapsOut = prefs["general:gaps_out"];

                        if (prefs["general:border_size"] !== undefined)
                            hyprBorderSize = prefs["general:border_size"];

                        if (prefs["decoration:shadow:enabled"] !== undefined)
                            hyprShadow = prefs["decoration:shadow:enabled"];

                        if (prefs["decoration:shadow:range"] !== undefined)
                            hyprShadowRange = prefs["decoration:shadow:range"];

                        if (prefs["decoration:shadow:render_power"] !== undefined)
                            hyprShadowRenderPower = prefs["decoration:shadow:render_power"];

                        if (prefs["animations:enabled"] !== undefined)
                            enableAnimations = prefs["animations:enabled"];

                        if (prefs["input:sensitivity"] !== undefined)
                            mouseSensitivity = prefs["input:sensitivity"];

                        if (prefs["input:accel_profile"] !== undefined && prefs["input:accel_profile"] !== "[[EMPTY]]")
                            mouseAccelProfile = prefs["input:accel_profile"];

                        if (prefs["input:natural_scroll"] !== undefined)
                            mouseNaturalScroll = prefs["input:natural_scroll"];

                        if (prefs["input:scroll_factor"] !== undefined)
                            mouseScrollFactor = prefs["input:scroll_factor"];

                        if (prefs["input:left_handed"] !== undefined)
                            mouseLeftHanded = prefs["input:left_handed"];

                        if (prefs["input:follow_mouse"] !== undefined)
                            mouseFollowMouse = prefs["input:follow_mouse"];

                        if (prefs["cursor:inactive_timeout"] !== undefined)
                            cursorInactiveTimeout = Math.round(prefs["cursor:inactive_timeout"]);

                        if (prefs["cursor:no_warps"] !== undefined)
                            cursorNoWarps = prefs["cursor:no_warps"];

                        if (prefs["input:touchpad:natural_scroll"] !== undefined)
                            touchpadNaturalScroll = prefs["input:touchpad:natural_scroll"];

                        if (prefs["input:touchpad:tap-to-click"] !== undefined)
                            touchpadTapToClick = prefs["input:touchpad:tap-to-click"];

                        if (prefs["input:touchpad:disable_while_typing"] !== undefined)
                            touchpadDisableWhileTyping = prefs["input:touchpad:disable_while_typing"];

                    } catch (e) {
                        console.error("Error parsing hypr prefs: " + e);
                    }
                }
            }
        }

    }

}
