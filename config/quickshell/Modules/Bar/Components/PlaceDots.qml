pragma ComponentBehavior: Bound
import QtQuick

// The bar's dots for toile's places: one slot per entry of `dots` (ToileProto.placeDots: the nine
// places then "here"), all kept alive. An absent dot only has width 0 and opacity 0, so a dot
// appears, leaves, grows into the accent pill and changes colour by morphing, never by popping.
// Pure input (no service import) so that it can be tested off screen: the colours and the
// durations come from the bar.
//
// Width: the dot animates its own width; its slot (what places it in the row) animates the
// same target plus the spacing, with the same duration and easing, so they never disagree.
Item {
    id: root

    property var dots: []
    property int dotHeight: 8
    property int activeWidth: 24
    property int gap: 6
    property color accent: "#ffffff"
    property color fg: "#ffffff"
    property bool flat: false           // game mode: square dots
    // What each workspace is called (index n - 1: "3 · Mails", « Espace 3 »): a dot's accessible
    // name.
    property var labels: []
    property int fastMs: 220
    property int normalMs: 220

    // A click on a saved place's dot.
    signal gotoRequested(int n)
    // A wheel turn over a dot: the bar's workspace wheel, handled by the parent.
    signal wheelTurned(var wheel)

    // Each slot carries its own spacing; the row's outer half-spacings are taken back.
    implicitWidth: Math.max(0, row.implicitWidth - root.gap)
    implicitHeight: root.dotHeight

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 0

        Repeater {
            // A count, not the array: a new array would rebuild the delegates and nothing would morph.
            model: root.dots.length

            Item {
                id: slot

                required property int index

                readonly property var modelData: root.dots[index]

                readonly property bool shown: modelData.shown === true
                readonly property bool isActive: modelData.current === true
                readonly property bool clickable: shown && modelData.saved === true
                readonly property bool isHovered: clickable && area.containsMouse
                readonly property real dotTarget: shown ? (isActive ? root.activeWidth : root.dotHeight) : 0

                objectName: "placeSlot" + modelData.n
                height: root.dotHeight
                width: dotTarget + (shown ? root.gap : 0)
                opacity: shown ? 1 : 0
                visible: opacity > 0.001

                Rectangle {
                    id: dot

                    objectName: "placeDot" + slot.modelData.n
                    anchors.verticalCenter: parent.verticalCenter
                    x: root.gap / 2
                    height: root.dotHeight
                    width: slot.dotTarget
                    radius: root.flat ? 0 : height / 2
                    color: {
                        if (slot.isActive)
                            return root.accent;

                        const a = slot.modelData.saved === true ? (slot.isHovered ? 0.95 : 0.65) : (slot.isHovered ? 0.45 : 0.22);
                        return Qt.rgba(root.fg.r, root.fg.g, root.fg.b, a);
                    }
                    scale: area.pressed && slot.clickable ? 0.85 : (slot.isHovered && !slot.isActive ? 1.2 : 1)

                    Behavior on color {
                        ColorAnimation {
                            duration: root.fastMs
                        }
                    }

                    Behavior on scale {
                        NumberAnimation {
                            duration: root.fastMs
                            easing.type: Easing.OutQuad
                        }
                    }

                    Behavior on width {
                        NumberAnimation {
                            duration: root.normalMs
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                // Only a present dot takes the pointer: an absent slot never covers a neighbour.
                MouseArea {
                    id: area

                    objectName: "placeArea" + slot.modelData.n
                    anchors.centerIn: parent
                    enabled: slot.shown
                    width: Math.max(parent.width, 14)
                    height: Math.max(parent.height, 18)
                    hoverEnabled: true
                    cursorShape: slot.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
                    Accessible.role: Accessible.Button
                    Accessible.name: slot.modelData.n > 0 && Array.isArray(root.labels) ? String(root.labels[slot.modelData.n - 1] || "") : ""
                    onClicked: {
                        if (slot.clickable)
                            root.gotoRequested(slot.modelData.n);
                    }
                    onWheel: (wheel) => root.wheelTurned(wheel)
                }

                Behavior on width {
                    NumberAnimation {
                        duration: root.normalMs
                        easing.type: Easing.OutCubic
                    }
                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: root.normalMs
                    }
                }
            }
        }
    }
}
