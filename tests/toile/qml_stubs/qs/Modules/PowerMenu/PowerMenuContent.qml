import QtQuick

// Test stand-in for Minflair's PowerMenuContent: a sized item that records its resets and takes the focus.
FocusScope {
    property var widget: null
    property int resets: 0
    readonly property Item initialFocusItem: field

    function resetPowerMenu() {
        resets++;
    }

    objectName: "PowerMenuContent"
    implicitWidth: 300
    implicitHeight: 120

    Item {
        id: field

        focus: true
    }
}
