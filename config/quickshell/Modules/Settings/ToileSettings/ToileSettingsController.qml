import QtQuick
import qs.Core
import qs.Core.Services
import "../../../Core/Utils/toile_prefs.js" as Prefs

// The Toile section's state, apart from its controls (tests/toile/qml/tst_toile_settings.qml drives
// it with the fake ToileService): it watches toile's settings while `active`, lays them out by
// toile's groups, and applies a change with toile's `set`. Minflair knows no key: labels, helps,
// groups, bounds and choices are toile's. Nothing is written anywhere but to toile, which keeps its
// settings in its own file ($XDG_CONFIG_HOME/toile/settings.json), never in ~/.config/hypr.
Item {
    id: ctl

    // The section shows (the Settings window open on it).
    property bool active: false
    readonly property var toile: ToileService
    readonly property string status: ctl.toile.settingsStatus
    readonly property var settings: ctl.toile.settings
    // [{group, keys, types}]: rebuilt only when toile's list changes, not at each value.
    readonly property string _layout: Prefs.layout(ctl.settings)
    readonly property var groups: JSON.parse(ctl._layout)
    readonly property bool ready: ctl.status === "ready" && ctl.groups.length > 0
    // What the section says instead of the settings (empty when they show).
    readonly property string message: {
        switch (ctl.status) {
        case "absent":
            return Constants.pick("Toile n'est pas lancé\u00a0: ces réglages apparaissent dans sa session.", "Toile isn't running: these settings show in its session.");
        case "unsupported":
            return Constants.pick("Cette version de Toile ne donne pas ses réglages\u00a0: mettez-la à jour.", "This version of Toile gives no settings yet: update it.");
        case "outdated":
            // retours-5 patch: the toile loaded is older than this HUD (the session keeps the one it
            // started with).
            return Constants.pick("Toile chargé trop ancien\u00a0: relancez la session bêta.", "The loaded toile is too old: restart the beta session.");
        case "error":
            return Constants.pick("Toile ne répond pas.", "Toile does not answer.");
        case "ready":
            return ctl.groups.length > 0 ? "" : Constants.pick("Toile n'a aucun réglage à proposer.", "Toile has no settings to offer.");
        default:
            return Constants.pick("Lecture des réglages de Toile…", "Reading Toile's settings…");
        }
    }
    readonly property bool canRetry: ctl.status === "error"
    property bool _watching: false

    function setting(key) {
        return Prefs.findSetting(ctl.settings, key);
    }

    function isDefault(key) {
        return Prefs.isDefault(ctl.setting(key));
    }

    // cb(ok), if given. False when refused before sending (a value toile did not describe).
    function apply(key, value, cb) {
        return ctl.toile.setSetting(key, value, cb);
    }

    function reset(key, cb) {
        let s = ctl.setting(key);
        if (!s) {
            if (typeof cb === "function")
                cb(false);

            return false;
        }
        return ctl.apply(key, s.def, cb);
    }

    function retry() {
        ctl.toile.refreshSettings();
    }

    // A value as the section shows it: a num with the decimals of its step, in the HUD's locale.
    function format(key, value) {
        let s = ctl.setting(key);
        if (!s)
            return "";

        if (s.type === "num")
            return Number(value).toLocaleString(Constants.locale, "f", s.decimals);

        if (s.type === "bool")
            return value ? Constants.pick("activé", "on") : Constants.pick("désactivé", "off");

        for (let i = 0; i < s.choices.length; i++) {
            if (s.choices[i].value === value)
                return s.choices[i].label;

        }
        return String(value);
    }

    function _sync() {
        if (ctl.active === ctl._watching)
            return ;

        ctl._watching = ctl.active;
        ctl.toile.watchSettings(ctl._watching);
    }

    visible: false
    onActiveChanged: ctl._sync()
    Component.onCompleted: ctl._sync()
    Component.onDestruction: {
        if (ctl._watching) {
            ctl._watching = false;
            ctl.toile.watchSettings(false);
        }
    }
}
