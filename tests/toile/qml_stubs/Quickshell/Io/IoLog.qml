pragma Singleton
import QtQuick

// The stand-ins' shared state: the files on "disk" (path -> text), the processes started (in order),
// what each FileView read. The test finishes a process with its exit code and output.
QtObject {
    property var files: ({})
    property var started: []
    property var reads: []

    function reset() {
        files = {};
        started = [];
        reads = [];
    }

    // The processes running now whose command has `word` as its third argument (start_search.py's
    // subcommand).
    function running(word) {
        // (A Process started again is listed again: once here.)
        return started.filter((p, i) => p.running && p.command[2] === word && started.indexOf(p) === i);
    }
}
