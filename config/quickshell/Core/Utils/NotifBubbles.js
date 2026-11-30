.pragma library
// The pure half of NotificationBubbleStack: the queue of a burst of notifications shown as bubbles
// under the island's capsule, its buffer and its exit order, with no Qt and no QML type, so that
// node can test it (tests/toile/notif_bubbles.test.mjs).
//
// The capsule keeps the first notification of a burst (NotificationService routes it there, as
// before). A notification that comes while the capsule or the stack still shows one joins the
// queue: that is the grouping window, the time a notification stays on screen, with no timer of
// its own.
//
// The queue, in order of arrival. An item is shown (a bubble) or hidden (counted in "+N"):
//   - at most `maxShown` items are shown; once shown, an item stays shown until it leaves (nothing
//     on screen is ever pushed back into the counter);
//   - a free place goes to the oldest hidden critical item, else to the oldest hidden one whose
//     time left (`remaining`, 0..1) is at least `minRemaining`: a bubble never flashes for its last
//     instants; a critical item never times out, so it always gets a place in the end;
//   - shown items are kept in the order they appeared (`shownSeq`): the stack grows downward;
//   - an item whose time is up (expired) leaves at once when hidden; when shown, it waits its turn:
//     shown items leave one at a time, in the order they appeared (`nextDeparture` / `depart`; the
//     view spaces the departures);
//   - `remove` (the user dismissed it, the app closed it) takes an item out at once, whatever its
//     place.
//
// Top-level declarations are `var` and `function` only: tests/toile/load_qmljs.mjs reads them as
// properties of a vm context. Every function returns a new state; none changes its argument.

var MAX_SHOWN = 3;
var MIN_REMAINING = 0.3;

function initialState() {
    return { items: [], seq: 0 };
}

function _copy(state) {
    return { items: state.items.map(function(it) {
        return { id: it.id, critical: it.critical, shown: it.shown, expired: it.expired, seq: it.seq,
                 shownSeq: it.shownSeq };
    }), seq: state.seq };
}

function indexOf(state, id) {
    for (var i = 0; i < state.items.length; i++) {
        if (state.items[i].id === id)
            return i;
    }
    return -1;
}

function has(state, id) {
    return indexOf(state, id) >= 0;
}

// A new notification of the burst: queued hidden, at the end (fill shows it if there is room).
// One already queued is refreshed instead.
function arrive(state, id, critical) {
    if (has(state, id))
        return refresh(state, id, critical);
    var s = _copy(state);
    s.seq += 1;
    s.items.push({ id: id, critical: !!critical, shown: false, expired: false, seq: s.seq, shownSeq: 0 });
    return s;
}

// A queued notification came again (new content, its time restarted): no longer expired; its
// urgency may have changed. Its place does not change.
function refresh(state, id, critical) {
    var i = indexOf(state, id);
    if (i < 0)
        return state;
    var s = _copy(state);
    s.items[i].expired = false;
    if (critical !== undefined)
        s.items[i].critical = !!critical;
    return s;
}

// Its time is up: hidden, it leaves at once; shown, it waits its turn to leave.
function expire(state, id) {
    var i = indexOf(state, id);
    if (i < 0)
        return state;
    var s = _copy(state);
    if (!s.items[i].shown)
        s.items.splice(i, 1);
    else
        s.items[i].expired = true;
    return s;
}

// Out at once, whatever its place.
function remove(state, id) {
    var i = indexOf(state, id);
    if (i < 0)
        return state;
    var s = _copy(state);
    s.items.splice(i, 1);
    return s;
}

// The shown items, in the order they appeared.
function shownItems(state) {
    return state.items.filter(function(it) {
        return it.shown;
    }).sort(function(a, b) {
        return a.shownSeq - b.shownSeq;
    });
}

// The next to leave: the first shown item (in the order they appeared) whose time is up, or "".
function nextDeparture(state) {
    var shown = shownItems(state);
    for (var i = 0; i < shown.length; i++) {
        if (shown[i].expired)
            return shown[i].id;
    }
    return "";
}

// The next departure, done.
function depart(state) {
    var id = nextDeparture(state);
    return id === "" ? state : remove(state, id);
}

// Shows hidden items while there is room. opts: {maxShown, minRemaining, remaining: {id: 0..1}}
// (a missing time left counts as full).
function fill(state, opts) {
    var o = opts || {};
    var maxShown = o.maxShown !== undefined ? o.maxShown : MAX_SHOWN;
    var minRemaining = o.minRemaining !== undefined ? o.minRemaining : MIN_REMAINING;
    var remaining = o.remaining || {};
    var s = null;
    var shownCount = shownItems(state).length;
    var lastShownSeq = 0;
    state.items.forEach(function(it) {
        lastShownSeq = Math.max(lastShownSeq, it.shownSeq);
    });
    while (shownCount < maxShown) {
        var cur = s || state;
        var pick = -1;
        for (var pass = 0; pass < 2 && pick < 0; pass++) {
            for (var i = 0; i < cur.items.length; i++) {
                var it = cur.items[i];
                if (it.shown || it.expired)
                    continue;
                if (pass === 0 && it.critical) {
                    pick = i;
                    break;
                }
                if (pass === 1 && !it.critical) {
                    var left = remaining[it.id];
                    if (left === undefined || left >= minRemaining) {
                        pick = i;
                        break;
                    }
                }
            }
        }
        if (pick < 0)
            break;
        if (!s)
            s = _copy(state);
        lastShownSeq += 1;
        s.items[pick].shown = true;
        s.items[pick].shownSeq = lastShownSeq;
        shownCount += 1;
    }
    return s || state;
}

// What the view draws: the shown ids in order, how many are hidden, whether a hidden one is
// critical, and the queue's length.
function summary(state) {
    var hidden = 0;
    var hiddenCritical = false;
    state.items.forEach(function(it) {
        if (!it.shown) {
            hidden += 1;
            if (it.critical)
                hiddenCritical = true;
        }
    });
    return { shown: shownItems(state).map(function(it) {
        return it.id;
    }), hidden: hidden, hiddenCritical: hiddenCritical, count: state.items.length };
}

// Where a new notification goes: the stack when the capsule or the stack already shows one, else
// the capsule (the behaviour of a single notification, unchanged).
function toStack(capsuleBusy, state) {
    return !!capsuleBusy || state.items.length > 0;
}

// The ids that left between two states (to unwatch, unlock and fold).
function removedIds(before, after) {
    return before.items.filter(function(it) {
        return !has(after, it.id);
    }).map(function(it) {
        return it.id;
    });
}

// The ids shown in `after` that were not shown in `before`, in the order they appeared.
function newlyShown(before, after) {
    var was = {};
    before.items.forEach(function(it) {
        if (it.shown)
            was[it.id] = true;
    });
    return shownItems(after).filter(function(it) {
        return !was[it.id];
    }).map(function(it) {
        return it.id;
    });
}
