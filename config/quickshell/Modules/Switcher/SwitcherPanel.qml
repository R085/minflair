pragma ComponentBehavior: Bound
import QtQuick
import qs.Core
import "switcher.js" as Sw

// The Alt + Tab switcher's face (retours-4 L1): a card in the middle of the screen, the windows
// most recently used first, one row each (icon, title, class and place), the selection
// highlighted. It takes the keyboard while it shows (Switcher.qml): Tab / SHIFT + Tab and the
// arrows move, ALT's release shows the selection, Return shows it too, Escape cancels. A click
// (or a tap) on a row shows that window, a click beside the card cancels. Hyprland usually keeps
// ALT + Tab for its bind (the socket moves then): the keys here are for when it does not, and
// SHIFT is followed so that ALT + SHIFT + Tab through the plain socket still moves back.
//
// Its curve is the frame's (Constants.frameRadius), its rows' concentric inside it.
Item {
    id: panel

    property var windows: []
    property int index: 0
    property bool shown: false
    // Drawn before its list came: a placeholder row.
    property bool loading: false
    // The toile workspaces' names (ToileService.placeNames) and the OS's language, for the rows'
    // second line.
    property var placeNames: []
    property string lang: "fr"
    // The icon of a window's class: a URL, or "" (a letter then). Switcher.qml looks it up.
    property var iconFor: function(cls) {
        return "";
    }
    // SHIFT held (followed from the keys this surface sees).
    property bool shiftHeld: false
    readonly property int pad: Constants.sizeXs
    readonly property int rowHeight: 52
    readonly property int rowsShown: Math.max(1, Math.min(panel.windows.length, 8))
    // 0 -> 1 as it appears (instant with the animations off).
    property real appear: 0

    signal move(int dir)
    signal released()
    signal commit()
    signal cancel()
    signal choose(int i)

    focus: true
    onShownChanged: panel.appear = panel.shown ? 1 : 0
    Component.onCompleted: panel.appear = panel.shown ? 1 : 0
    onIndexChanged: list.positionViewAtIndex(panel.index, ListView.Contain)
    Keys.onPressed: (event) => {
        switch (event.key) {
        case Qt.Key_Shift:
            panel.shiftHeld = true;
            return ;
        case Qt.Key_Tab:
            panel.move((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
            break;
        case Qt.Key_Backtab:
        case Qt.Key_Left:
        case Qt.Key_Up:
            panel.move(-1);
            break;
        case Qt.Key_Right:
        case Qt.Key_Down:
            panel.move(1);
            break;
        case Qt.Key_Escape:
            panel.cancel();
            break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            panel.commit();
            break;
        default:
            return ;
        }
        event.accepted = true;
    }
    Keys.onReleased: (event) => {
        if (event.key === Qt.Key_Shift) {
            panel.shiftHeld = false;
        } else if (event.key === Qt.Key_Alt) {
            event.accepted = true;
            panel.released();
        }
    }

    // Beside the card: cancel.
    MouseArea {
        anchors.fill: parent
        onClicked: panel.cancel()
    }

    Rectangle {
        id: card

        anchors.centerIn: parent
        width: Math.min(640, panel.width - 4 * Constants.size3Xl)
        height: panel.rowsShown * panel.rowHeight + 2 * panel.pad
        radius: Constants.frameRadius
        color: Theme.bg
        border.width: 1
        border.color: Theme.border
        visible: panel.shown && panel.appear > 0
        opacity: panel.appear
        scale: 0.94 + 0.06 * panel.appear

        // Clicks on the card's margins do not cancel.
        MouseArea {
            anchors.fill: parent
        }

        // Before the list, or without any window.
        Text {
            objectName: "switcherPlaceholder"
            anchors.centerIn: parent
            visible: panel.windows.length === 0
            text: panel.loading ? (panel.lang === "en" ? "Finding windows…" : "Recherche des fenêtres…") : (panel.lang === "en" ? "No windows" : "Aucune fenêtre")
            color: Theme.muted
            font.family: Constants.fontFamily
            font.pixelSize: Constants.sizeMd
        }

        ListView {
            id: list

            anchors.fill: parent
            anchors.margins: panel.pad
            clip: true
            model: panel.windows
            currentIndex: panel.index
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            highlightFollowsCurrentItem: false

            delegate: Item {
                id: row

                required property var modelData
                required property int index
                readonly property bool selected: row.index === panel.index
                readonly property string iconUrl: panel.iconFor(row.modelData.cls)

                objectName: "switcherRow" + row.index
                width: list.width
                height: panel.rowHeight

                Rectangle {
                    anchors.fill: parent
                    // The HUD's one style of the current item. No hover tint: the switcher is the
                    // keyboard's, one highlight only (the pointer still picks a row by a click).
                    radius: Math.max(0, Constants.radiusWindow - panel.pad)
                    color: row.selected ? Theme.bgAccent : "transparent"
                    border.width: row.selected ? Constants.strokeFocus : 0
                    border.color: Theme.focus
                }

                Item {
                    id: iconBox

                    x: Constants.sizeMd
                    anchors.verticalCenter: parent.verticalCenter
                    width: Constants.size3Xl
                    height: Constants.size3Xl

                    Image {
                        id: icon

                        anchors.fill: parent
                        source: row.iconUrl
                        sourceSize: Qt.size(iconBox.width, iconBox.height)
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        visible: icon.status === Image.Ready
                    }

                    // No icon: the class' first letter.
                    Rectangle {
                        anchors.fill: parent
                        visible: icon.status !== Image.Ready
                        radius: Constants.sizeXs
                        color: Theme.bgSecondary

                        Text {
                            anchors.centerIn: parent
                            text: (row.modelData.cls || row.modelData.title || "?").charAt(0).toUpperCase()
                            color: Theme.fg
                            font.family: Constants.fontFamily
                            font.pixelSize: Constants.sizeLg
                            font.weight: Font.DemiBold
                        }

                    }

                }

                Column {
                    anchors.left: iconBox.right
                    anchors.leftMargin: Constants.sizeMd
                    anchors.right: parent.right
                    anchors.rightMargin: Constants.sizeMd
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        width: parent.width
                        text: row.modelData.title || row.modelData.cls || (panel.lang === "en" ? "Untitled" : "Sans titre")
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: Theme.fg
                        font.family: Constants.fontFamily
                        font.pixelSize: Constants.sizeMd
                        font.weight: row.selected ? Font.DemiBold : Font.Normal
                    }

                    Text {
                        width: parent.width
                        text: Sw.subtitle(row.modelData, panel.lang, panel.placeNames)
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        visible: text !== ""
                        color: Theme.muted
                        font.family: Constants.fontFamily
                        font.pixelSize: Constants.sizeSm
                    }

                }

                MouseArea {
                    id: rowMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: panel.choose(row.index)
                }

            }

        }

    }

    Behavior on appear {
        NumberAnimation {
            duration: Constants.animFast
            easing.type: Easing.OutCubic
        }

    }

}
