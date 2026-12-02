pragma Singleton
import QtQuick

// Test stand-in for Minflair's SettingsService.
QtObject {
    property string barStyle: "convex"
    property real fontScale: 1
    // Settings > Notifications: "bar" (default) or "dashes".
    property string notifProgressStyle: "bar"
}
