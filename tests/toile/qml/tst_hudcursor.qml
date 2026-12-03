import QtQuick
import QtTest
import "../../../config/quickshell/Core/Components"

// Split decision 12: the HUD's text cursor blinks for its window after the last key or the focus,
// then stays lit with nothing running; a key wakes it again; without the focus it is not drawn.
Item {
    id: scene

    width: 300
    height: 120

    property Item cursorItem: null

    TextInput {
        id: field

        width: 200
        height: 30
        text: "abc"
        cursorDelegate: HudCursor {
            blinkMs: 400
            Component.onCompleted: scene.cursorItem = this
        }
    }

    TextInput {
        id: other

        y: 50
        width: 200
        height: 30
    }

    TestCase {
        name: "HudCursor"
        when: windowShown

        function test_blinks_then_rests() {
            field.forceActiveFocus();
            tryVerify(() => scene.cursorItem !== null, 1000);
            const c = scene.cursorItem;
            verify(c.blinking, "blinks once the field has the focus");
            verify(c.lit);
            verify(c.running);
            tryCompare(c, "blinking", false, 2000);
            compare(c.lit, true, "then lit for good");
            verify(!c.running, "no timer at rest");
            const lit = c.lit;
            wait(c.halfPeriod * 2 + 50);
            compare(c.lit, lit, "nothing runs at rest");
            field.insert(1, "x");
            verify(c.blinking, "a key wakes it");
            compare(c.lit, true, "lit at once");
            other.forceActiveFocus();
            verify(!c.blinking, "without the focus: off");
            verify(!c.shown);
            verify(!c.running);
            field.forceActiveFocus();
            verify(c.blinking, "focused again: it blinks again");
            verify(c.lit);
            tryCompare(c, "running", false, 2000);
        }
    }
}
