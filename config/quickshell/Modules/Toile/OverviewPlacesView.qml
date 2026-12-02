pragma ComponentBehavior: Bound
import QtQuick
import "../../Core/Components"
import qs.Core
import "../../Core/Utils/toile_proto.js" as Proto
import "minimap.js" as Mini
import "overview_badge.js" as Badge

// retours-4 L2: during toile's overview (`overview,1`), each saved place drawn on the canvas where
// it is: the outline of the view it shows and its number, light, the current place in the accent.
// Placed through toile's camera (`view`, live while it moves) from the scene's places
// (minimap.js placeOnScreen). The outlines never take a click: toile handles the overview's clicks.
// OverviewPlaces.qml draws it twice (retours-6 MD): the outlines under the windows (`badges`
// false, the Bottom layer), the numbers above them (`outlines` false, the Top layer), so that a
// window never hides which place is where. The numbers are the minimap's pins (one style for one
// object): a disc, the accent for the current place, Theme.muted for the others, the number in bg.
// A named workspace (retours-7) has its name after its number in the same pill, cut short
// (`nameMax` pixels, elided).
// The numbers' copy (`interactive`, retours-7 parked) takes a click on a pill (the layer's input is
// the pills only: `inputRects`; toile takes every other click): once goes to that workspace
// (`gotoRequested`, as toile's own click there would), twice renames it in the pill (`canRename`:
// toile has `names`): a short field with the keyboard, Enter saves (`renameRequested`; an empty
// name clears it), Escape cancels, and so does a click beside it, on another pill included (that
// click does nothing else); the overview ending cancels too. The single click waits for the
// double-click interval (without `canRename` it goes at once, and a double-click adds nothing): a
// double-click never goes there first. A pill is exactly its capsule, on whole pixels: what takes
// the click is what is drawn.
// The pills take input once they stay put (`inputRects`, `settleMs` after the camera's last move;
// none while it moves): their boxes change at most once per event-loop turn (`badgeRects`), the
// layer's input region twice per camera movement, once for any other change (a name, the field).
// While the camera moves and just after, a click on a pill is toile's: the window under it if
// there is one (it zooms onto that window), else that workspace's view.
//
// It morphs in when `shown` turns on: each outline grows from its centre and fades in, one after
// the other in their order (`appear`, instant with the animations off), and back out when it
// turns off.
Item {
    id: root

    property var scene: null
    property var view: null
    property bool shown: false
    // What this copy draws: the places' outlines, their numbers.
    property bool outlines: true
    property bool badges: true
    // Where the numbers may go (overview_badge.js): the frame's hole (null: anywhere), and what
    // the HUD draws over the canvas, which they keep clear of.
    property var safeRect: null
    property var avoidRects: []
    // The workspaces' names (ToileService.placeNames: index n - 1, "" unnamed); [] reads the
    // scene's.
    property var names: []
    readonly property int nameMax: 160
    // The pills take clicks (the numbers' layer), and a double-click renames (toile has `names`).
    property bool interactive: false
    property bool canRename: false
    // The OS's language: the field's placeholder (« Espace 3 »).
    property string lang: "fr"
    // The workspace whose name is being edited (0: none), and its text so far (kept if the pills
    // are rebuilt under it: a new scene).
    property int editing: 0
    property string editText: ""
    // Each pill's box on the screen while it takes clicks, by number (index n - 1; null: none),
    // whole pixels: at most one change per event-loop turn.
    property var badgeRects: [null, null, null, null, null, null, null, null, null]
    // What the layer takes as input: the boxes once they stay put, none while they move; while a
    // name is edited, the boxes as they are.
    property var inputRects: [null, null, null, null, null, null, null, null, null]
    readonly property int settleMs: 50
    property var _pending: null
    // When the camera last moved (ms).
    property real _movedAt: 0
    // 0 -> 1 as the places appear.
    property real appear: 0
    readonly property var places: (root.scene && root.scene.places) ? root.scene.places : []
    readonly property int current: root.scene ? root.scene.current : 0
    readonly property real stagger: 0.04

    signal gotoRequested(int n)
    signal renameRequested(int n, string text)

    function _sameRect(a, b) {
        return a === b || (!!a && !!b && a.x === b.x && a.y === b.y && a.w === b.w && a.h === b.h);
    }

    // Pill n's box: kept until the turn ends (one change for all the pills a frame moves).
    function _setBadgeRect(n, r) {
        if (n < 1 || n > 9)
            return ;

        const base = root._pending || root.badgeRects;
        if (root._sameRect(base[n - 1], r))
            return ;

        if (!root._pending)
            root._pending = root.badgeRects.slice();

        root._pending[n - 1] = r;
        Qt.callLater(root._flushRects);
    }

    function _flushRects() {
        const next = root._pending;
        root._pending = null;
        if (!next || next.every((r, i) => root._sameRect(r, root.badgeRects[i])))
            return ;

        root.badgeRects = next;
        const moving = Date.now() - root._movedAt < root.settleMs;
        // A name, the field, a pill shown or gone: at once (one change).
        if (root.editing !== 0 || !moving) {
            root.inputRects = next;
            return ;
        }
        if (root.inputRects.some((r) => r !== null))
            root.inputRects = [null, null, null, null, null, null, null, null, null];

        settleTimer.restart();
    }

    // A click on pill n: at once without renaming, else after the double-click interval. While a
    // name is edited, a click on another pill is a click beside the field: it cancels, and that
    // click (or double-click) does nothing else.
    function pillClicked(n) {
        if (!root.interactive || swallowTimer.running)
            return ;

        if (root.editing !== 0) {
            root.endEditing(false, "");
            swallowTimer.restart();
            return ;
        }
        if (!root.canRename) {
            root.gotoRequested(n);
            return ;
        }
        clickTimer.n = n;
        clickTimer.restart();
    }

    // Its first click went already (pillClicked): only the rename is left to a double-click.
    function pillDoubleClicked(n) {
        clickTimer.stop();
        if (!root.interactive || !root.canRename || swallowTimer.running)
            return ;

        if (root.editing !== 0) {
            root.endEditing(false, "");
            swallowTimer.restart();
            return ;
        }
        root.startEditing(n);
    }

    function startEditing(n) {
        clickTimer.stop();
        const p = root.places.find((x) => x.n === n);
        if (!p)
            return ;

        root.editText = Proto.cutName(root.nameOf(p));
        root.editing = n;
    }

    // The field's end: saved (Enter: the text, an empty one clears the name) or not (Escape, the
    // overview ending).
    function endEditing(save, text) {
        const n = root.editing;
        if (n === 0)
            return ;

        root.editing = 0;
        root.editText = "";
        if (save)
            root.renameRequested(n, text);

    }

    // A place's name: the HUD's names (fresher after a rename), else the scene's.
    function nameOf(p) {
        if (Array.isArray(root.names) && root.names.length >= p.n)
            return String(root.names[p.n - 1] || "");

        return typeof p.name === "string" ? p.name : "";
    }

    onShownChanged: {
        root.appear = root.shown ? 1 : 0;
        if (!root.shown) {
            clickTimer.stop();
            root.endEditing(false, "");
        }
    }
    onViewChanged: root._movedAt = Date.now()
    onInteractiveChanged: {
        if (!root.interactive) {
            clickTimer.stop();
            root.endEditing(false, "");
        }
    }
    // The pill edited gone (its workspace forgotten, the numbers hidden by a panel): cancelled.
    onPlacesChanged: {
        if (root.editing !== 0 && !root.places.some((p) => p.n === root.editing))
            root.endEditing(false, "");

    }
    onBadgesChanged: {
        if (!root.badges)
            root.endEditing(false, "");

    }
    Component.onCompleted: root.appear = root.shown ? 1 : 0

    // The pills stayed put: they take input.
    Timer {
        id: settleTimer

        interval: root.settleMs
        onTriggered: root.inputRects = root.badgeRects
    }

    // The rest of a click that closed a field (its second click): nothing.
    Timer {
        id: swallowTimer

        interval: Qt.styleHints.mouseDoubleClickInterval
    }

    Timer {
        id: clickTimer

        property int n: 0

        interval: Qt.styleHints.mouseDoubleClickInterval
        onTriggered: {
            if (root.interactive && root.shown && root.editing === 0)
                root.gotoRequested(clickTimer.n);

        }
    }

    Repeater {
        model: root.places

        delegate: Item {
            id: place

            required property var modelData
            required property int index
            readonly property var r: Mini.placeOnScreen(place.modelData, root.view)
            readonly property bool isCurrent: place.modelData.n === root.current
            // This place's share of the morph, after the ones before it.
            readonly property real t: Math.max(0, Math.min(1, (root.appear - place.index * root.stagger) / Math.max(0.01, 1 - root.places.length * root.stagger)))
            // The frame's curve, at the zoom this place's view is drawn at.
            readonly property real scaleOfView: (root.view && place.modelData.zoom > 0) ? root.view.zoom / place.modelData.zoom : 1

            objectName: "overviewPlace" + place.modelData.n
            visible: place.r !== null && place.t > 0
            x: place.r ? place.r.x : 0
            y: place.r ? place.r.y : 0
            width: place.r ? place.r.w : 0
            height: place.r ? place.r.h : 0
            opacity: place.t
            scale: 0.92 + 0.08 * place.t

            Rectangle {
                visible: root.outlines
                anchors.fill: parent
                radius: Math.max(0, Math.min(Constants.radiusWindow * place.scaleOfView, Math.min(width, height) / 2))
                color: place.isCurrent ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.06) : "transparent"
                border.width: place.isCurrent ? Constants.strokeIndicator : Constants.strokeFocus
                border.color: place.isCurrent ? Theme.focus : Theme.faint
            }

            // The number's place on the screen: its corner of the place, inside what the canvas shows.
            readonly property real badgeH: Constants.size2Xl + Constants.sizeXs
            readonly property string name: root.nameOf(place.modelData)
            readonly property bool editing: root.editing === place.modelData.n
            // Editing: the field's room, the longest name's.
            readonly property real nameW: place.editing ? root.nameMax : (place.name !== "" ? Math.min(root.nameMax, Math.ceil(nameMetrics.advanceWidth)) : 0)
            readonly property real badgeW: (place.name !== "" || place.editing) ? number.implicitWidth + Constants.sizeXs + place.nameW + Constants.sizeMd + Constants.sizeXs : Math.max(place.badgeH, number.implicitWidth + Constants.sizeMd)
            readonly property var badgeAt: (root.badges && place.r) ? Badge.place(place.r, place.badgeW, place.badgeH, Constants.sizeMd, root.safeRect, root.avoidRects) : null
            // The pill's box while it takes clicks (the layer's input).
            // The pill on whole pixels (its capsule is the region the layer takes).
            readonly property int pillX: place.badgeAt ? Math.round(place.badgeAt.x) : 0
            readonly property int pillY: place.badgeAt ? Math.round(place.badgeAt.y) : 0
            readonly property int pillW: Math.ceil(place.badgeW)
            readonly property int pillH: Math.ceil(place.badgeH)
            readonly property var inputBox: (root.interactive && root.shown && place.visible && place.badgeAt) ? {
                "x": place.pillX,
                "y": place.pillY,
                "w": place.pillW,
                "h": place.pillH
            } : null

            function beginEditing() {
                field.text = root.editText;
                field.selectAll();
                field.forceActiveFocus();
            }

            onInputBoxChanged: root._setBadgeRect(place.modelData.n, place.inputBox)
            onEditingChanged: {
                if (place.editing)
                    place.beginEditing();

            }
            Component.onCompleted: {
                root._setBadgeRect(place.modelData.n, place.inputBox);
                if (place.editing)
                    place.beginEditing();

            }
            Component.onDestruction: root._setBadgeRect(place.modelData.n, null)

            Rectangle {
                id: badge

                objectName: "overviewBadge" + place.modelData.n
                visible: place.badgeAt !== null
                x: place.pillX - place.x
                y: place.pillY - place.y
                width: place.pillW
                height: place.pillH
                radius: height / 2
                color: place.isCurrent ? Theme.focus : Qt.tint(Theme.opaqueBg, Theme.muted)

                Text {
                    id: number

                    anchors.verticalCenter: parent.verticalCenter
                    x: (place.name !== "" || place.editing) ? Constants.sizeMd / 2 + Constants.size2Xs : (parent.width - number.implicitWidth) / 2
                    text: String(place.modelData.n)
                    color: Theme.opaqueBg
                    font.family: Constants.fontFamily
                    font.pixelSize: Constants.typeTitle
                    font.weight: Font.DemiBold
                }

                TextMetrics {
                    id: nameMetrics

                    font: nameText.font
                    text: place.name
                }

                Text {
                    id: nameText

                    objectName: "overviewBadgeName" + place.modelData.n
                    visible: place.name !== "" && !place.editing
                    anchors.verticalCenter: parent.verticalCenter
                    x: number.x + number.implicitWidth + Constants.sizeXs
                    width: place.nameW
                    text: place.name
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.opaqueBg
                    font.family: Constants.fontFamily
                    font.pixelSize: Constants.typeBody
                    font.weight: Font.Medium
                }

                // Once: go there; twice: rename it (the pill's own, never toile's click).
                MouseArea {
                    objectName: "overviewBadgeArea" + place.modelData.n
                    anchors.fill: parent
                    enabled: root.interactive && !place.editing
                    acceptedButtons: Qt.LeftButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.pillClicked(place.modelData.n)
                    // The capsule only, as the layer's region (its corners are the canvas).
                    containmentMask: QtObject {
                        function contains(point: point): bool {
                            const r = badge.height / 2;
                            const cx = Math.min(Math.max(point.x, r), badge.width - r);
                            return point.y >= 0 && point.y <= badge.height && (point.x - cx) * (point.x - cx) + (point.y - r) * (point.y - r) <= r * r;
                        }
                    }
                    onDoubleClicked: root.pillDoubleClicked(place.modelData.n)
                }

                TextInput {
                    id: field

                    // Blinks 10 s after a key or the focus, then lit: nothing runs at rest (decision 12).
                    cursorDelegate: HudCursor {
                    }

                    objectName: "overviewBadgeField" + place.modelData.n
                    visible: place.editing
                    enabled: place.editing
                    anchors.verticalCenter: parent.verticalCenter
                    x: nameText.x
                    width: place.nameW
                    clip: true
                    // UTF-16 units: room for NAME_MAX characters outside the BMP; the characters
                    // themselves are counted as toile counts them (code points) as they are typed.
                    maximumLength: 2 * Proto.NAME_MAX
                    color: Theme.opaqueBg
                    selectionColor: Theme.opaqueBg
                    selectedTextColor: badge.color
                    selectByMouse: true
                    font: nameText.font
                    onTextEdited: {
                        const cut = Proto.cutName(field.text);
                        if (cut !== field.text)
                            field.text = cut;

                        root.editText = field.text;
                    }
                    onAccepted: {
                        if (place.editing)
                            root.endEditing(true, field.text);

                    }
                    Keys.onEscapePressed: (event) => {
                        if (place.editing)
                            root.endEditing(false, "");

                        event.accepted = true;
                    }

                    Text {
                        visible: field.text === "" && !field.preeditText
                        anchors.verticalCenter: parent.verticalCenter
                        text: Proto.placeTitle(place.modelData.n, root.lang)
                        textFormat: Text.PlainText
                        color: Theme.opaqueBg
                        opacity: 0.6
                        font: nameText.font
                    }

                }

            }

        }

    }

    // With toile's camera (it zooms out as they appear): its duration, its curve.
    Behavior on appear {
        NumberAnimation {
            duration: Constants.motionMedium
            easing.type: Constants.easeStandard
        }

    }

}
