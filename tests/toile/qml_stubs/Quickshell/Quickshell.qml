pragma Singleton
import QtQuick

// Test stand-in for Quickshell's Quickshell singleton (only for a file under test that imports it:
// FileSearchService): the environment the test sets, the shell's folder, the detached commands.
QtObject {
    property var environment: ({ "HOME": "/home/u", "LANG": "fr_FR.UTF-8" })
    property string shellDir: "/shell"
    property var detached: []

    function env(name) {
        return environment[name] === undefined ? "" : environment[name];
    }

    function execDetached(argv) {
        detached = detached.concat([argv]);
    }
}
