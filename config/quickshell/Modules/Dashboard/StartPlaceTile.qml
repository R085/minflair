import QtQuick
import qs.Core
import qs.Core.Components
import qs.Core.Services
import "../../Core/Utils/toile_proto.js" as Proto

// One of toile's workspaces in the start menu (retours-7): its number and its name ("3 · Mails",
// else « Espace 3 »), elided; a click goes there. Renamed in place: its pencil (on hover), a right
// click or the menu's F2 ask the host (`menu`) to start; the host's `renaming` says which tile
// edits, and only that one shows a short field with the keyboard. Enter saves (an empty name
// clears it), Escape cancels; the keyboard going elsewhere (another tile's field, the search
// field) cancels too, leaving the keyboard there.
//
// `menu`: {renaming: int (0 none), startRename(n), endRename(save, text, refocus)}. Its
// `renaming` is read where the field loses the keyboard, never this tile's `editing`: when the
// host switches from one tile to another, the new field takes the keyboard while the old tile's
// binding may still say it edits.
StartTile {
    id: tile

    property var menu: null
    property var place: null                // {n, current, name}
    property string lang: "fr"
    property bool canRename: true
    readonly property int n: tile.place ? tile.place.n : 0
    readonly property bool editing: tile.menu !== null && tile.n > 0 && tile.menu.renaming === tile.n

    function beginEditing() {
        nameField.text = Proto.cutName(tile.place ? tile.place.name : "");
        nameField.selectAll();
        nameField.forceActiveFocus();
    }

    objectName: "startPlace" + tile.n
    height: 36
    selected: tile.place !== null && tile.place.current === true
    // Editing: the focus stroke, as the keyboard's cursor has.
    border.width: (tile.current || tile.editing) ? Constants.strokeFocus : 0
    border.color: (tile.current || tile.editing) ? Theme.focus : "transparent"
    onSecondary: {
        if (tile.menu && tile.n > 0)
            tile.menu.startRename(tile.n);

    }
    onEditingChanged: {
        if (tile.editing)
            tile.beginEditing();

    }
    // Created while it edits (the host's list rebuilt under it): the field again.
    Component.onCompleted: {
        if (tile.editing)
            tile.beginEditing();

    }

    // Its number, and its name after it.
    ThemedText {
        objectName: "startPlaceLabel"
        visible: !tile.editing
        anchors.verticalCenter: parent.verticalCenter
        x: Constants.sizeSm
        // The pencil's room kept: the text does not move when it shows.
        width: parent.width - 2 * Constants.sizeSm - pencil.width
        text: tile.place ? Proto.placeLabel(tile.n, tile.place.name, tile.lang) : ""
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.bold: tile.selected
        color: tile.selected ? Theme.accent : Theme.fg
    }

    SvgIconButton {
        id: pencil

        objectName: "startPlaceRename"
        visible: !tile.editing && (tile.hovered || tile.current) && tile.canRename
        anchors.verticalCenter: parent.verticalCenter
        anchors.right: parent.right
        anchors.rightMargin: Constants.size2Xs
        icon: "pencil"
        iconSize: Constants.sizeSm
        padding: Constants.size2Xs
        flat: true
        iconColor: Theme.muted
        Accessible.name: tile.lang === "fr" ? "Renommer" : "Rename"
        onClicked: {
            if (tile.menu && tile.n > 0)
                tile.menu.startRename(tile.n);

        }

        ThemedTooltip {
            text: tile.lang === "fr" ? "Renommer" : "Rename"
            visible: pencil.hovered
        }

    }

    TextInput {
        id: nameField

        // Blinks 10 s after a key or the focus, then lit: nothing runs at rest (decision 12).
        cursorDelegate: HudCursor {
        }

        objectName: "startPlaceField"
        visible: tile.editing
        enabled: tile.editing
        anchors.verticalCenter: parent.verticalCenter
        x: Constants.sizeSm
        width: parent.width - 2 * Constants.sizeSm
        clip: true
        // UTF-16 units: room for NAME_MAX characters outside the BMP; the characters themselves are
        // counted as toile counts them (code points) as they are typed.
        maximumLength: 2 * Proto.NAME_MAX
        color: Theme.fg
        selectionColor: Theme.accent
        selectedTextColor: Theme.opaqueBg
        selectByMouse: true
        font.family: Constants.fontFamily
        font.pixelSize: Math.round(Math.max(Constants.typeCaption, Constants.sizeSm) * SettingsService.fontScale)
        onTextEdited: {
            const cut = Proto.cutName(nameField.text);
            if (cut !== nameField.text)
                nameField.text = cut;

        }
        onAccepted: {
            if (tile.menu && tile.editing)
                tile.menu.endRename(true, nameField.text, true);

        }
        onActiveFocusChanged: {
            if (!nameField.activeFocus && tile.menu && tile.n > 0 && tile.menu.renaming === tile.n)
                tile.menu.endRename(false, "", false);

        }
        Keys.onEscapePressed: (event) => {
            if (tile.menu)
                tile.menu.endRename(false, "", true);

            event.accepted = true;
        }

        ThemedText {
            visible: nameField.text === "" && !nameField.preeditText
            anchors.verticalCenter: parent.verticalCenter
            text: Proto.placeTitle(tile.n, tile.lang)
            textFormat: Text.PlainText
            color: Theme.muted
        }

    }

}
