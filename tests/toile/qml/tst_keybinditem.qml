import QtQuick
import QtTest
import "../../../config/quickshell/Modules/KeybindsCheatSheet/Components"
import "../../../config/quickshell/Modules/KeybindsCheatSheet/keybinds.js" as KB

// One row of the keybinds cheat sheet (KeybindItem) from keybinds.js's caps: an icon cap keeps its
// words (accessible name, tooltip), a word cap shows its label, the gesture chip its short form.
Item {
    id: scene

    width: 800
    height: 100

    KeybindItem {
        id: item

        width: 800
        desc: "Zoomer au curseur"
        uiElements: KB.elements("SUPER + molette, Clic milieu", "fr")
        gesture: "2 doigts ↕ / pincer"
        gestureLabel: KB.gestureLabel("2 doigts ↕ / pincer")
    }

    function find(node, test) {
        if (test(node))
            return node;
        const kids = node.data || node.children || [];
        for (let i = 0; i < kids.length; i++) {
            const r = find(kids[i], test);
            if (r)
                return r;
        }
        return null;
    }

    function all(node, test, out) {
        if (test(node))
            out.push(node);
        const kids = node.data || node.children || [];
        for (let i = 0; i < kids.length; i++)
            all(kids[i], test, out);
        return out;
    }

    TestCase {
        name: "KeybindItem"
        when: windowShown

        function test_caps_icons_and_words() {
            const caps = scene.all(item, (n) => n.hasIcon !== undefined && n.modelData !== undefined, []);
            compare(caps.length, 5, "Super + molette , clic milieu");
            compare(caps[0].hasIcon, false);
            compare(caps[0].shown, "Super");
            compare(caps[2].hasIcon, true, "the wheel is an icon");
            compare(caps[2].modelData.icon, "mouse-middle");
            compare(caps[2].shown, "↕");
            compare(caps[2].Accessible.name, "molette", "its words, read aloud");
            compare(caps[4].modelData.icon, "mouse-middle");
            compare(caps[4].Accessible.name, "clic milieu");
            const icons = scene.all(item, (n) => n.icon === "mouse-middle" && n.iconSize !== undefined, []);
            compare(icons.length, 2, "two mouse icons drawn");
            verify(icons[0].visible);
            // Minflair's themed tooltip, with the words, on an icon cap only.
            const tips = scene.all(item, (n) => n.objectName === "capTooltip", []);
            compare(tips.length, 5);
            compare(tips[2].text, "molette");
        }

        function test_gesture_chip_short_with_its_words() {
            const label = scene.find(item, (n) => n.text === "2 ↕ / pincer");
            verify(label !== null, "the short form after the touchpad icon");
            const chip = scene.find(item, (n) => n.Accessible && n.Accessible.name === "2 doigts ↕ / pincer");
            verify(chip !== null, "the whole gesture read aloud");
            const tip = scene.find(item, (n) => n.objectName === "gestureTooltip");
            verify(tip !== null);
            compare(tip.text, "2 doigts ↕ / pincer");
        }
    }
}
