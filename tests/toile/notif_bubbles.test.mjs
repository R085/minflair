// Unit tests for config/quickshell/Core/Utils/NotifBubbles.js, the queue of the notification
// bubbles under the island's capsule: routing, buffer, exit order.
// Run: node --test tests/toile/
import { test } from "node:test";
import assert from "node:assert/strict";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { loadQmlJs } from "./load_qmljs.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const B = loadQmlJs(join(root, "config/quickshell/Core/Utils/NotifBubbles.js"));

const plain = (v) => JSON.parse(JSON.stringify(v));
const view = (s) => plain(B.summary(s));

function burst(ids, criticals = []) {
    let s = B.initialState();
    for (const id of ids)
        s = B.arrive(s, id, criticals.includes(id));
    return s;
}

test("routing_single_goes_to_the_capsule", () => {
    const s = B.initialState();
    assert.equal(B.toStack(false, s), false, "nothing on screen: the capsule, as before");
    assert.equal(B.toStack(true, s), true, "the capsule shows one: the stack");
    assert.equal(B.toStack(false, B.arrive(s, "a", false)), true, "the stack shows one: the stack");
});

test("a_critical_one_queued_with_others_shows_first", () => {
    assert.deepEqual(view(B.fill(burst(["a", "b", "c", "crit"], ["crit"]))).shown, ["crit", "a", "b"]);
});

test("arrivals_queue_hidden_until_fill", () => {
    let s = burst(["a", "b"]);
    assert.deepEqual(view(s), { shown: [], hidden: 2, hiddenCritical: false, count: 2 });
    s = B.fill(s);
    assert.deepEqual(view(s), { shown: ["a", "b"], hidden: 0, hiddenCritical: false, count: 2 });
});

test("arrive_twice_keeps_one_item", () => {
    let s = B.fill(burst(["a", "b"]));
    s = B.arrive(s, "a", false);
    assert.equal(view(s).count, 2);
    assert.deepEqual(view(s).shown, ["a", "b"]);
});

test("buffer_caps_the_shown_bubbles_and_counts_the_rest", () => {
    const s = B.fill(burst(["a", "b", "c", "d", "e"]), { maxShown: 3 });
    assert.deepEqual(view(s), { shown: ["a", "b", "c"], hidden: 2, hiddenCritical: false, count: 5 });
    assert.equal(B.fill(s, { maxShown: 3 }), s, "full: nothing changes");
});

test("the_default_cap_is_three", () => {
    assert.equal(B.MAX_SHOWN, 3);
    assert.deepEqual(view(B.fill(burst(["a", "b", "c", "d"]))).shown, ["a", "b", "c"]);
});

test("exit_order_is_the_order_of_appearance", () => {
    let s = B.fill(burst(["a", "b", "c"]));
    // All three expire at once (one burst): they still leave one at a time, a first.
    s = B.expire(B.expire(B.expire(s, "c"), "a"), "b");
    assert.deepEqual(view(s).shown, ["a", "b", "c"], "expired shown items wait their turn");
    const order = [];
    while (B.nextDeparture(s) !== "") {
        order.push(B.nextDeparture(s));
        s = B.depart(s);
    }
    assert.deepEqual(order, ["a", "b", "c"]);
    assert.equal(view(s).count, 0);
});

test("a_live_item_never_blocks_a_later_expired_one", () => {
    // A critical item stays; the normal one after it still leaves.
    let s = B.fill(burst(["crit", "b"], ["crit"]));
    s = B.expire(s, "b");
    assert.equal(B.nextDeparture(s), "b");
    s = B.depart(s);
    assert.deepEqual(view(s).shown, ["crit"]);
    assert.equal(B.nextDeparture(s), "");
    assert.equal(B.depart(s), s, "nothing to leave: unchanged");
});

test("hidden_expired_items_leave_at_once", () => {
    let s = B.fill(burst(["a", "b", "c", "d", "e"]));
    s = B.expire(s, "e");
    assert.deepEqual(view(s), { shown: ["a", "b", "c"], hidden: 1, hiddenCritical: false, count: 4 });
    assert.equal(B.nextDeparture(s), "", "a hidden item never waits for a departure");
});

test("a_departure_frees_a_place_for_the_next_hidden_one", () => {
    let s = B.fill(burst(["a", "b", "c", "d", "e"]));
    s = B.fill(B.depart(B.expire(s, "a")));
    assert.deepEqual(view(s), { shown: ["b", "c", "d"], hidden: 1, hiddenCritical: false, count: 4 });
});

test("critical_items_take_a_free_place_first", () => {
    // The view fills after every arrival.
    let s = B.initialState();
    for (const id of ["a", "b", "c", "d"])
        s = B.fill(B.arrive(s, id, false));
    s = B.fill(B.depart(B.expire(s, "a")));
    assert.deepEqual(view(s).shown, ["b", "c", "d"]);
    s = B.fill(B.arrive(s, "e", false));
    s = B.fill(B.arrive(B.remove(s, "e"), "crit", true));
    assert.deepEqual(view(s).shown, ["c", "d", "crit"], "full: the oldest normal one gives its place");
    assert.deepEqual(view(s), { shown: ["c", "d", "crit"], hidden: 1, hiddenCritical: false, count: 4 });
});

test("a_critical_one_always_gets_a_bubble", () => {
    let s = B.initialState();
    for (const id of ["a", "b", "c", "d", "crit"])
        s = B.fill(B.arrive(s, id, id === "crit"));
    assert.deepEqual(view(s), { shown: ["b", "c", "crit"], hidden: 2, hiddenCritical: false, count: 5 },
                     "a goes back into the counter, the critical one shows at the bottom");
    // a, back in the counter, comes back when a place frees (its time left allows it).
    s = B.fill(B.depart(B.expire(s, "b")));
    assert.deepEqual(view(s).shown, ["c", "crit", "a"]);
});

test("a_displaced_expired_bubble_just_leaves", () => {
    let s = B.fill(burst(["a", "b", "c"]));
    s = B.expire(s, "a");
    s = B.fill(B.arrive(s, "crit", true));
    assert.deepEqual(view(s), { shown: ["b", "c", "crit"], hidden: 0, hiddenCritical: false, count: 3 });
});

test("critical_ones_wait_only_behind_critical_ones", () => {
    let s = B.initialState();
    for (const id of ["c1", "c2", "c3", "c4"])
        s = B.fill(B.arrive(s, id, true));
    assert.deepEqual(view(s), { shown: ["c1", "c2", "c3"], hidden: 1, hiddenCritical: true, count: 4 },
                     "the band's height holds even for critical ones");
    s = B.fill(B.remove(s, "c2"));
    assert.deepEqual(view(s).shown, ["c1", "c3", "c4"]);
});

test("unshown_ids_for_the_view", () => {
    let before = B.initialState();
    for (const id of ["a", "b", "c"])
        before = B.fill(B.arrive(before, id, false));
    const after = B.fill(B.arrive(before, "crit", true));
    assert.deepEqual(plain(B.unshownIds(before, after)), ["a"]);
    assert.deepEqual(plain(B.removedIds(before, after)), []);
    assert.deepEqual(plain(B.newlyShown(before, after)), ["crit"]);
});

test("a_bubble_never_flashes_for_its_last_instants", () => {
    let s = B.fill(burst(["a", "b", "c", "d", "e"]));
    s = B.depart(B.expire(s, "a"));
    s = B.fill(s, { remaining: { d: 0.1, e: 0.8 } });
    assert.deepEqual(view(s).shown, ["b", "c", "e"], "d, almost done, stays in the counter");
    s = B.fill(B.depart(B.expire(s, "b")), { remaining: { d: 0.05 } });
    assert.deepEqual(view(s).shown, ["c", "e"], "still no place for d");
    assert.equal(view(s).hidden, 1);
    s = B.expire(s, "d");
    assert.equal(view(s).hidden, 0, "then it times out in the counter");
});

test("remove_takes_out_any_item_at_once", () => {
    let s = B.fill(burst(["a", "b", "c", "d"]));
    s = B.remove(s, "b");
    assert.deepEqual(view(s), { shown: ["a", "c"], hidden: 1, hiddenCritical: false, count: 3 });
    s = B.remove(s, "d");
    assert.equal(view(s).hidden, 0);
    assert.equal(B.remove(s, "zz"), s, "an unknown id: unchanged");
});

test("refresh_brings_an_expired_item_back", () => {
    let s = B.fill(burst(["a", "b"]));
    s = B.refresh(B.expire(s, "a"), "a");
    assert.equal(B.nextDeparture(s), "", "updated before its turn: it stays");
    s = B.refresh(s, "b", true);
    assert.equal(s.items[1].critical, true, "its urgency follows");
    assert.equal(B.refresh(s, "zz"), s);
});

test("revealed_items_go_to_the_bottom_of_the_stack", () => {
    let s = B.fill(burst(["a", "b", "c", "d"]));
    s = B.fill(B.depart(B.expire(s, "a")));
    s = B.arrive(s, "e", false);
    s = B.fill(B.depart(B.expire(s, "b")));
    assert.deepEqual(view(s).shown, ["c", "d", "e"]);
});

test("functions_never_change_their_argument", () => {
    const s = B.fill(burst(["a", "b", "c", "d"]));
    const frozen = JSON.stringify(s);
    B.arrive(s, "x", true);
    B.expire(s, "a");
    B.remove(s, "b");
    B.depart(B.expire(s, "a"));
    B.fill(B.remove(s, "a"));
    B.refresh(s, "a", true);
    assert.equal(JSON.stringify(s), frozen);
});

test("diffs_for_the_view", () => {
    const before = B.fill(burst(["a", "b", "c", "d"]));
    const after = B.fill(B.depart(B.expire(before, "a")));
    assert.deepEqual(plain(B.removedIds(before, after)), ["a"]);
    assert.deepEqual(plain(B.newlyShown(before, after)), ["d"]);
});

test("the_convex_notch_capsule_is_its_body", () => {
    // The notch of the Convex bar: 412 wide with 18 px flares, 76 high (a notification in it).
    assert.deepEqual(plain(B.notchCapsule(754, 412, 76, 18)), { x: 772, y: 0, w: 376, h: 76 });
    assert.deepEqual(plain(B.notchCapsule(10, 20, -1, 18)), { x: 28, y: 0, w: 0, h: 0 }, "never negative");
    assert.deepEqual(plain(B.notchCapsule(100, 200, 40, 0)), { x: 100, y: 0, w: 200, h: 40 });
});
