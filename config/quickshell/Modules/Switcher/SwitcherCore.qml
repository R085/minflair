import QtQuick
import qs.Core.Services
import "switcher.js" as Sw

// The Alt + Tab switcher's logic (retours-4 L1), without a window: what Switcher.qml's sockets and
// SwitcherPanel's keys and clicks do (switcher.js), the list asked once per opening (toile's
// `windows`; without toile, or when it does not answer, Hyprland's clients through `wantsClients`),
// and the window shown (toile's `show`; without toile, or for a window toile does not know,
// `focusFallback`). Nothing runs while it is closed.
Item {
    id: core

    property var _state: Sw.initial()
    // Drawn: open, with its list (an opening shows nothing until the list came, a few ms).
    readonly property bool shown: _state.phase === "open" && _state.list !== null
    // Open at all (the keyboard is the switcher's from here: ALT's release must reach it).
    readonly property bool active: _state.phase === "open"
    readonly property var windows: _state.list !== null ? _state.list : []
    readonly property int index: _state.index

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

    function _fetch(seq) {
        if (!ToileService.available) {
            core.wantsClients(seq);
            return ;
        }
        ToileService.windows(function(list) {
            if (list === null)
                core.wantsClients(seq);
            else
                core._apply(Sw.listed(core._state, seq, list));
        });
    }

    function _show(address) {
        if (!ToileService.available) {
            core.focusFallback(address);
            return ;
        }
        ToileService.show(address, function(ok) {
            if (!ok)
                core.focusFallback(address);

        });
    }
}
