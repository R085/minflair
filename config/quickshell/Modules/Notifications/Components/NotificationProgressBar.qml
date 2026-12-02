import QtQuick
import qs.Core
import qs.Core.Components

// The time a notification has left, as a row of short dashes (about one per second) that go out
// one by one (perf audit 2). It changes once per step, never at the screen's rate: the surface
// under it redraws a few times per notification, not 60 times a second.
Item {
    id: progressTrack

    property var notifData
    readonly property int steps: notifData && notifData.progressSteps > 0 ? notifData.progressSteps : 1
    readonly property int lit: {
        if (!notifData)
            return 0;

        if (notifData.stepsLeft !== undefined)
            return notifData.stepsLeft;

        let p = Math.max(0, Math.min(1, notifData.progress));
        return p <= 0 ? 0 : Math.max(1, Math.ceil(p * steps - 0.1));
    }
    readonly property real gap: Constants.size2Xs

    height: Constants.size3Xs
    visible: notifData && notifData.summary !== "Volume" && notifData.summary !== "Brightness" && notifData.summary !== "Microphone"

    Repeater {
        model: progressTrack.steps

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
