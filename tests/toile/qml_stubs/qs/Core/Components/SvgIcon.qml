import QtQuick

// Test stand-in for Minflair's SvgIcon: its size, and the icon it was asked for.
Item {
    property string icon: ""
    property int iconSize: 16
    property bool flat: false
    property color iconColor: "white"

    implicitWidth: iconSize
    implicitHeight: iconSize
}
