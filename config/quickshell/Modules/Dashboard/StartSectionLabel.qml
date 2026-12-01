import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components

// A start menu section's title, and a hint on its right.
RowLayout {
    id: label

    property string text: ""
    property string hint: ""

    Layout.fillWidth: true
    spacing: Constants.sizeSm

    ThemedText {
        text: label.text.toUpperCase()
        customSize: Constants.sizeXs + 2
        font.weight: Font.Bold
        font.letterSpacing: 0.9
        color: Theme.muted
    }

    ThemedText {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignRight
        visible: label.hint !== ""
        text: label.hint
        customSize: Constants.sizeXs + 2
        color: Theme.muted
        elide: Text.ElideRight
    }

}
