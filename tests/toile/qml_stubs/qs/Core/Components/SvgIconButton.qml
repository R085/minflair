import QtQuick

// Test stand-in for Minflair's SvgIconButton.
Item {
    property string icon: ""
    property int iconSize: 16
    property bool flat: false
    property color iconColor: "white"
    property bool hovered: false

    signal clicked(var mouse)

    implicitWidth: 16
    implicitHeight: 16
}
