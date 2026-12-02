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

    // The capsule's cleanup (BaseNotifLayer.dismissActiveNotifications): a notification that was
    // closed, or a transient one, leaves the history and is destroyed. After the current turn: the
    // stack is still changing.
    function _cleanUp(nd) {
        if (!nd || !notificationService || !(nd.closed || nd.isTransient))
            return;
        const service = notificationService;
        const id = nd.notificationId;
        Qt.callLater(() => service.dismissNotification(id));
    }

    // Hovering the bubbles pauses the capsule's notification too (hovering the capsule already
    // pauses the bubbles).
    property var _capsuleLocked: null
    readonly property var capsuleNotifData: (notificationService && notificationService.activeList && notificationService.activeList.count > 0) ? notificationService.activeList.get(0).notifData : null

    function _syncCapsuleLock() {
        const want = root.hovered ? root.capsuleNotifData : null;
        if (want === root._capsuleLocked)
            return;
        if (root._capsuleLocked)
            root._capsuleLocked.unlock(root.lockScope);
        root._capsuleLocked = want;
        if (want)
            want.lock(root.lockScope);
    }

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
    alertColor: Theme.danger
    fontFamily: Constants.fontFamily
    counterFontSize: Constants.sizeSm
    backgroundComponent: plainBackground
    contentComponent: notificationContent
    onActiveChanged: _register()
    onNotificationServiceChanged: _register()
    Component.onCompleted: _register()
    Component.onDestruction: {
        if (_capsuleLocked)
            _capsuleLocked.unlock(lockScope);
        if (notificationService && notificationService.bubbleHost === root)
            notificationService.bubbleHost = null;
    }
    // As on the capsule, whether the user dismissed it or it left on its own.
    onDismissed: (nd) => _cleanUp(nd)
    onGone: (nd) => _cleanUp(nd)
    onHoveredChanged: _syncCapsuleLock()
    onCapsuleNotifDataChanged: _syncCapsuleLock()
    onOverflowActivated: AppState.openWidget("notificationsCenter")

    Component {
        id: plainBackground

        // Over the windows: the outline (Constants.strokeHair, inside the clip); a critical one is
        // tinted and edged with Theme.danger (its icon and title too: NotificationDelegateContent).
        Rectangle {
            property bool critical: false

            color: critical ? Qt.tint(Theme.bg, Theme.bgDanger) : Theme.bg
            border.width: critical ? Constants.strokeFocus : Constants.strokeHair
            border.color: critical ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.7) : Theme.outline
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
