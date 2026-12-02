import QtQuick

// Test stand-in for Quickshell's NotificationUrgency enum (NotificationUrgency.Normal, ...).
QtObject {
    enum Urgency {
        Low,
        Normal,
        Critical
    }
}
