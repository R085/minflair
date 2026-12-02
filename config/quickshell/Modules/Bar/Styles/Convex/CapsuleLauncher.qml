import QtQuick
import qs.Core
import qs.Core.Components
import "../../../../Core/Utils/capsule_launcher.js" as Capsule

// The capsule's mini launcher: the row of Minflair's widgets (capsule_launcher.js) the top centre
// capsule unfolds into, under its clock or its notification (ConvexCenter). Icons only, each with
// its words as a tooltip and as its accessible name.
//
// - Pointer and touchpad: a click (a tap) on an icon says activated(id); hovering an icon makes it
//   the current one, so that the keyboard goes on from there.
// - Keyboard (`keyboardActive`, the row opened by its shortcut, its socket or a click on the
//   capsule): the current icon is marked and shows its words; left / right, Tab / SHIFT + Tab move
//   along the row (both ends wrap), Home / End jump, Enter / Space say activated(id) for it,
//   Escape says dismissed().
// What a choice opens is the host's (Capsule.launch). Nothing runs at rest: no timer, no
// animation of its own (the capsule's morph fades and scales it).
Item {
    id: root

    // "fr" or "en" (Core/Utils/lang.js, from the OS's locale).
    property string lang: "en"
    property bool keyboardActive: false
    property int currentIndex: 0
    readonly property var items: Capsule.items(root.lang)
    readonly property int buttonSize: Constants.size3Xl
    readonly property string currentId: (root.currentIndex >= 0 && root.currentIndex < root.items.length) ? root.items[root.currentIndex].id : ""

    signal activated(string id)
    signal dismissed()

    // Back to the row's first icon (each opening).
    function reset() {
        root.currentIndex = 0;
    }

    function move(key) {
        root.currentIndex = Capsule.step(root.currentIndex, root.items.length, key);
    }

    function activateCurrent() {
        if (root.currentId !== "")
            root.activated(root.currentId);

    }

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight
    Accessible.role: Accessible.ToolBar
    Accessible.name: Capsule.texts(root.lang).name
    Keys.onPressed: (event) => {
        switch (event.key) {
        case Qt.Key_Left:
            root.move("left");
            break;
        case Qt.Key_Right:
            root.move("right");
            break;
        case Qt.Key_Tab:
            root.move("next");
            break;
        case Qt.Key_Backtab:
            root.move("prev");
            break;
        case Qt.Key_Home:
            root.move("home");
            break;
        case Qt.Key_End:
            root.move("end");
            break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            root.activateCurrent();
            break;
        case Qt.Key_Escape:
            root.dismissed();
            break;
        default:
            return ;
        }
        event.accepted = true;
    }

    Row {
        id: row

        spacing: Constants.size2Xs

        Repeater {
            model: root.items

            delegate: Rectangle {
                id: cell

                required property var modelData
                required property int index
                readonly property bool isCurrent: root.keyboardActive && cell.index === root.currentIndex
                readonly property bool hovered: mouse.containsMouse
                readonly property bool lit: cell.isCurrent || cell.hovered

                objectName: "capsuleItem_" + cell.modelData.id
                width: root.buttonSize
                height: root.buttonSize
                radius: height / 2
                // The HUD's one style of the current item (bgAccent, a focus stroke); a hover is
                // bgSecondary alone.
                color: cell.isCurrent ? Theme.bgAccent : (cell.hovered ? Theme.bgSecondary : "transparent")
                border.width: cell.isCurrent ? Constants.strokeFocus : 0
                border.color: Theme.focus
                Accessible.role: Accessible.Button
                Accessible.name: cell.modelData.label
                Accessible.focused: cell.isCurrent

                SvgIcon {
                    anchors.centerIn: parent
                    icon: cell.modelData.icon
                    iconSize: Constants.sizeLg
                    flat: true
                    iconColor: cell.lit ? Theme.accent : Theme.fg
                }

                MouseArea {
                    id: mouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton
                    onContainsMouseChanged: {
                        if (containsMouse)
                            root.currentIndex = cell.index;

                    }
                    onClicked: root.activated(cell.modelData.id)
                }

                // Under the icon: above it would hide the clock.
                ThemedTooltip {
                    objectName: "capsuleTooltip_" + cell.modelData.id
                    y: cell.height + Constants.sizeXs
                    text: cell.modelData.label
                    visible: cell.hovered || cell.isCurrent
                }

            }

        }

    }

}
