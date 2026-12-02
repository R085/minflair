import QtQuick
import QtTest
import qs.Core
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

    // The page itself, on the stand-ins of Minflair's controls (tests/toile/qml_stubs).
    Component {
        id: pageFactory

        ToileSettings {
            width: 400
            height: 400
        }
    }

    function collect(item, name, out) {
        let found = out || [];
        if (item.objectName === name)
            found.push(item);
        for (let i = 0; i < item.children.length; i++)
            collect(item.children[i], name, found);
        return found;
    }

    function callsOf(verb) {
        return ToileService.calls.filter((c) => c.verb === verb);
    }

    TestCase {
        name: "ToileSettings"
        when: windowShown

        // The stand-in's language is the tests' (English) for the other files.
        function cleanupTestCase() {
            Constants.lang = "en";
        }

        function init() {
            Constants.lang = "fr";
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

        function test_english_session() {
            Constants.lang = "en";
            let c = createTemporaryObject(factory, scene, { "active": true });
            compare(c.format("pan_speed", 1.5), "1.50");
            compare(c.format("pan_inertia", true), "on");
            ToileService.settings = [];
            compare(c.message, "Toile has no settings to offer.");
        }

        function test_page_rows_bind_their_setting() {
            let page = createTemporaryObject(pageFactory, scene);
            let rows = scene.collect(page, "toileSettingRow");
            compare(rows.map((r) => r.key + "|" + r.type), ["pan_inertia|bool", "pan_speed|num", "swipe|enum"]);
            for (let r of rows)
                verify(r.setting !== null, r.key);
        }

        function test_page_controls_send_set() {
            let page = createTemporaryObject(pageFactory, scene);
            let rows = scene.collect(page, "toileSettingRow");
            let toggle = scene.collect(rows[0], "toileToggle")[0];
            let slider = scene.collect(rows[1], "toileSlider")[0];
            let segments = scene.collect(rows[2], "toileSegments")[0];
            verify(toggle.visible && !scene.collect(rows[1], "toileToggle")[0].visible);
            compare(toggle.checked, true);
            compare(slider.value, 1);
            compare(segments.currentValue, "natural");
            verify(!scene.collect(rows[2], "toileSelect")[0].visible, "two choices: segments, not a list");
            toggle.toggled(false);
            segments.activated("inverted");
            slider.moved(2);
            tryVerify(() => scene.callsOf("set").length === 3, 1000);
            compare(JSON.stringify(scene.callsOf("set").map((c) => [c.key, c.value])),
                    JSON.stringify([["pan_inertia", false], ["swipe", "inverted"], ["pan_speed", 2]]));
            compare(segments.currentValue, "inverted");
            compare(slider.value, 2);
        }

        function test_page_refused_switch_shows_toile_value() {
            let page = createTemporaryObject(pageFactory, scene);
            let toggle = scene.collect(scene.collect(page, "toileSettingRow")[0], "toileToggle")[0];
            ToileService.answer = false;
            toggle.checked = false;     // the click
            toggle.toggled(false);
            compare(toggle.checked, true);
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
            verify(c.message.indexOf("mettez-la à jour") !== -1, c.message);
            ToileService.settingsStatus = "outdated";
            verify(c.message.indexOf("trop ancien") !== -1, c.message);
            verify(c.message.indexOf("relancez la session bêta") !== -1, c.message);
            verify(!c.canRetry, "a retry would get the same toile");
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
