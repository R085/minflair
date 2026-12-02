import QtQuick

// Test stand-in for Quickshell's Notification: what NotificationData reads.
QtObject {
    property int id: 0
    property string summary: ""
    property string body: ""
    property string appName: ""
    property string appIcon: ""
    property string image: ""
    property int urgency: 1

    signal closed()

    function dismiss() {
    }
}
