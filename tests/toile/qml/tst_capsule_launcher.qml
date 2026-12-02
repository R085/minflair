import QtQuick
import QtTest
import "../../../config/quickshell/Modules/Bar/Styles/Convex"

// CapsuleLauncher: the capsule's row of widgets. Icons with their words as tooltip and accessible
// name, in the OS's language; a click says activated(id); with the keyboard the arrows, Tab,
// Home / End move a marked current icon (wrapping), Enter / Space choose it, Escape dismisses.
Item {
    id: scene

    width: 800
    height: 200

    CapsuleLauncher {
        id: row

        x: 20
        y: 20
        lang: "fr"
        focus: true
    }

    SignalSpy {
        id: activated

        target: row
        signalName: "activated"
    }

    SignalSpy {
        id: dismissed

        target: row
        signalName: "dismissed"
    }

    function all(node, test, out) {
        if (test(node))
            out.push(node);
        const kids = node.data || node.children || [];
        for (let i = 0; i < kids.length; i++)
            all(kids[i], test, out);
        return out;
    }

    function cells() {
        return all(row, (n) => (n.objectName || "").startsWith("capsuleItem_"), []);
    }

    function tooltip(id) {
        return all(row, (n) => n.objectName === "capsuleTooltip_" + id, [])[0];
    }

    TestCase {
        name: "CapsuleLauncher"
        when: windowShown

        function init() {
            row.lang = "fr";
            row.keyboardActive = false;
            row.reset();
            row.forceActiveFocus();
            activated.clear();
            dismissed.clear();
            mouseMove(scene, 790, 190);
        }

        function test_icons_with_words_in_the_os_language() {
            const c = scene.cells();
            compare(c.length, 12);
            compare(c[0].objectName, "capsuleItem_dashboard");
            compare(c[0].Accessible.name, "Ouvrir le menu démarrer");
            compare(c[1].Accessible.name, "Ouvrir l'agenda");
            compare(scene.tooltip("calendar").text, "Ouvrir l'agenda");
            compare(scene.tooltip("pomodoro").text, "Lancer un minuteur");
            row.lang = "en";
            compare(scene.tooltip("calendar").text, "Open calendar");
            compare(row.Accessible.name, "Widget launcher");
            // One row of round buttons, as tall as one.
            compare(row.implicitHeight, row.buttonSize);
            verify(row.implicitWidth >= 12 * row.buttonSize);
        }

        function test_a_click_chooses() {
            const c = scene.cells()[4];
            mouseClick(c, c.width / 2, c.height / 2);
            compare(activated.count, 1);
            compare(activated.signalArguments[0][0], "notificationsCenter");
        }

        function test_hover_shows_words_and_moves_the_current() {
            const c = scene.cells()[6];
            mouseMove(c, c.width / 2, c.height / 2);
            tryCompare(row, "currentIndex", 6);
            verify(scene.tooltip("clipboard").visible);
            mouseMove(scene, 790, 190);
            tryCompare(scene.tooltip("clipboard"), "visible", false);
        }

        function test_keyboard_moves_wraps_and_chooses() {
            row.keyboardActive = true;
            compare(row.currentIndex, 0);
            verify(scene.tooltip("dashboard").visible, "the current one says its words");
            compare(scene.cells()[0].border.width, 1.5, "and is marked: Constants.strokeFocus");
            keyClick(Qt.Key_Right);
            compare(row.currentId, "calendar");
            verify(!scene.tooltip("dashboard").visible);
            verify(scene.tooltip("calendar").visible);
            keyClick(Qt.Key_Left);
            keyClick(Qt.Key_Left);
            compare(row.currentId, "minflair_settings", "wraps to the end");
            keyClick(Qt.Key_Right);
            compare(row.currentIndex, 0, "wraps to the start");
            keyClick(Qt.Key_End);
            compare(row.currentIndex, 11);
            keyClick(Qt.Key_Home);
            compare(row.currentIndex, 0);
            keyClick(Qt.Key_Tab);
            keyClick(Qt.Key_Tab);
            compare(row.currentId, "music");
            keyClick(Qt.Key_Backtab, Qt.ShiftModifier);
            compare(row.currentId, "calendar");
            keyClick(Qt.Key_Return);
            compare(activated.count, 1);
            compare(activated.signalArguments[0][0], "calendar");
            keyClick(Qt.Key_Right);
            keyClick(Qt.Key_Space);
            compare(activated.signalArguments[1][0], "music");
            keyClick(Qt.Key_Enter);
            compare(activated.count, 3);
            compare(dismissed.count, 0);
            keyClick(Qt.Key_Escape);
            compare(dismissed.count, 1);
        }

        function test_without_the_keyboard_nothing_is_marked() {
            compare(row.keyboardActive, false);
            compare(scene.cells()[0].border.width, 0);
            verify(!scene.tooltip("dashboard").visible);
        }
    }
}
