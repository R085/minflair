import QtQuick
import qs.Core
import qs.Core.Services

// Minflair's notification bubbles under a bar's capsule: the shared NotificationBubbleStack with
// the shell's theme, durations and notification content, registered with NotificationService
// (`bubbleHost`) while `active`. Each bar style that has a top capsule (Island, Convex) holds one
// and gives it only its capsule's geometry and states; the queue, the buffer and the exit order
// are the stack's (NotifBubbles.js).
NotificationBubbleStack {
    id: root

    property var notificationService: null
    // This bar style is the one on screen: the service sends it the bursts.
    property bool active: true

    function _register() {
        if (!notificationService)
            return;
        if (active) {
            notificationService.bubbleHost = root;
            return;
        }
        if (notificationService.bubbleHost === root)
            notificationService.bubbleHost = null;
        // Another style took over (or none): what this one still shows goes.
        root.clear();
    }

    gap: Constants.sizeXs
    minBubbleWidth: Constants.size5Xl * 4
    minBubbleHeight: Constants.islandBarHeight
    maxBubbleHeight: Constants.size5Xl * 2
    bubbleRadius: Constants.sizeXl
    seedSize: Constants.islandBarHeight
    counterHeight: Constants.size2Xl + Constants.size2Xs
    animationsOn: Constants.durationFactor > 0
    openDuration: Constants.animExpressive
    closeDuration: Constants.animNormal
    slideDuration: Constants.animNormal
    departureGap: Constants.animFast
    counterColor: Theme.fg
    alertColor: Theme.accentComplementary
    fontFamily: Constants.fontFamily
    counterFontSize: Constants.sizeSm
    backgroundComponent: plainBackground
    contentComponent: notificationContent
    onActiveChanged: _register()
    onNotificationServiceChanged: _register()
    Component.onCompleted: _register()
    Component.onDestruction: {
        if (notificationService && notificationService.bubbleHost === root)
            notificationService.bubbleHost = null;
    }
    onDismissed: (nd) => {
        // As a click on the capsule: a closed or transient one leaves the history too.
        if (nd && notificationService && (nd.closed || nd.isTransient))
            notificationService.dismissNotification(nd.notificationId);
    }
    onOverflowActivated: AppState.openWidget("notificationsCenter")

    Component {
        id: plainBackground

        Rectangle {
            color: Theme.bg
            antialiasing: true
        }
    }

    Component {
        id: notificationContent

        Item {
            id: contentRoot

            property var notifData: null

            implicitWidth: delegateContent.implicitWidth
            // As the capsule's notification (BaseNotifLayer.notifH).
            implicitHeight: Math.max(delegateContent.implicitHeight + Constants.sizeSm * 2 + 4, Constants.islandBarHeight)

            NotificationDelegateContent {
                id: delegateContent

                anchors.fill: contentRoot
                notifData: contentRoot.notifData
            }
        }
    }
}
