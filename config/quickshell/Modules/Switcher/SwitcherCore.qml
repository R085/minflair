import QtQuick
import qs.Core.Services
import "switcher.js" as Sw

// The Alt + Tab switcher's logic (retours-4 L1), without a window: what Switcher.qml's sockets and
// SwitcherPanel's keys and clicks do (switcher.js), the list asked once per opening (toile's
// `windows`; without toile, with a toile too old to have it, or when it does not answer, Hyprland's
// clients through `wantsClients`), and the window shown (toile's `show`; without toile, with a toile
// too old to have it, or for a window toile does not know, `focusFallback`). Nothing runs while it
// is closed.
Item {
    id: core

    property var _state: Sw.initial()
    // toile's `windows` gets this long before Hyprland's clients are asked as well (the first list
    // to come is the one shown): a busy toile never leaves an empty switcher for ToileIpc's 2 s.
    readonly property int toileWaitMs: 400
    // Open (the keyboard is the switcher's from here: ALT's release must reach it), and drawn at
    // once: a placeholder card until the list comes.
    readonly property bool active: _state.phase === "open"
    readonly property bool shown: active
    readonly property bool loading: active && _state.list === null
    readonly property var windows: _state.list !== null ? _state.list : []
    readonly property int index: _state.index
    property int _clientsAsked: -1

    // Asks Switcher.qml for `hyprctl clients -j`, answered by clientsListed(seq, text).
    signal wantsClients(int seq)
    // A window to focus by Hyprland itself (no toile, or toile does not know it).
    signal focusFallback(string address)

    function next() {
        core._apply(Sw.open(core._state, 1, Date.now()));
    }

    function prev() {
        core._apply(Sw.open(core._state, -1, Date.now()));
    }

    // Moves inside an open switcher only (keys); never opens it.
    function move(dir) {
        core._apply(Sw.move(core._state, dir));
    }

    function release() {
        core._apply(Sw.release(core._state, Date.now()));
    }

    function commit() {
        core._apply(Sw.commit(core._state));
    }

    function cancel() {
        core._apply(Sw.cancel(core._state));
    }

    function choose(i) {
        core._apply(Sw.choose(core._state, i));
    }

    function clientsListed(seq, text) {
        let list = Sw.fromHyprClients(text);
        core._apply(Sw.listed(core._state, seq, list !== null ? list : []));
    }

    function _apply(r) {
        core._state = r.state;
        if (r.fetch)
            core._fetch(r.state.seq);

        if (r.show !== null)
            core._show(r.show);

    }

    // Without toile, or with an older one that has no `windows` (it says once that it is not up to
    // date): Hyprland's clients at once.
    function _fetch(seq) {
        if (!ToileService.available || !ToileService.need("windows")) {
            core._askClients(seq);
            return ;
        }
        toileWait.seq = seq;
        toileWait.restart();
        ToileService.windows(function(list) {
            if (seq === toileWait.seq)
                toileWait.stop();

            if (list === null)
                core._askClients(seq);
            else
                core._apply(Sw.listed(core._state, seq, list));
        });
    }

    // Hyprland's clients for this opening, once, while it still waits for a list.
    function _askClients(seq) {
        if (core._state.phase === "closed" || seq !== core._state.seq || core._state.list !== null || core._clientsAsked === seq)
            return ;

        core._clientsAsked = seq;
        core.wantsClients(seq);
    }

    // Without toile, or with an older one that has no `show`: Hyprland's focus at once.
    function _show(address) {
        if (!ToileService.available || !ToileService.need("show")) {
            core.focusFallback(address);
            return ;
        }
        ToileService.show(address, function(ok) {
            if (!ok)
                core.focusFallback(address);

        });
    }

    // One-shot, only while an opening waits for toile's list.
    Timer {
        id: toileWait

        property int seq: -1

        interval: core.toileWaitMs
        repeat: false
        onTriggered: core._askClients(toileWait.seq)
    }
}
