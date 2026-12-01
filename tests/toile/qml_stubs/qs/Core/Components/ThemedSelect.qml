import QtQuick
import QtQuick.Layouts

// Test stand-in for Minflair's ThemedSelect.
Item {
    property string label: ""
    property string description: ""
    property var model: []
    property int currentIndex: 0
    property int comboWidth: 160

    signal activated(int index)

    Layout.fillWidth: true
    implicitHeight: 24
}
