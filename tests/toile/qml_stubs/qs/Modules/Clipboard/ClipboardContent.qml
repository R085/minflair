import QtQuick

// Test stand-in for Minflair's ClipboardContent: a sized item that records its resets and takes the focus.
FocusScope {
    property var widget: null
    property int resets: 0
    readonly property Item initialFocusItem: field

    function resetClipboard() {
        resets++;
    }

    objectName: "ClipboardContent"
    implicitWidth: 600
    implicitHeight: 400

    Item {
        id: field

        focus: true
    }
}
