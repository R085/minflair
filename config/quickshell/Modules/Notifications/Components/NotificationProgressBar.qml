import QtQuick
import qs.Core
import qs.Core.Components
import qs.Core.Services

// The time a notification has left, in one of two styles (Settings > Notifications,
// SettingsService.notifProgressStyle):
// - "bar" (the default): a continuous bar that shortens from the right. It changes only when its
//   end moves by a device pixel: a one-shot-per-pixel timer (about 15 ms for a 5 s bubble 330 px
//   wide, 30 ms for 10 s), never an animation at the screen's rate (perf audit 2: the surface
//   under a bubble redraws with it). Paused, ended or hidden: no timer.
// - "dashes": a row of short dashes, about one per second (NotificationData.progressSteps), that
//   go out one by one: the surface redraws a few times per notification.
// NotificationData counts the time (timeLeft(), `counting`, `progress` at every pause and step).
Item {
    id: progressTrack

    property var notifData
    readonly property bool dashes: SettingsService.notifProgressStyle === "dashes"
    readonly property int steps: notifData && notifData.progressSteps > 0 ? notifData.progressSteps : 1
    readonly property int lit: notifData ? notifData.stepsLeft : 0
    readonly property real gap: Constants.size2Xs
    // The bar: its length in device pixels, and whether it follows the count now.
    readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
    readonly property real devicePx: Math.max(1, progressTrack.width * progressTrack.dpr)
    readonly property bool running: !progressTrack.dashes && progressTrack.visible && progressTrack.width > 0 && !!progressTrack.notifData && progressTrack.notifData.counting === true
    // Time left, 1..0, as the bar draws it: whole device pixels while it runs, else the data's.
    property real shown: 1

    function _sync() {
        const d = progressTrack.notifData;
        if (!d) {
            progressTrack.shown = 0;
            return ;
        }
        const t = progressTrack.running && typeof d.timeLeft === "function" ? d.timeLeft() : Math.max(0, Math.min(1, d.progress));
        progressTrack.shown = Math.round(t * progressTrack.devicePx) / progressTrack.devicePx;
    }

    height: Constants.size3Xs
    visible: notifData && notifData.summary !== "Volume" && notifData.summary !== "Brightness" && notifData.summary !== "Microphone"
    onRunningChanged: progressTrack._sync()
    onDevicePxChanged: progressTrack._sync()
    onNotifDataChanged: progressTrack._sync()
    Component.onCompleted: progressTrack._sync()

    // At a pause, a resume, the end: the data's exact value (`progress` changes then).
    Connections {
        function onProgressChanged() {
            if (!progressTrack.running)
                progressTrack._sync();

        }

        target: progressTrack.dashes ? null : progressTrack.notifData
        ignoreUnknownSignals: true
    }

    // One device pixel of the bar's length per tick.
    Timer {
        interval: progressTrack.notifData ? Math.max(16, Math.round(progressTrack.notifData.durationMs / progressTrack.devicePx)) : 16
        repeat: true
        running: progressTrack.running
        onTriggered: progressTrack._sync()
    }

    Rectangle {
        objectName: "notifProgressBar"
        visible: !progressTrack.dashes
        anchors.fill: parent
        radius: height / 2
        color: Theme.bgSecondary

        Rectangle {
            objectName: "notifProgressFill"
            height: parent.height
            radius: height / 2
            color: Theme.accent
            width: parent.width * progressTrack.shown
        }

    }

    Repeater {
        model: progressTrack.dashes ? progressTrack.steps : 0

        delegate: Rectangle {
            required property int index

            x: index * (width + progressTrack.gap)
            width: Math.max(0, (progressTrack.width - (progressTrack.steps - 1) * progressTrack.gap) / progressTrack.steps)
            height: progressTrack.height
            radius: height / 2
            color: index < progressTrack.lit ? Theme.accent : Theme.bgSecondary
        }

    }

}
