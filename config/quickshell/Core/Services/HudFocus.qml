pragma Singleton
import QtQuick

// The HUD's keyboard, one owner at a time (the split HUD, perf audit n° 3). Each of its layers
// asks Hyprland for the keyboard only while it is the owner (Core/Components/HudLayer.qml): two
// layers are never Exclusive together, and a layer that loses the keyboard drops its focused field
// (a field left focused in a window without the keyboard keeps blinking its cursor: two buffers a
// second, measured). `owner` is "" (none) or a layer's key: "menu", "drawer", "capsule",
// "minimap". Reads no other singleton (tests/test_singleton_cycles.py).
QtObject {
    property string owner: ""

    // `who` takes the keyboard from whoever had it.
    function claim(who) {
        owner = typeof who === "string" ? who : "";
    }

    // `who` gives it back, if it still has it (a late release never takes it from the next owner).
    function release(who) {
        if (owner === who)
            owner = "";

    }
}
