import QtQuick

// Test stand-in for Minflair's ThemedText: a Text sized by customSize.
Text {
    property int customSize: 12

    font.pixelSize: customSize
}
