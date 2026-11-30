pragma Singleton
import QtQuick

// Test stand-in for Minflair's HyprlandService.
QtObject {
    property bool enableAnimations: true
    property bool hyprShadow: false
    property int hyprShadowRange: 0
    // As Minflair's: the beta never writes ~/.config/hypr.
    property bool hyprConfigLocked: false
    readonly property var hyprConfigEnv: ({})

    function mayWriteHyprConfig(notify) {
        return !hyprConfigLocked;
    }

    signal windowActivated(string address)
}
