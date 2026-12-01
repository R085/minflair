import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import qs.Testing

// The real FileSearchService (Core/Services) on stand-ins of Quickshell's Process and FileView
// (tests/toile/qml_stubs/Quickshell): nothing runs at rest; the first use reads the settings, asks
// the default folders, reads the index and renews it only when old or made for other folders; a
// release stops a scan and drops the files; Settings' changes save (never before the file was read),
// filter the results at once and rescan; turning file search off clears the index (after a scan that
// was running); paths are arguments, never a shell line.
Item {
    id: scene

    readonly property string index: "/home/u/.cache/quickshell/start_search_index.json"
    readonly property string config: "/home/u/.cache/quickshell/start_search.json"
    readonly property string script: "/shell/Modules/Dashboard/scripts/start_search.py"

    function indexText(roots, entries, created) {
        return JSON.stringify({ version: 1, created: created === undefined ? Date.now() : created, roots: roots,
                                truncated: false, entries: entries });
    }

    TestCase {
        name: "FileSearchService"
        when: windowShown

        // Back to a service nobody uses, its settings unread.
        function init() {
            while (FileSearchService._users > 0)
                FileSearchService.release();
            FileSearchService.configLoaded = false;
            FileSearchService._configLoading = false;
            FileSearchService.filesEnabled = true;
            FileSearchService.customRoots = null;
            FileSearchService.defaultRoots = [];
            FileSearchService.defaultsKnown = false;
            FileSearchService.addState = "";
            FileSearchService.indexCreated = 0;
            FileSearchService.indexCount = 0;
            wait(400);
            // A process a test left running (a clear) ends before the next test.
            for (let p of IoLog.started) {
                if (p.running)
                    p.finish(0, "");
            }
            IoLog.reset();
        }

        function started(word) {
            return IoLog.started.filter((p) => p.command[2] === word);
        }

        // First use: settings (none), defaults, index (none) -> scan of the defaults -> read.
        function firstUse(scan) {
            FileSearchService.acquire(scan);
            tryCompare(FileSearchService, "configLoaded", true, 1000);
            tryVerify(() => IoLog.running("defaults").length === 1, 1000);
            IoLog.running("defaults")[0].finish(0, JSON.stringify(["/home/u/Documents", "/home/u/Images"]));
            compare(FileSearchService.roots, ["/home/u/Documents", "/home/u/Images"]);
        }

        function test_nothing_at_rest() {
            wait(100);
            compare(IoLog.started.length, 0);
            compare(IoLog.reads.length, 0);
            compare(FileSearchService.status, "idle");
            compare(FileSearchService.lang, "fr");
        }

        function test_first_search_scans_then_reads() {
            firstUse(true);
            tryVerify(() => IoLog.running("scan").length === 1, 1000);
            let scan = IoLog.running("scan")[0];
            compare(scan.command, ["python3", scene.script, "scan", scene.index, "/home/u/Documents", "/home/u/Images"]);
            compare(FileSearchService.status, "scanning");
            IoLog.files[scene.index] = scene.indexText(["/home/u/Documents", "/home/u/Images"],
                ["/home/u/Documents/rapport.pdf", "/home/u/Images/a.png", "/home/u/Documents/.x/b"]);
            scan.finish(0, "{}");
            tryCompare(FileSearchService, "status", "ready", 1000);
            compare(FileSearchService.files.count, 2);
            compare(FileSearchService.indexCount, 3);
            compare(started("scan").length, 1, "one scan");
            // Released: the files are let go.
            FileSearchService.release();
            compare(FileSearchService.files.count, 0);
            compare(FileSearchService.status, "idle");
        }

        function test_recent_index_is_not_rebuilt() {
            IoLog.files[scene.index] = scene.indexText(["/home/u/Documents", "/home/u/Images"], ["/home/u/Documents/a.txt"]);
            firstUse(true);
            tryCompare(FileSearchService, "status", "ready", 1000);
            compare(FileSearchService.files.count, 1);
            compare(started("scan").length, 0);
            // Settings' rebuild: a scan whatever the age.
            FileSearchService.rebuild();
            compare(IoLog.running("scan").length, 1);
        }

        function test_old_or_other_folders_rebuilt_once_failure_not_retried() {
            IoLog.files[scene.index] = scene.indexText(["/home/u/Documents"], ["/home/u/Documents/a.txt"]);
            firstUse(true);
            tryVerify(() => IoLog.running("scan").length === 1, 1000);
            // The old list is searched meanwhile.
            compare(FileSearchService.files.count, 1);
            IoLog.running("scan")[0].finish(1, "");
            compare(FileSearchService.status, "error");
            wait(100);
            compare(started("scan").length, 1, "a failed scan is not retried in a loop");
        }

        function test_settings_page_does_not_scan() {
            firstUse(false);
            tryCompare(FileSearchService, "status", "ready", 1000);
            compare(started("scan").length, 0);
        }

        function test_release_stops_a_scan() {
            firstUse(true);
            tryVerify(() => IoLog.running("scan").length === 1, 1000);
            let scan = IoLog.running("scan")[0];
            FileSearchService.release();
            verify(scan.killed, "asked to stop");
            compare(FileSearchService.status, "idle");
            scan.land();
            compare(FileSearchService.status, "idle", "its exit 143 is not a failure");
            // The next use reads the index again.
            let reads = IoLog.reads.length;
            FileSearchService.acquire(false);
            tryVerify(() => IoLog.reads.length > reads, 1000);
        }

        // Closed and opened again before the stopped scan's end is seen (a slow folder): its exit
        // 143 then is no failure, and the new search gets its scan.
        function test_reopened_before_a_stopped_scan_ended() {
            firstUse(true);
            tryVerify(() => IoLog.running("scan").length === 1, 1000);
            let scan = IoLog.running("scan")[0];
            FileSearchService.release();
            FileSearchService.acquire(true);
            wait(100);
            verify(scan.running && scan.killed, "still ending");
            compare(started("scan").length, 1, "no second scan while the first is there");
            scan.land();
            verify(FileSearchService.status !== "error", FileSearchService.status);
            tryCompare(FileSearchService, "status", "scanning", 1000);
            compare(started("scan").length, 2, "the new search's scan");
            IoLog.files[scene.index] = scene.indexText(["/home/u/Documents", "/home/u/Images"], ["/home/u/Documents/a.txt"]);
            IoLog.running("scan")[0].finish(0, "{}");
            tryCompare(FileSearchService, "status", "ready", 1000);
            compare(FileSearchService.files.count, 1);
        }

        function test_settings_file_read_once_files_off() {
            IoLog.files[scene.config] = JSON.stringify({ version: 1, files: false, roots: ["/data/x"] });
            FileSearchService.acquire(true);
            tryCompare(FileSearchService, "status", "off", 1000);
            compare(FileSearchService.roots, ["/data/x"]);
            compare(started("defaults").length, 0, "own folders: no defaults asked");
            compare(IoLog.reads.filter((p) => p === scene.index).length, 0, "off: the index is not read");
            compare(started("scan").length, 0);
        }

        function test_add_remove_reset_folders() {
            IoLog.files[scene.index] = scene.indexText(["/home/u/Documents", "/home/u/Images"],
                ["/home/u/Documents/a.txt", "/home/u/Images/b.png"]);
            firstUse(false);
            tryCompare(FileSearchService, "status", "ready", 1000);
            // Not a folder: refused here, no process.
            FileSearchService.addRoot("Projets");
            compare(FileSearchService.addState, "missing");
            compare(started("resolve").length, 0);
            // Checked by the script, given as one argument.
            FileSearchService.addRoot(" ~/Projets ");
            compare(FileSearchService.addState, "checking");
            let r = IoLog.running("resolve")[0];
            compare(r.command, ["python3", scene.script, "resolve", "/home/u/Projets"]);
            r.finish(0, "\"/home/u/Projets\"");
            compare(FileSearchService.addState, "");
            compare(FileSearchService.roots, ["/home/u/Documents", "/home/u/Images", "/home/u/Projets"]);
            verify(!FileSearchService.usingDefaults);
            // Folders changed while in use: a new list.
            tryVerify(() => IoLog.running("scan").length === 1, 1000);
            IoLog.running("scan")[0].finish(1, "");
            // Saved, the JSON an argument.
            tryVerify(() => started("write-config").length === 1, 1000);
            let w = started("write-config")[0];
            compare(w.command.slice(0, 4), ["python3", scene.script, "write-config", scene.config]);
            compare(JSON.parse(w.command[4]), { version: 1, files: true, roots: ["/home/u/Documents", "/home/u/Images", "/home/u/Projets"] });
            w.finish(0, "");
            // Removed: its files leave the results at once.
            FileSearchService.removeRoot("/home/u/Images");
            compare(FileSearchService.files.paths, ["/home/u/Documents/a.txt"]);
            // A folder that is not there; the message goes when the field is edited.
            FileSearchService.addRoot("/nope");
            IoLog.running("resolve")[0].finish(1, "");
            compare(FileSearchService.addState, "missing");
            FileSearchService.clearAddState();
            compare(FileSearchService.addState, "");
            // Already listed, typed either way: said, nothing asked or added.
            let resolves = started("resolve").length;
            FileSearchService.addRoot("~/Documents/");
            compare(FileSearchService.addState, "duplicate");
            compare(started("resolve").length, resolves);
            FileSearchService.addRoot("/home/u/Doc");
            IoLog.running("resolve")[0].finish(0, "\"/home/u/Documents\"");
            compare(FileSearchService.addState, "duplicate", "the script's answer, already listed");
            compare(FileSearchService.roots, ["/home/u/Documents", "/home/u/Projets"]);
            // The defaults again.
            FileSearchService.resetRoots();
            verify(FileSearchService.usingDefaults);
            tryVerify(() => started("write-config").length === 2, 1000);
            let w2 = started("write-config")[1];
            compare(JSON.parse(w2.command[4]).roots, null);
        }

        function test_no_save_before_the_file_was_read() {
            FileSearchService.removeRoot("/home/u/Documents");
            FileSearchService.resetRoots();
            wait(500);
            compare(started("write-config").length, 0);
        }

        function test_turning_off_clears_the_index_after_a_scan() {
            firstUse(true);
            tryVerify(() => IoLog.running("scan").length === 1, 1000);
            let scan = IoLog.running("scan")[0];
            FileSearchService.setFilesEnabled(false);
            verify(scan.killed, "the scan is stopped");
            compare(IoLog.running("clear").length, 0, "not before its end");
            scan.land();
            compare(IoLog.running("clear").length, 1, "then the index is removed");
            compare(IoLog.running("clear")[0].command, ["python3", scene.script, "clear", scene.index]);
            compare(FileSearchService.files.count, 0);
            compare(FileSearchService.status, "off");
            tryVerify(() => started("write-config").length === 1, 1000);
            compare(JSON.parse(started("write-config")[0].command[4]).files, false);
            // Back on: a new list.
            FileSearchService.setFilesEnabled(true);
            tryVerify(() => IoLog.running("scan").length === 1, 1000);
        }

        function test_clear_from_settings() {
            IoLog.files[scene.index] = scene.indexText(["/home/u/Documents", "/home/u/Images"], ["/home/u/Documents/a.txt"]);
            firstUse(false);
            tryCompare(FileSearchService, "status", "ready", 1000);
            FileSearchService.clearIndex();
            compare(IoLog.running("clear").length, 1);
            compare(FileSearchService.indexCount, 0);
            compare(FileSearchService.files.count, 0);
            wait(100);
            compare(started("scan").length, 0, "cleared: not made again until the next search");
        }
    }
}
