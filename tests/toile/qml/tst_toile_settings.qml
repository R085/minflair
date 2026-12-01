import QtQuick
import QtTest
import qs.Core.Services
import "../../../config/quickshell/Modules/Settings/ToileSettings"
import "../../../config/quickshell/Core/Utils/toile_prefs.js" as Prefs

// Settings > Toile's state (ToileSettingsController) on the fake ToileService: it watches toile's
// settings only while it shows, lays them out by toile's groups without knowing a key, applies a
// change with `set`, and says why it is empty without toile.
Item {
    id: scene

    readonly property string reply: JSON.stringify([
        { key: "pan_inertia", type: "bool", value: true, default: true, label: "Inertie du glissement", help: "",
          group: "Navigation" },
        { key: "pan_speed", type: "num", value: 1, default: 1, min: 0.25, max: 3, step: 0.05,
          label: "Vitesse du glissement", help: "", group: "Navigation" },
        { key: "swipe", type: "enum", value: "natural", default: "natural", choices: [{ value: "natural", label: "Naturel" },
          { value: "inverted", label: "Inversé" }], label: "Sens du balayage", help: "", group: "Gestes" }
    ])

    width: 400
    height: 400

    Component {
        id: factory

        ToileSettingsController {
        }
    }

    function callsOf(verb) {
        return ToileService.calls.filter((c) => c.verb === verb);
    }

    TestCase {
        name: "ToileSettings"
        when: windowShown

        function init() {
            ToileService.available = true;
            ToileService.answer = true;
            ToileService.calls = [];
            ToileService.settingsWatchers = 0;
            ToileService.settings = Prefs.parseSettings(scene.reply);
            ToileService.settingsStatus = Qt.binding(() => ToileService.available ? "ready" : "absent");
        }

        function test_watches_only_while_shown() {
            let c = createTemporaryObject(factory, scene, { "active": false });
            compare(ToileService.settingsWatchers, 0);
            c.active = true;
            compare(ToileService.settingsWatchers, 1);
            c.active = true;
            compare(ToileService.settingsWatchers, 1, "no second watch");
            c.active = false;
            compare(ToileService.settingsWatchers, 0);
            c.active = true;
            c.destroy();
            wait(0);
            compare(ToileService.settingsWatchers, 0, "destroyed while shown: unwatched");
        }

        function test_lays_out_toile_groups() {
            let c = createTemporaryObject(factory, scene, { "active": true });
            verify(c.ready);
            compare(c.message, "");
            compare(JSON.stringify(c.groups), JSON.stringify([
                { group: "Navigation", keys: ["pan_inertia", "pan_speed"], types: ["bool", "num"] },
                { group: "Gestes", keys: ["swipe"], types: ["enum"] }
            ]));
        }

        function test_apply_sends_set_and_keeps_the_layout() {
            let c = createTemporaryObject(factory, scene, { "active": true });
            let groups = c.groups;
            let answered = null;
            verify(c.apply("pan_speed", 1.5, function(ok) { answered = ok; }));
            compare(answered, true);
            let sets = scene.callsOf("set");
            compare(sets.length, 1);
            compare(sets[0].key, "pan_speed");
            compare(sets[0].value, 1.5);
            compare(c.setting("pan_speed").value, 1.5);
            verify(!c.isDefault("pan_speed"));
            verify(c.groups === groups, "a value change does not rebuild the view");
            c.reset("pan_speed");
            compare(scene.callsOf("set")[1].value, 1);
            verify(c.isDefault("pan_speed"));
            verify(!c.reset("nope"));
        }

        function test_format_is_french() {
            let c = createTemporaryObject(factory, scene, { "active": true });
            compare(c.format("pan_speed", 1.5), "1,50");
            compare(c.format("swipe", "inverted"), "Inversé");
            compare(c.format("pan_inertia", false), "désactivé");
            compare(c.format("nope", 1), "");
        }

        function test_says_why_it_is_empty() {
            let c = createTemporaryObject(factory, scene, { "active": true });
            ToileService.available = false;
            ToileService.settings = [];
            compare(c.status, "absent");
            verify(!c.ready);
            verify(c.message.indexOf("n'est pas lancé") !== -1, c.message);
            verify(!c.canRetry);
            ToileService.available = true;
            ToileService.settingsStatus = "unsupported";
            verify(c.message.indexOf("Mettez Toile à jour") !== -1, c.message);
            ToileService.settingsStatus = "error";
            verify(c.canRetry);
            ToileService.calls = [];
            c.retry();
            compare(scene.callsOf("settings").length, 1);
            ToileService.settingsStatus = "loading";
            verify(c.message.indexOf("Lecture") === 0, c.message);
            ToileService.settingsStatus = "ready";
            compare(c.message, "Toile n'a aucun réglage à proposer.");
        }
    }
}
