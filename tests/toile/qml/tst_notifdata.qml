import QtQuick
import QtTest
import qs.Testing

// The real NotificationData (Core/Services): a notification's time runs out on a timer, and its
// time left (`progress`) moves in steps of about a second, plus once at every pause, never at the
// screen's rate (perf audit 2). Hovering (lock) pauses the count, leaving (unlock) resumes it.
Item {
    id: scene

    Component {
        id: ndComponent

        NotificationData {
        }
    }

    TestCase {
        name: "NotificationData"
        when: windowShown

        function make(summary) {
            const nd = createTemporaryObject(ndComponent, scene, { summary: summary, popup: true });
            verify(nd !== null);
            nd.startProgress();
            return nd;
        }

        function test_steps_not_frames() {
            const nd = make("Bench");
            compare(nd.durationMs, 5000);
            compare(nd.progressSteps, 5);
            compare(nd.stepsLeft, 5);
            verify(nd.counting);
            let changes = 0;
            const spy = function() { changes++; };
            nd.progressChanged.connect(spy);
            tryVerify(() => nd.stepsLeft === 4, 1500, "a step went out after about a second");
            verify(nd.timeLeft() > 0.6 && nd.timeLeft() <= 0.82, "time left " + nd.timeLeft());
            wait(300);
            verify(changes <= 2, "progress moved " + changes + " times, not every frame");
            nd.progressChanged.disconnect(spy);
            nd.close();
            verify(!nd.counting);
        }

        function test_lock_pauses_and_unlock_resumes() {
            const nd = make("Bench");
            wait(200);
            nd.lock("hover");
            verify(!nd.counting);
            const left = nd.progress;
            fuzzyCompare(left, nd.timeLeft(), 1e-9);
            verify(left < 1 && left > 0.85, "exact at the pause: " + left);
            wait(400);
            compare(nd.timeLeft(), left, "paused");
            verify(nd.popup);
            nd.unlock("hover");
            verify(nd.counting);
            verify(nd.timeLeft() <= left);
            nd.close();
        }

        function test_time_up_hides_the_popup() {
            const nd = make("Volume");      // 1.5 s, no bar
            compare(nd.durationMs, 1500);
            verify(nd.popup);
            tryVerify(() => !nd.popup, 2500, "gone when its time is up");
            compare(nd.progress, 0);
            compare(nd.stepsLeft, 0);
            verify(!nd.counting);
        }

        function test_a_locked_one_stays_after_its_time() {
            const nd = make("Volume");
            nd.lock("hover");
            wait(1800);
            verify(nd.popup, "held while hovered");
            nd.unlock("hover");
            tryVerify(() => !nd.popup, 2500, "then its time left runs out");
        }
    }
}
