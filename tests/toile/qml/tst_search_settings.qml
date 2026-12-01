import QtQuick
import QtTest
import qs.Core.Services
import "../../../config/quickshell/Modules/Settings/SearchSettings"

// Settings > Search (SearchSettings) on the fake FileSearchService: it holds the files only while it
// shows; one row per folder, removable; a folder typed is handed to the service; the defaults come
// back; the toggle, rebuild and clear reach the service; the texts follow the OS's language.
Item {
    id: scene

    width: 500
    height: 600

    Component {
        id: pageFactory

        SearchSettings {
            width: 500
            height: 600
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

    function shown(item, name) {
        return collect(item, name).filter((x) => x.visible);
    }

    TestCase {
        name: "SearchSettings"
        when: windowShown

        function init() {
            FileSearchService.lang = "fr";
            FileSearchService.customRoots = null;
            FileSearchService.filesEnabled = true;
            FileSearchService.addState = "";
            FileSearchService.status = "ready";
            FileSearchService.indexCreated = 0;
            FileSearchService.users = 0;
            FileSearchService.calls = [];
        }

        function test_holds_the_files_only_while_shown() {
            let page = createTemporaryObject(pageFactory, scene);
            compare(FileSearchService.users, 1);
            compare(FileSearchService.calls, ["acquire:false"], "Settings never asks for a scan by opening");
            page.visible = false;
            compare(FileSearchService.users, 0);
            page.visible = true;
            compare(FileSearchService.users, 1);
            page.destroy();
            wait(0);
            compare(FileSearchService.users, 0);
        }

        function test_one_row_per_folder_removable() {
            let page = createTemporaryObject(pageFactory, scene);
            let rows = scene.collect(page, "folderRow");
            compare(rows.map((r) => r.label), ["~/Documents", "~/Images"]);
            verify(scene.shown(page, "resetButton").length === 0, "the defaults: nothing to restore");
            scene.collect(rows[0], "removeButton")[0].clicked(null);
            compare(FileSearchService.calls[1], "removeRoot:/home/u/Documents");
            tryCompare(scene.collect(page, "folderRow"), "length", 1);
            compare(scene.collect(page, "folderRow")[0].label, "~/Images");
            let reset = scene.shown(page, "resetButton");
            compare(reset.length, 1);
            reset[0].clicked(null);
            compare(FileSearchService.calls[2], "resetRoots");
            tryCompare(scene.collect(page, "folderRow"), "length", 2);
        }

        function test_a_folder_typed_goes_to_the_service() {
            let page = createTemporaryObject(pageFactory, scene);
            let field = scene.collect(page, "folderField")[0];
            field.text = "   ";
            scene.collect(page, "addButton")[0].clicked(null);
            compare(FileSearchService.calls.filter((c) => c.indexOf("addRoot") === 0).length, 0, "nothing typed: nothing asked");
            field.text = "~/Projets";
            scene.collect(page, "addButton")[0].clicked(null);
            compare(FileSearchService.calls.filter((c) => c.indexOf("addRoot") === 0), ["addRoot:~/Projets"]);
            field.text = "/data/photos";
            field.textField.accepted();
            compare(FileSearchService.calls.filter((c) => c.indexOf("addRoot") === 0), ["addRoot:~/Projets", "addRoot:/data/photos"]);
            verify(!scene.collect(page, "addMessage")[0].visible);
            FileSearchService.addState = "missing";
            verify(scene.collect(page, "addMessage")[0].visible);
            verify(scene.collect(page, "addMessageText")[0].text.indexOf("introuvable") !== -1);
            // Edited: the message goes.
            field.text = "/data/photo";
            verify(!scene.collect(page, "addMessage")[0].visible);
            compare(FileSearchService.calls[FileSearchService.calls.length - 1], "clearAddState");
            // Already listed: said.
            FileSearchService.addState = "duplicate";
            compare(scene.collect(page, "addMessageText")[0].text, "Ce dossier est déjà dans la liste.");
            FileSearchService.addState = "checking";
            compare(scene.collect(page, "addMessageText")[0].text, "Vérification du dossier…");
        }

        function test_toggle_rebuild_clear() {
            let page = createTemporaryObject(pageFactory, scene);
            let toggle = scene.collect(page, "filesToggle")[0];
            compare(toggle.checked, true);
            toggle.toggled(false);
            compare(FileSearchService.calls[1], "setFilesEnabled:false");
            scene.collect(page, "rebuildButton")[0].clicked(null);
            scene.collect(page, "clearButton")[0].clicked(null);
            compare(FileSearchService.calls.slice(2), ["rebuild", "clearIndex"]);
        }

        function test_index_state_in_words() {
            let page = createTemporaryObject(pageFactory, scene);
            let row = scene.collect(page, "rebuildRow")[0];
            verify(row.description.indexOf("Aucun index") === 0, row.description);
            FileSearchService.indexCreated = Date.now() - 5 * 60000;
            FileSearchService.indexCount = 1234;
            FileSearchService.indexTruncated = true;
            compare(page.indexText(), "1234 éléments indexés, il y a 5 min (limite atteinte)");
            FileSearchService.status = "scanning";
            compare(page.indexText(), "Indexation en cours…");
            FileSearchService.filesEnabled = false;
            compare(page.indexText(), "La recherche de fichiers est coupée.");
        }

        function test_english() {
            FileSearchService.lang = "en";
            let page = createTemporaryObject(pageFactory, scene);
            compare(scene.collect(page, "filesToggle")[0].label, "Search in files");
            FileSearchService.indexCreated = Date.now() - 2 * 3600000;
            FileSearchService.indexCount = 1;
            FileSearchService.indexTruncated = false;
            compare(page.indexText(), "1 item indexed, 2 h ago");
        }
    }
}
