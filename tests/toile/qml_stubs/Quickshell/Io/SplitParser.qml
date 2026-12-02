import QtQuick

// Test stand-in for Quickshell.Io's SplitParser: the test emits read(line).
QtObject {
    property string text: ""

    signal read(string data)
}
