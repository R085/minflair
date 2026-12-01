import QtQuick
import QtQuick.Layouts

// Test stand-in for Minflair's SettingRowTemplate (label, description, then the control).
RowLayout {
    property string label: ""
    property string description: ""

    Layout.fillWidth: true
}
