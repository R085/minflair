import QtQuick

// Test stand-in for Minflair's WallpaperSelectorContent: a sized item that records its resets and takes the focus.
FocusScope {
    property var widget: null
    property int resets: 0
    readonly property Item initialFocusItem: field

    function resetWallpaperSelector() {
        resets++;
    }

    objectName: "WallpaperSelectorContent"
    implicitWidth: 600
    implicitHeight: 400

    Item {
        id: field

        focus: true
    }
}
