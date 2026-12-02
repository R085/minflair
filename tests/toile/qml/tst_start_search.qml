import QtQuick
import QtTest
import "../../../config/quickshell/Modules/Dashboard"
import "../../../config/quickshell/Core/Utils/start_search.js" as Search

// The start menu's search (StartSearchModel) as the menu binds it: applications first, then files,
// then actions (the launcher last); nothing while nothing is typed; the results follow the text,
// the files given (a new index, a folder removed) and the language; three sections for the
// keyboard; the best result is the first of the first section. And its cost in QML's own engine.
Item {
    id: scene

    readonly property var roots: ["/home/u/Documents", "/home/u/Images"]
    readonly property var apps: [
        { name: "Firefox", exec: "firefox %u", icon: "firefox" },
        { name: "Rapide", exec: "rapide", icon: "rapide" },
        { name: "Minflair Settings", exec: "sh open_minflair_settings.sh", icon: "x" }
    ]

    function prepared(entries, roots) {
        return Search.prepare(Search.parseIndex(JSON.stringify({ version: 1, created: 1, roots: scene.roots, entries: entries })),
                              roots || scene.roots);
    }

    width: 200
    height: 200

    Component {
        id: factory

        StartSearchModel {
        }
    }

    TestCase {
        name: "StartSearch"
        when: windowShown

        function make(props) {
            let base = {
                "apps": scene.apps,
                "files": scene.prepared(["/home/u/Documents/rapport.pdf", "/home/u/Documents/Rapports/",
                                         "/home/u/Images/vacances.jpg", "/home/u/Documents/.cache/rapport.txt"]),
                "places": [{ "n": 3 }],
                "lang": "fr"
            };
            for (let k in props)
                base[k] = props[k];
            return createTemporaryObject(factory, scene, base);
        }

        function counts(m) {
            return m.sections.map((s) => s.count);
        }

        function test_nothing_typed_nothing_shown() {
            let m = make({});
            verify(!m.active);
            compare(counts(m), [0, 0, 0]);
            compare(JSON.stringify(m.best()), JSON.stringify({ s: -1, i: 0 }));
            m.query = "   ";
            verify(!m.active);
            compare(counts(m), [0, 0, 0]);
        }

        function test_apps_then_files_then_actions() {
            let m = make({ "query": "rap" });
            verify(m.active);
            compare(m.appResults.map((a) => a.name), ["Rapide"]);
            compare(m.fileResults.map((f) => f.name), ["Rapports", "rapport.pdf"]);
            compare(m.actionResults.map((a) => a.id), ["launcher"]);
            compare(counts(m), [1, 2, 1]);
            compare(m.at(0, 0).kind, "app");
            compare(m.at(1, 1).kind, "file");
            compare(m.at(1, 1).item.path, "/home/u/Documents/rapport.pdf");
            compare(m.at(2, 0).item.label, "Chercher dans le lanceur");
            compare(m.at(3, 0), null);
            compare(m.at(1, 5), null);
            compare(JSON.stringify(m.best()), JSON.stringify({ s: 0, i: 0 }));
            m.query = "vacan";
            compare(counts(m), [0, 1, 1]);
            compare(JSON.stringify(m.best()), JSON.stringify({ s: 1, i: 0 }), "no app: the best is a file");
        }

        function test_follows_the_files_given() {
            let m = make({ "query": "rapport" });
            compare(m.fileResults.length, 2);
            // A folder removed in Settings: its files go at once.
            m.files = scene.prepared(["/home/u/Documents/rapport.pdf", "/home/u/Images/rapport.png"], ["/home/u/Images"]);
            compare(m.fileResults.map((f) => f.path), ["/home/u/Images/rapport.png"]);
            m.filesEnabled = false;
            compare(m.fileResults.length, 0, "file search turned off");
            m.filesEnabled = true;
            m.files = null;
            compare(m.fileResults.length, 0, "no index yet");
        }

        function test_actions_and_places_in_the_os_language() {
            let m = make({ "query": "espace 3" });
            compare(m.actionResults.map((a) => a.label), ["Aller à l'espace 3", "Chercher dans le lanceur"]);
            m.lang = "en";
            m.query = "workspace 3";
            compare(m.actionResults.map((a) => a.label), ["Go to workspace 3", "Search in the launcher"]);
            m.query = "place 3";
            compare(m.actionResults.map((a) => a.label), ["Go to workspace 3", "Search in the launcher"], "the former word finds it too");
            m.query = "réglages";
            compare(m.actionResults[0].id, "settings", "a French word in English finds it too");
            compare(m.actionResults[0].label, "Open settings");
            m.places = [];
            m.query = "place";
            compare(m.actionResults.map((a) => a.id), ["launcher"]);
        }

        function test_minflair_shortcuts_left_out() {
            let m = make({ "query": "minflair" });
            compare(m.appResults.length, 0);
        }

        function test_twenty_thousand_files_in_qml() {
            let entries = [];
            for (let i = 0; i < Search.MAX_ENTRIES; i++)
                entries.push("/home/u/Documents/dossier" + (i % 300) + "/fichier numéro " + i + " rapport.txt");
            let t0 = Date.now();
            let files = scene.prepared(entries);
            let prep = Date.now() - t0;
            let m = make({ "files": files });
            t0 = Date.now();
            let qs = ["r", "ra", "rap", "rapp", "rappo", "zzz", "num 1999"];
            for (let q of qs)
                m.query = q;
            let per = (Date.now() - t0) / qs.length;
            console.log("start search: prepare " + prep + " ms, " + per.toFixed(1) + " ms per query over " + files.count + " files");
            compare(m.fileResults[0].name, "fichier numéro 1999 rapport.txt");
            verify(per < 100, per + " ms per query");
        }
    }
}
