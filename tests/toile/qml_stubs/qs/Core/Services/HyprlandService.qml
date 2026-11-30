pragma Singleton
import QtQuick

// Test stand-in for Minflair's HyprlandService.
QtObject {
    property bool enableAnimations: true
    property bool hyprShadow: false
    property int hyprShadowRange: 0

    signal windowActivated(string address)
}
