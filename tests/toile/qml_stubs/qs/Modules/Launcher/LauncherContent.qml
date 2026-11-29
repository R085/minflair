import QtQuick

// Test stand-in for Minflair's LauncherContent: a sized item that records its resets and takes the focus.
FocusScope {
    property var widget: null
    property int resets: 0
    readonly property Item initialFocusItem: field

    function resetLauncher() {
        resets++;
    }

    objectName: "LauncherContent"
    implicitWidth: 600
    implicitHeight: 400

    Item {
        id: field

        focus: true
    }
}
