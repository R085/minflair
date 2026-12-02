pragma ComponentBehavior: Bound
import QtQuick
import "../../Core/Components"
import "../../Core/Utils/toile_proto.js" as Proto

// The minimap's context menu (Minimap.qml): a short list of actions drawn in the map's own panel,
// inside it (the map's input mask is its surface: a menu out of it would take no click). An entry
// may be `disabled` (muted, never lit nor run) with a short muted `hint` after its text.
//
// Mouse: a row lights under the pointer, a click runs it. Keyboard (when the map has the
// keyboard): Up / Down move the light, Return, Enter or Space run the lit row, Escape closes.
// Every text is PlainText. Imports QtQuick only (and the pure toile_proto.js): tested off screen (tests/toile/qml).
//
// `editing` (retours-7, renaming a workspace): the rows give way to one short text field under the
// title, with the keyboard; Return or Enter sends `edited(text)`, Escape closes (dismissed), as a
// click beside the menu does.
//
// Nothing at rest: shown only while open; a short grow-and-fade as it opens (the morph's
// language: 0.94 -> 1), none with the animations off.
FocusScope {
    id: root

    // ---- inputs
    property var entries: []                // [{key, text, disabled?, hint?}]
    property string title: ""               // a muted first line, "" = none
    property int fastMs: 220
    property color bgColor: "#202020"
    property color borderColor: "#33ffffff"
    property color fgColor: "#ffffff"
    property color mutedColor: "#66ffffff"
    property color hoverColor: "#1affffff"
    property string fontFamily: ""
    property bool editing: false
    property string placeholder: ""         // the field's muted text when empty
    property string editHint: ""            // a muted line under the field
    property int maxLength: 32              // characters (code points, as toile counts them)
    property color accentColor: "#5c9cf5"
    readonly property alias editText: field.text

    // ---- state
    property int current: -1                // the lit row (pointer or keyboard), -1 = none

    readonly property int rowHeight: 26
    readonly property int titleHeight: root.title !== "" ? 22 : 0
    readonly property int fieldHeight: 28
    readonly property int hintHeight: root.editHint !== "" ? 20 : 0
    readonly property int pad: 4
    readonly property int textPad: 10
    property real _textW: 0

    signal activated(string key)
    signal dismissed()
    signal edited(string text)

    // The field, holding `text`, all selected, with the keyboard.
    function startEditing(text) {
        field.text = Proto.cutName(String(text || ""), root.maxLength);
        field.selectAll();
        field.forceActiveFocus();
    }

    function _measure() {
        let w = 0;
        for (let i = 0; i < rows.count; i++) {
            const r = rows.itemAt(i);
            if (r)
                w = Math.max(w, r.implicitWidth);
        }
        root._textW = Math.max(w, titleText.implicitWidth);
    }

    function _usable(i) {
        return i >= 0 && i < root.entries.length && root.entries[i].disabled !== true;
    }

    function _run(i) {
        if (root._usable(i))
            root.activated(String(root.entries[i].key));
    }

    // The next usable row in direction d (a disabled one is skipped), none if none is usable.
    function _move(d) {
        const n = root.entries.length;
        let i = root.current;
        for (let k = 0; k < n; k++) {
            i = i < 0 ? (d > 0 ? 0 : n - 1) : (i + d + n) % n;
            if (root._usable(i)) {
                root.current = i;
                return;
            }
        }
    }

    implicitWidth: root.editing ? Math.max(200, Math.ceil(Math.max(titleText.implicitWidth, hintText.implicitWidth)) + 2 * (root.textPad + root.pad)) : Math.max(120, Math.ceil(root._textW) + 2 * (root.textPad + root.pad))
    implicitHeight: root.titleHeight + (root.editing ? root.fieldHeight + root.hintHeight : root.entries.length * root.rowHeight) + 2 * root.pad
    width: implicitWidth
    height: implicitHeight
    opacity: root.visible ? 1 : 0
    scale: root.visible ? 1 : 0.94
    transformOrigin: Item.TopLeft
    onEntriesChanged: {
        root.current = -1;
        Qt.callLater(root._measure);
    }
    onTitleChanged: Qt.callLater(root._measure)
    Keys.onUpPressed: {
        if (!root.editing)
            root._move(-1);
    }
    Keys.onDownPressed: {
        if (!root.editing)
            root._move(1);
    }
    Keys.onReturnPressed: {
        if (!root.editing)
            root._run(root.current);
    }
    Keys.onEnterPressed: {
        if (!root.editing)
            root._run(root.current);
    }
    Keys.onSpacePressed: {
        if (!root.editing)
            root._run(root.current);
    }
    Keys.onEscapePressed: root.dismissed()

    Behavior on opacity {
        NumberAnimation {
            duration: root.fastMs
            easing.type: Easing.OutCubic
        }
    }

    Behavior on scale {
        NumberAnimation {
            duration: root.fastMs
            easing.type: Easing.OutCubic
        }
    }

    // The menu's own background takes every press: nothing under it reaches the map.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onWheel: (wheel) => wheel.accepted = true
    }

    Rectangle {
        anchors.fill: parent
        radius: 8      // Constants.radiusControl (QtQuick only here)
        color: root.bgColor
        border.width: 1
        border.color: root.borderColor
    }

    Text {
        id: titleText

        visible: root.title !== ""
        x: root.pad + root.textPad
        y: root.pad
        height: root.titleHeight
        verticalAlignment: Text.AlignVCenter
        text: root.title
        textFormat: Text.PlainText
        color: root.mutedColor
        font.family: root.fontFamily
        font.pixelSize: 11
    }

    // The name's field (editing only).
    Rectangle {
        id: fieldBox

        objectName: "minimapMenuField"
        visible: root.editing
        x: root.pad + root.textPad - 4
        y: root.pad + root.titleHeight
        width: root.width - 2 * (root.pad + root.textPad - 4)
        height: root.fieldHeight
        radius: 4  // Constants.radiusSmall
        color: "transparent"
        border.width: 1.5  // Constants.strokeFocus
        border.color: field.activeFocus ? root.accentColor : root.borderColor

        TextInput {
            id: field

            // Blinks 10 s after a key or the focus, then lit: nothing runs at rest (decision 12).
            cursorDelegate: HudCursor {
            }

            objectName: "minimapMenuInput"
            anchors.verticalCenter: parent.verticalCenter
            x: 6
            width: parent.width - 12
            clip: true
            enabled: root.editing
            // UTF-16 units: room for maxLength characters outside the BMP; the characters are
            // counted (code points) as they are typed.
            maximumLength: 2 * root.maxLength
            color: root.fgColor
            selectionColor: root.accentColor
            selectedTextColor: root.bgColor
            selectByMouse: true
            font.family: root.fontFamily
            font.pixelSize: 13
            onTextEdited: {
                const cut = Proto.cutName(field.text, root.maxLength);
                if (cut !== field.text)
                    field.text = cut;
            }
            onAccepted: {
                if (root.editing)
                    root.edited(field.text);
            }
        }

        Text {
            visible: field.text === "" && !field.preeditText
            x: field.x
            anchors.verticalCenter: parent.verticalCenter
            text: root.placeholder
            textFormat: Text.PlainText
            color: root.mutedColor
            font.family: root.fontFamily
            font.pixelSize: 13
        }
    }

    Text {
        id: hintText

        visible: root.editing && root.editHint !== ""
        x: root.pad + root.textPad
        y: root.pad + root.titleHeight + root.fieldHeight
        height: root.hintHeight
        verticalAlignment: Text.AlignVCenter
        text: root.editHint
        textFormat: Text.PlainText
        color: root.mutedColor
        font.family: root.fontFamily
        font.pixelSize: 11
    }

    Repeater {
        id: rows

        model: root.editing ? [] : root.entries

        delegate: Rectangle {
            id: row

            required property var modelData
            required property int index
            readonly property bool off: row.modelData.disabled === true

            objectName: "minimapMenuRow_" + String(row.modelData.key)
            x: root.pad
            y: root.pad + root.titleHeight + row.index * root.rowHeight
            width: root.width - 2 * root.pad
            height: root.rowHeight
            // The text (and its hint) alone: the menu's width.
            implicitWidth: label.implicitWidth + (hint.text !== "" ? hint.implicitWidth + 8 : 0)
            radius: 4  // Constants.radiusSmall
            color: row.index === root.current && !row.off ? root.hoverColor : "transparent"
            onImplicitWidthChanged: Qt.callLater(root._measure)

            Text {
                id: label

                x: root.textPad
                anchors.verticalCenter: parent.verticalCenter
                text: String(row.modelData.text)
                textFormat: Text.PlainText
                color: row.off ? root.mutedColor : root.fgColor
                font.family: root.fontFamily
                font.pixelSize: 13
            }

            Text {
                id: hint

                objectName: "minimapMenuHint"
                visible: hint.text !== ""
                x: label.x + label.implicitWidth + 8
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData.hint ? String(row.modelData.hint) : ""
                textFormat: Text.PlainText
                color: root.mutedColor
                font.family: root.fontFamily
                font.pixelSize: 11
            }

            // Disabled: no light, no click (the menu's own background takes it), no hand.
            MouseArea {
                anchors.fill: parent
                enabled: !row.off
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: root.current = row.index
                onClicked: root._run(row.index)
            }
        }
    }
}
