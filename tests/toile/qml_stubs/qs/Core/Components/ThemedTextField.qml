import QtQuick
import QtQuick.Layouts

// Test stand-in for Minflair's ThemedTextField: a TextInput behind `textField`.
Item {
    property alias text: input.text
    property alias textField: input
    property string placeholderText: ""

    signal editingFinished()

    Layout.fillWidth: true
    implicitWidth: 200
    implicitHeight: 24

    TextInput {
        id: input

        anchors.fill: parent
    }
}
