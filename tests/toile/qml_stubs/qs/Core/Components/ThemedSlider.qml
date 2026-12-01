import QtQuick

// Test stand-in for Minflair's ThemedSlider: a test sets `pressed` and emits `moved`.
Item {
    property real from: 0
    property real to: 100
    property real stepSize: 1
    property real value: 0
    property bool showValue: true
    property bool pressed: false

    signal moved(real val)

    implicitWidth: 100
    implicitHeight: 20
}
