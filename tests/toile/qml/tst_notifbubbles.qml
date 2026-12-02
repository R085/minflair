import QtQuick
import QtTest
import "../../../config/quickshell/Modules/Notifications"

// NotificationBubbleStack: the queue (bubbles born from the capsule, under it, in order), the buffer
// (at most three bubbles, a bounded band, "+N" for the rest, critical ones first and never timed
// out), the exit order (one at a time, in the order they appeared), the interactions (hover pauses,
// click dismisses) and the final state at once with animations off.
Item {
    id: scene

    // The capsule, as the island's centre pill showing a notification.
    readonly property var capsule: ({ x: 770, y: 4, w: 380, h: 64 })

    width: 1920
    height: 1080

    Component {
        id: ndComponent

        // A stand-in for NotificationData: what the stack reads and calls.
        QtObject {
            property string notificationId: ""
            property bool popup: true
            property real progress: 1
            property int urgency: 1
            property real contentW: 240
            property real contentH: 56
            property var locks: ({})

            function lock(scope) {
                const l = Object.assign({}, locks);
                l[scope] = true;
                locks = l;
            }

            function unlock(scope) {
                const l = Object.assign({}, locks);
                delete l[scope];
                locks = l;
            }
        }
    }

    Component {
        id: contentComponent

        Rectangle {
            property var notifData: null

            implicitWidth: notifData ? notifData.contentW : 0
            implicitHeight: notifData ? notifData.contentH : 0
            color: "steelblue"
        }
    }

    NotificationBubbleStack {
        id: stack

        property var departures: []
        property var dismissedIds: []
        property var goneIds: []
        property int overflowClicks: 0

        width: scene.width
        height: scene.height
        capsuleRect: scene.capsule
        contentComponent: contentComponent
        openDuration: 200
        closeDuration: 120
        slideDuration: 120
        departureGap: 100
        animationsOn: true

        onDeparted: (id) => departures = departures.concat([id])
        onDismissed: (nd) => dismissedIds = dismissedIds.concat([nd.notificationId])
        onOverflowActivated: overflowClicks++
        onGone: (nd) => goneIds = goneIds.concat([nd.notificationId])
    }

    TestCase {
        id: tc

        property var made: []

        function nd(id, props) {
            const o = ndComponent.createObject(scene, Object.assign({ notificationId: id }, props || {}));
            made.push(o);
            return o;
        }

        function bubble(id) {
            // The one on screen (a folding one of the same id may still be there).
            let found = null;
            for (let i = 0; i < stack.children.length; i++) {
                const c = stack.children[i];
                if (c.objectName === "bubble_" + id && !c.leaving)
                    found = c;
            }
            return found;
        }

        function bubbleCount() {
            let n = 0;
            for (let i = 0; i < stack.children.length; i++) {
                if (stack.children[i].objectName.indexOf("bubble_") === 0)
                    n++;
            }
            return n;
        }

        function settle() {
            tryVerify(() => {
                for (let i = 0; i < stack.children.length; i++) {
                    const c = stack.children[i];
                    if ((c.objectName.indexOf("bubble") === 0) && c.busy)
                        return false;
                }
                return true;
            }, 3000);
        }

        function init() {
            stack.animationsOn = true;
            stack.suspended = false;
            stack.suspendNormal = false;
            stack.externalHover = false;
            stack.departures = [];
            stack.dismissedIds = [];
            stack.goneIds = [];
            stack.overflowClicks = 0;
        }

        function cleanup() {
            stack.clear();
            tryVerify(() => bubbleCount() === 0 && !findChild(stack, "bubbleCounter").shown, 3000);
            for (const o of made)
                o.destroy();
            made = [];
        }

        name: "NotificationBubbleStack"
        when: windowShown

        function test_a_bubble_is_born_from_the_capsule_and_hangs_under_it() {
            const a = nd("a");
            stack.push(a);
            compare(stack.count, 1);
            compare(stack.shownCount, 1);
            const b = bubble("a");
            verify(b !== null, "a bubble on screen");
            // Born from the seed: a blob inside the capsule, at its bottom centre.
            const r0 = b.currentRect;
            verify(r0.y + r0.h <= scene.capsule.y + scene.capsule.h + 1, "starts inside the capsule");
            fuzzyCompare(r0.x + r0.w / 2, 960, 1);
            tryCompare(b, "busy", true, 500);
            settle();
            const r = b.currentRect;
            compare(r.w, 240, "hugs its content");
            compare(r.h, 56);
            fuzzyCompare(r.x + r.w / 2, 960, 0.5, "centred under the capsule");
            compare(r.y, scene.capsule.y + scene.capsule.h + stack.gap, "just under the capsule");
            compare(b.contentItem.opacity, 1);
            const m = stack.maskRect;
            verify(m !== null);
            compare(m.y, r.y);
            compare(m.h, r.h);
        }

        function test_only_criticals_show_under_a_hud_window() {
            const a = nd("a");
            const b = nd("b");
            stack.push(a);
            stack.push(nd("c", { urgency: 2 }));
            stack.push(b);
            settle();
            const top = scene.capsule.y + scene.capsule.h + stack.gap;
            stack.suspendNormal = true;
            settle();
            verify(!bubble("a").shown && !bubble("b").shown, "the normal ones fold into the capsule");
            const c = bubble("c");
            verify(c.settledOpen, "the critical one stays");
            compare(c.currentRect.y, top, "and moves up to the top of the band");
            compare(stack.maskRect.y, top);
            compare(stack.maskRect.h, c.currentRect.h, "the band is the critical one alone");
            compare(stack.count, 3, "nothing left the queue");
            // A folded one's time ends: it goes, though no fold tells it.
            a.popup = false;
            tryCompare(stack, "departures", ["a"], 1000);
            tryVerify(() => bubbleCount() === 2, 2000, "its bubble went");
            stack.suspendNormal = false;
            settle();
            verify(bubble("b").settledOpen, "the normal ones come back");
            verify(c.settledOpen);
            compare(stack.maskRect.y, top);
        }

        function test_bubbles_stack_downward_in_order() {
            stack.push(nd("a"));
            stack.push(nd("b", { contentH: 70 }));
            stack.push(nd("c"));
            settle();
            const ra = bubble("a").currentRect;
            const rb = bubble("b").currentRect;
            const rc = bubble("c").currentRect;
            compare(rb.y, ra.y + ra.h + stack.gap);
            compare(rc.y, rb.y + rb.h + stack.gap);
            compare(stack.maskRect.h, rc.y + rc.h - ra.y);
        }

        function test_buffer_three_bubbles_then_a_counter() {
            for (const id of ["a", "b", "c", "d", "e"])
                stack.push(nd(id));
            compare(stack.shownCount, 3);
            compare(stack.hiddenCount, 2);
            settle();
            verify(bubble("d") === null && bubble("e") === null, "no bubble for the hidden ones");
            const counter = findChild(stack, "bubbleCounter");
            verify(counter.settledOpen, "the counter shows");
            const rc = bubble("c").currentRect;
            compare(counter.currentRect.y, rc.y + rc.h + stack.gap, "under the last bubble");
            // Its label (in EdgeMorph's scaler, inside the content's item).
            const scaler = findChild(counter, "edgeMorphScaler");
            verify(scaler.parent === counter.contentItem);
            let label = null;
            for (let i = 0; i < scaler.children.length; i++) {
                if (scaler.children[i].text !== undefined)
                    label = scaler.children[i];
            }
            compare(label.text, "+2");
            mouseClick(counter);
            compare(stack.overflowClicks, 1, "a click opens the notification centre");
        }

        function test_the_band_is_bounded() {
            // Tall contents: each bubble is capped, the band never grows past its maximum.
            for (const id of ["a", "b", "c", "d", "e", "f"])
                stack.push(nd(id, { contentH: 900, contentW: 4000 }));
            settle();
            const m = stack.maskRect;
            verify(m.h <= stack.maxBandHeight, m.h + " <= " + stack.maxBandHeight);
            verify(m.w <= stack.maxBubbleWidth, "never wider than the capsule's notification");
            compare(bubble("a").currentRect.h, stack.maxBubbleHeight);
        }

        function test_exit_order_one_at_a_time() {
            const items = ["a", "b", "c"].map((id) => nd(id));
            for (const o of items)
                stack.push(o);
            settle();
            // A burst times out at once, in any order: they leave in the order they appeared,
            // spaced.
            items[2].popup = false;
            items[0].popup = false;
            items[1].popup = false;
            compare(stack.departures, [], "not before the end of the turn");
            tryCompare(stack, "departures", ["a"], 100, "the first that appeared leaves first, at once");
            compare(stack.shownCount, 2, "the others wait their turn");
            tryCompare(stack, "departures", ["a", "b", "c"], 2000);
            tryCompare(stack, "count", 0);
            tryVerify(() => bubbleCount() === 0, 2000, "every bubble folded back and went");
            compare(stack.maskRect, null);
        }

        function test_the_others_slide_up_when_one_leaves() {
            const a = nd("a");
            stack.push(a);
            stack.push(nd("b"));
            settle();
            const top = bubble("a").currentRect.y;
            a.popup = false;
            settle();
            tryVerify(() => bubble("b").currentRect.y === top, 2000);
        }

        function test_a_hidden_one_takes_the_free_place() {
            const items = ["a", "b", "c", "d"].map((id) => nd(id));
            for (const o of items)
                stack.push(o);
            settle();
            items[0].popup = false;
            tryCompare(stack, "hiddenCount", 0);
            compare(stack.shownCount, 3);
            verify(bubble("d") !== null, "d gets a bubble");
        }

        function test_a_hidden_one_almost_done_stays_counted() {
            const items = ["a", "b", "c", "d"].map((id) => nd(id));
            for (const o of items)
                stack.push(o);
            items[3].progress = 0.1;
            items[0].popup = false;
            tryCompare(stack, "shownCount", 2);
            wait(50);
            compare(stack.shownCount, 2, "no bubble for its last instants");
            compare(stack.hiddenCount, 1);
            items[3].popup = false;
            compare(stack.hiddenCount, 0, "it times out in the counter");
        }

        function test_a_critical_one_always_gets_a_bubble() {
            const items = ["a", "b", "c", "d"].map((id) => nd(id));
            for (const o of items)
                stack.push(o);
            settle();
            stack.push(nd("crit", { urgency: 2 }));
            verify(bubble("crit") !== null, "the critical one shows at once");
            verify(bubble("a") === null, "the oldest normal one gives its place");
            compare(stack.shownCount, 3);
            compare(stack.hiddenCount, 2, "a goes back into the counter with d");
            verify(!stack.hiddenCritical);
            settle();
            const rc = bubble("c").currentRect;
            compare(bubble("crit").currentRect.y, rc.y + rc.h + stack.gap, "at the bottom of the stack");
        }

        function test_critical_ones_wait_only_behind_critical_ones() {
            for (const id of ["c1", "c2", "c3"])
                stack.push(nd(id, { urgency: 2 }));
            stack.push(nd("c4", { urgency: 2 }));
            compare(stack.shownCount, 3);
            compare(stack.hiddenCount, 1);
            verify(stack.hiddenCritical, "the counter tells a critical one waits");
            stack.remove("c2");
            tryVerify(() => bubble("c4") !== null, 1000);
            verify(!stack.hiddenCritical);
        }

        function test_hover_pauses_every_bubble() {
            const a = nd("a");
            const b = nd("b");
            stack.push(a);
            stack.push(b);
            settle();
            mouseMove(bubble("b"));
            tryVerify(() => a.locks.bubbles === true && b.locks.bubbles === true, 1000);
            const c = nd("c");
            stack.push(c);
            verify(c.locks.bubbles === true, "one that comes while hovered waits too");
            mouseMove(scene, 10, 1000);
            tryVerify(() => a.locks.bubbles === undefined && c.locks.bubbles === undefined, 2000);
            // The capsule's hover too.
            stack.externalHover = true;
            verify(a.locks.bubbles === true);
            stack.externalHover = false;
            tryVerify(() => a.locks.bubbles === undefined, 2000);
        }

        function test_click_dismisses_and_unlocks() {
            const a = nd("a");
            const b = nd("b");
            stack.push(a);
            stack.push(b);
            settle();
            mouseClick(bubble("a"));
            compare(stack.dismissedIds, ["a"]);
            compare(stack.count, 1);
            verify(a.locks.bubbles === undefined, "never left locked");
            settle();
            tryVerify(() => bubble("b").currentRect.y === scene.capsule.y + scene.capsule.h + stack.gap, 2000);
        }

        function test_remove_and_refresh() {
            const a = nd("a");
            stack.push(a);
            stack.push(nd("b"));
            a.popup = false;
            tryCompare(stack, "departures", ["a"]);
            stack.push(a);
            a.popup = true;
            compare(stack.count, 2, "back in the queue as a new one");
            stack.remove("b");
            compare(stack.count, 1);
            verify(stack.has("a") && !stack.has("b"));
        }

        function test_leaving_on_its_own_is_told_to_the_host() {
            // Shown and timed out, hidden and timed out, evicted by a critical one once timed out:
            // the host cleans each up as the capsule would. Removed or dismissed: never.
            const items = ["a", "b", "c", "d", "e"].map((id) => nd(id));
            for (const o of items)
                stack.push(o);
            items[4].popup = false;
            compare(stack.goneIds, ["e"], "a hidden one that times out");
            items[0].popup = false;
            tryCompare(stack, "goneIds", ["e", "a"], 1000, "a shown one when its turn comes");
            stack.push(nd("crit", { urgency: 2 }));
            compare(stack.shownCount, 3);
            items[1].popup = false;
            items[2].popup = false;
            stack.push(nd("crit2", { urgency: 2 }));
            verify(stack.goneIds.indexOf("b") >= 0, "evicted once timed out: b");
            stack.remove("d");
            settle();
            mouseClick(bubble("crit"));
            compare(stack.dismissedIds, ["crit"]);
            verify(stack.goneIds.indexOf("d") < 0 && stack.goneIds.indexOf("crit") < 0, "removed or dismissed: not told");
            const before = stack.goneIds.length;
            stack.clear();
            compare(stack.goneIds.length, before, "cleared: not told");
        }

        function test_born_and_gone_in_one_turn() {
            // Dismissed before its opening even started: no ghost left behind.
            stack.push(nd("a"));
            stack.remove("a");
            compare(stack.count, 0);
            tryVerify(() => bubbleCount() === 0, 1000);
            compare(stack.maskRect, null);
        }

        function test_suspended_hides_the_stack() {
            stack.push(nd("a"));
            settle();
            stack.suspended = true;
            compare(stack.maskRect, null, "a hidden stack takes no click");
            tryCompare(stack, "opacity", 0, 1000);
            verify(!stack.visible);
            stack.suspended = false;
            tryCompare(stack, "opacity", 1, 1000);
        }

        function test_no_animation_everything_at_once() {
            stack.animationsOn = false;
            const items = ["a", "b", "c", "d"].map((id) => nd(id));
            for (const o of items)
                stack.push(o);
            tryVerify(() => bubble("c") !== null && bubble("c").settledOpen, 500);
            verify(!bubble("a").busy);
            items.forEach((o) => o.popup = false);
            // d, hidden, times out in the counter: no departure of its own.
            tryCompare(stack, "departures", ["a", "b", "c"], 500);
            tryCompare(stack, "count", 0, 500);
            tryVerify(() => bubbleCount() === 0, 500);
        }
    }
}
