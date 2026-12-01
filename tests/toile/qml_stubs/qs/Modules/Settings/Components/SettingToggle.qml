import QtQuick
import QtQuick.Layouts

// Test stand-in for Minflair's SettingToggle: `toggled` is the user's click.
RowLayout {
    property string label: ""
    property string description: ""
    property bool checked: false

    signal toggled(bool checked)

    Layout.fillWidth: true
}
