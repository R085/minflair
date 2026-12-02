import QtQuick

// Test stand-in for Minflair's NotificationIcon: an urgency icon without an app icon or image.
Rectangle {
    property var notifData
    property color bgColor: "transparent"
    property color iconColor: "white"
    readonly property bool hasAppIcon: !!(notifData && ((notifData.appIcon && notifData.appIcon !== "") || notifData.image))
    readonly property bool isUrgencyIcon: !hasAppIcon

    color: "red"
}
