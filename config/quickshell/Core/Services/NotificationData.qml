import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import qs.Core
import qs.Core.Services

QtObject {
    id: root

    property Notification notification
    property string notificationId
    property string summary: ""
    property string body: ""
    property string appName: "System"
    property string appIcon: ""
    property string image: ""
    property int urgency: NotificationUrgency.Normal
    property double timestamp: new Date().getTime()
    property bool popup: true
    property bool isDnd: false
    property bool closed: false
    property bool isTransient: summary === "Volume" || summary === "Brightness" || summary === "Microphone" || summary === "Power Menu" || body.includes("Taking shot in")
    // Time left, 1..0, in steps (perf audit 2): a timer ends the notification; `progress` moves
    // once per step (`progressSteps` of about a second each) and exactly at a pause, never at the
    // screen's rate. timeLeft() reads the exact value: the continuous bar under a bubble reads it
    // once per device pixel it shortens by, the dashes follow `stepsLeft`
    // (NotificationProgressBar).
    property real progress: 1
    readonly property int durationMs: {
        if (root.summary === "Power Menu")
            return 10000;

        if (root.summary === "Volume" || root.summary === "Brightness" || root.summary === "Microphone")
            return 1500;

        return 5000;
    }
    readonly property int progressSteps: Math.max(1, Math.round(durationMs / 1000))
    // The steps still lit (the indicator under a bubble): all at the start, the last one until the end.
    readonly property int stepsLeft: progress <= 0 ? 0 : Math.max(1, Math.ceil(progress * progressSteps - 0.1))
    // The time left when the count (re)started, and when (Date.now(); 0: not counting).
    property real _leftMs: durationMs
    property real _since: 0
    property bool _paused: false
    property var locks: ({
    })
    readonly property bool isLocked: Object.keys(locks).length > 0
    readonly property bool isObscured: {
        let isIslandHostPopup = AppState.isWidgetOpen("dashboard") || AppState.isWidgetOpen("controlCenter") || AppState.isWidgetOpen("music") || AppState.isWidgetOpen("launcher") || AppState.isWidgetOpen("clipboard") || AppState.isWidgetOpen("wallpaper");
        if (SettingsService.barIslandMode)
            return isIslandHostPopup || AppState.isIslandOpen;

        if (SettingsService.barConvexMode)
            return AppState.isWidgetOpen("music") || AppState.isConvexOpen;

        return false;
    }
    readonly property bool counting: root.expiry.running

    property Timer expiry: Timer {
        repeat: false
        onTriggered: {
            root._stopCount();
            root._leftMs = 0;
            root.progress = 0;
            if (!root.isLocked)
                root.popup = false;

        }
    }

    // One-shot, re-armed at the next step's boundary while counting.
    property Timer stepTimer: Timer {
        repeat: false
        onTriggered: {
            root.progress = root.timeLeft();
            root._armStep();
        }
    }

    readonly property Connections
    conn: Connections {
        function onClosed() {
            root.close();
        }

        function onSummaryChanged() {
            root.summary = root.notification.summary;
            root.startProgress();
        }

        function onBodyChanged() {
            root.body = root.notification.body;
            root.startProgress();
        }

        function onAppIconChanged() {
            root.appIcon = root.notification.appIcon;
        }

        function onAppNameChanged() {
            root.appName = root.notification.appName;
        }

        function onImageChanged() {
            root.image = root.notification.image;
        }

        function onUrgencyChanged() {
            root.urgency = root.notification.urgency;
            root.startProgress();
        }

        target: root.notification
    }

    function timeLeft() {
        let left = root._since > 0 ? root._leftMs - (Date.now() - root._since) : root._leftMs;
        return Math.max(0, Math.min(1, left / root.durationMs));
    }

    // The next time the steps shown change (stepsLeft: a step goes out a tenth of a step early, so
    // a coarse timer that fires a little early never leaves it lit for one more step).
    function _armStep() {
        if (!root.expiry.running)
            return ;

        let step = root.durationMs / root.progressSteps;
        let left = root._leftMs - (Date.now() - root._since);
        let k = Math.ceil(left / step - 0.1) - 1;
        if (k < 1)
            return ;

        root.stepTimer.interval = Math.max(1, Math.round(left - (k + 0.1) * step));
        root.stepTimer.restart();
    }

    function _runCount() {
        root._paused = false;
        root._since = Date.now();
        root.progress = root.timeLeft();
        root.expiry.interval = Math.max(1, Math.round(root._leftMs));
        root.expiry.restart();
        root._armStep();
    }

    function _stopCount() {
        root.expiry.stop();
        root.stepTimer.stop();
        root._since = 0;
        root._paused = false;
    }

    function startProgress() {
        if (popup && (!isDnd || urgency === 2) && !closed && urgency !== 2 && !isObscured && !isLocked) {
            root._stopCount();
            root._leftMs = root.durationMs;
            root._runCount();
        }
    }

    function lock(item) {
        let key = typeof item === "string" ? item : "default";
        let newLocks = Object.assign({
        }, locks);
        newLocks[key] = true;
        locks = newLocks;
        if (root.expiry.running) {
            let left = root._leftMs - (Date.now() - root._since);
            root._stopCount();
            root._leftMs = Math.max(1, left);
            root._paused = true;
            root.progress = root.timeLeft();
        }
    }

    function unlock(item) {
        let key = typeof item === "string" ? item : "default";
        let newLocks = Object.assign({
        }, locks);
        delete newLocks[key];
        locks = newLocks;
        if (Object.keys(newLocks).length === 0 && popup && !root.closed && urgency !== 2 && !isObscured) {
            if (root._paused) {
                root._runCount();
            } else if (!root.expiry.running && progress > 0) {
                root._leftMs = root.durationMs;
                root._runCount();
            }
        }
    }

    function close() {
        if (closed)
            return ;

        closed = true;
        popup = false;
        locks = ({
        });
        root._stopCount();
        if (notification)
            notification.dismiss();

    }

    onIsObscuredChanged: {
        if (!isObscured) {
            startProgress();
        } else {
            if (root.expiry.running) {
                root._stopCount();
                root._leftMs = root.durationMs;
                progress = 1;
            }
        }
    }
    Component.onCompleted: {
        if (notification) {
            notificationId = notification.id;
            summary = notification.summary;
            body = notification.body;
            appIcon = notification.appIcon;
            appName = notification.appName;
            image = notification.image;
            urgency = notification.urgency;
        }
        startProgress();
    }
}
