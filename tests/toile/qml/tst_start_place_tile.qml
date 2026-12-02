import QtQuick
import QtTest
import "../../../config/quickshell/Modules/Dashboard"

// The start menu's workspaces (StartPlaceTile, retours-7), renamed in their tile, on a host that
// behaves as DashboardContent: `renaming`, startRename, endRename(save, text, refocus) (Enter and
// Escape give the keyboard back to the sections; a field that loses it to something else leaves
// it there), a count model whose tiles' `place` follows the list.
Item {
    id: host

    width: 480
    height: 200

    property int renaming: 0
    property var places: [{ n: 2, current: true, name: "Mails" }, { n: 3, current: false, name: "" }, { n: 5, current: false, name: "" }]
    property var sent: []
    property var ends: []

    function startRename(n) {
        host.renaming = n;
    }

    function endRename(save, text, refocus) {
        const n = host.renaming;
        if (n === 0)
            return;
        host.renaming = 0;
        host.ends = host.ends.concat([{ n: n, save: save, refocus: refocus }]);
        if (save)
            host.sent = host.sent.concat([{ n: n, text: text }]);
        if (refocus === true)
            keyArea.forceActiveFocus();
    }

    function tile(n) {
        for (let i = 0; i < rep.count; i++) {
            const t = rep.itemAt(i);
            if (t && t.n === n)
                return t;
        }
        return null;
    }

    function field(n) {
        return findChildIn(tile(n), "startPlaceField");
    }

    function findChildIn(item, name) {
        if (!item)
            return null;
        if (item.objectName === name)
            return item;
        for (let i = 0; i < item.children.length; i++) {
            const f = findChildIn(item.children[i], name);
            if (f)
                return f;
        }
        return null;
    }

    Item {
        id: keyArea

        focus: true
    }

    TextInput {
        id: search

        y: 150
        width: 200
        height: 30
    }

    Row {
        spacing: 4

        Repeater {
            id: rep

            model: host.places.length

            StartPlaceTile {
                required property int index

                width: 140
                menu: host
                place: host.places[index] || null
                lang: "fr"
            }
        }
    }

    TestCase {
        name: "StartPlaceTile"
        when: windowShown

        function init() {
            failOnWarning(/Binding loop/);
            host.renaming = 0;
            host.sent = [];
            host.ends = [];
            host.places = [{ n: 2, current: true, name: "Mails" }, { n: 3, current: false, name: "" }, { n: 5, current: false, name: "" }];
            keyArea.forceActiveFocus();
        }

        function test_labels() {
            compare(host.findChildIn(host.tile(2), "startPlaceLabel").text, "2 · Mails");
            compare(host.findChildIn(host.tile(3), "startPlaceLabel").text, "Espace 3");
            compare(host.findChildIn(host.tile(3), "startPlaceLabel").textFormat, Text.PlainText);
        }

        function test_enter_saves() {
            mouseClick(host.tile(5), 20, 18, Qt.RightButton);
            compare(host.renaming, 5, "a right click opens the field");
            const f = host.field(5);
            verify(f.visible && f.activeFocus);
            keyClick(Qt.Key_J);
            keyClick(Qt.Key_E);
            keyClick(Qt.Key_Return);
            compare(host.sent, [{ n: 5, text: "je" }]);
            compare(host.renaming, 0);
            verify(keyArea.activeFocus, "Enter: the keyboard back on the sections");
        }

        function test_escape_cancels_and_keeps_the_menu() {
            host.startRename(2);
            const f = host.field(2);
            compare(f.text, "Mails");
            compare(f.selectedText, "Mails");
            keyClick(Qt.Key_X);
            keyClick(Qt.Key_Escape);
            compare(host.sent, []);
            compare(host.renaming, 0);
            verify(keyArea.activeFocus);
        }

        // The review's probe: from a tile to an EARLIER one, the new field opens (no cancel, no
        // binding loop on `editing`), the old one closes without sending.
        function test_switch_to_an_earlier_tile() {
            host.startRename(5);
            verify(host.field(5).activeFocus);
            host.startRename(2);
            compare(host.renaming, 2, "still renaming, the earlier tile");
            verify(host.field(2).activeFocus, "its field has the keyboard");
            verify(!host.field(5).visible);
            compare(host.ends, [], "nothing ended");
            host.startRename(3);
            compare(host.renaming, 3);
            verify(host.field(3).activeFocus);
            compare(host.sent, []);
        }

        function test_switch_by_the_pencil_and_right_click() {
            host.startRename(5);
            mouseClick(host.tile(3), 20, 18, Qt.RightButton);
            compare(host.renaming, 3);
            verify(host.field(3).activeFocus);
        }

        function test_focus_elsewhere_cancels_and_stays_there() {
            host.startRename(3);
            mouseClick(search, 10, 10);
            verify(search.activeFocus, "the search field keeps the keyboard it was given");
            compare(host.renaming, 0);
            compare(host.ends, [{ n: 3, save: false, refocus: false }]);
            compare(host.sent, []);
        }

        function test_edited_tile_keeps_its_field_when_the_list_changes() {
            host.startRename(5);
            keyClick(Qt.Key_A);
            // A new name elsewhere, a new current workspace: the list is rebuilt, the tiles stay.
            host.places = [{ n: 2, current: false, name: "Courrier" }, { n: 3, current: true, name: "" }, { n: 5, current: false, name: "" }];
            compare(host.renaming, 5);
            verify(host.field(5).activeFocus, "the field kept the keyboard");
            compare(host.field(5).text, "a", "and what was typed");
            // A workspace saved before it: the tile that shows it changes, the field comes back.
            host.places = [{ n: 2, current: false, name: "" }, { n: 3, current: true, name: "" }, { n: 4, current: false, name: "" }, { n: 5, current: false, name: "" }];
            compare(host.renaming, 5, "still renaming");
            tryVerify(() => host.field(5) && host.field(5).activeFocus, 500, "its field has the keyboard again");
        }

        function test_limit_in_characters() {
            host.startRename(3);
            const f = host.field(3);
            for (let i = 0; i < 40; i++)
                keyClick(Qt.Key_Z);
            compare(f.text.length, 32, "32 characters typed at most");
            // A name of 32 characters outside the BMP (64 UTF-16 units) opens whole.
            host.renaming = 0;
            const emoji = "😀".repeat(32);
            host.places = [{ n: 2, current: true, name: emoji }, { n: 3, current: false, name: "" }, { n: 5, current: false, name: "" }];
            host.startRename(2);
            compare(host.field(2).text, emoji);
            keyClick(Qt.Key_End);
            keyClick(Qt.Key_Return);
            compare(host.sent, [{ n: 2, text: emoji }], "sent whole, not cut");
        }
    }
}
