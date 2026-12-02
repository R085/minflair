pragma Singleton
import QtQuick

// Test stand-in for Minflair's SettingsService.
QtObject {
    property string barStyle: "convex"
    // Settings > Notifications: "bar" (default) or "dashes".
    property string notifProgressStyle: "bar"
}
