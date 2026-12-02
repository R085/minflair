import QtQuick
import qs.Core

// One item of the start menu: an application, a place, an action. In the HUD's one language of the
// current item: `current`, the keyboard's cursor, is bgAccent with a focus stroke; `selected`, a
// state (the best result Enter opens, the place the view is on), bgAccent alone; a hover,
// bgSecondary alone. A left click
// activates it, a right click is its second action (pin / unpin an application). Hover is a
// HoverHandler, passive: a button inside the tile (a recent app's star) keeps the tile hovered, so
// it stays shown and takes its own click.
Rectangle {
    id: tile

    property bool current: false
    property bool selected: false
    readonly property bool hovered: hover.hovered

    signal activated()
    signal secondary()

    radius: Constants.radiusCard
    color: (tile.current || tile.selected) ? Theme.bgAccent : (tile.hovered ? Theme.bgSecondary : "transparent")
    border.width: tile.current ? Constants.strokeFocus : 0
    border.color: tile.current ? Theme.focus : "transparent"

    HoverHandler {
        id: hover

        cursorShape: Qt.PointingHandCursor
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (event) => {
            if (event.button === Qt.RightButton)
                tile.secondary();
            else
                tile.activated();
        }
    }

    Behavior on color {
        ColorAnimation {
            duration: Constants.animFast
        }

    }

}
