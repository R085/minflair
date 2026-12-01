import QtQuick
import QtQuick.Layouts

// Test stand-in for Minflair's SettingSegmented.
RowLayout {
    property string label: ""
    property string description: ""
    property var model: []
    property var currentValue

    signal activated(var value)

    Layout.fillWidth: true
}
