import QtQuick

// The text cursor of the HUD's fields (`cursorDelegate: HudCursor {}`; split decision 12): it blinks
// for `blinkMs` (10 s) after the last key, the last move of the cursor or the field taking the focus,
// then stays lit, as GTK's cursor-blink-timeout does. Qt's own cursor blinks for as long as the field
// has the focus: each blink is a new buffer of the field's whole layer (the start menu open at rest
// repainted 2 times a second). Nothing runs at rest: the blink's timers stop with the window.
//
// The field (TextInput, TextField) places this item at the cursor (`x`, `y`; one pixel before the
// character). Drawn as Qt draws its own: the field's colour, its cursor's height, covering every
// physical pixel the cursor's rectangle touches (2 px when it falls between two pixels).
Item {
    id: cursor

    readonly property Item field: parent
    // How long it blinks after the last key, move or focus (ms).
    property int blinkMs: 10000
    // Half of the platform's blink period (Qt's own cursor), 0: no blink at all.
    readonly property int halfPeriod: Math.max(0, Math.round(Application.styleHints.cursorFlashTime / 2))
    // It blinks now (within blinkMs of the last key, move or focus).
    property bool blinking: false
    property bool lit: true
    // Its blink's timers run (a test reads them: nothing at rest).
    readonly property bool running: flash.running || blinkWindow.running
    readonly property bool shown: cursor.field !== null && cursor.field.activeFocus === true && cursor.field.cursorVisible === true && cursor.field.readOnly !== true && cursor.field.selectionStart === cursor.field.selectionEnd

    // The last key, move or focus: lit now, blinking for blinkMs from now.
    function wake() {
        if (!cursor.field || !cursor.field.activeFocus)
            return ;

        cursor.lit = true;
        cursor.blinking = true;
        blinkWindow.restart();
        if (flash.running)
            flash.restart();

    }

    width: 1
    height: cursor.field ? cursor.field.cursorRectangle.height : 0
    Component.onCompleted: cursor.wake()

    Rectangle {
        x: Math.floor(cursor.x) - cursor.x
        width: Math.ceil(cursor.x + 1) - Math.floor(cursor.x)
        height: parent.height
        color: cursor.field && cursor.field.color !== undefined ? cursor.field.color : "black"
        visible: cursor.shown && cursor.lit
    }

    Timer {
        id: flash

        interval: Math.max(1, cursor.halfPeriod)
        repeat: true
        running: cursor.blinking && cursor.shown && cursor.halfPeriod > 0
        onTriggered: cursor.lit = !cursor.lit
        onRunningChanged: cursor.lit = true
    }

    Timer {
        id: blinkWindow

        interval: cursor.blinkMs
        onTriggered: cursor.blinking = false
    }

    Connections {
        function onTextChanged() {
            cursor.wake();
        }

        function onCursorPositionChanged() {
            cursor.wake();
        }

        function onActiveFocusChanged() {
            if (cursor.field.activeFocus) {
                cursor.wake();
            } else {
                cursor.blinking = false;
                blinkWindow.stop();
            }
        }

        target: cursor.field
    }

}
