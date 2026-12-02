pragma ComponentBehavior: Bound
import QtQuick
import qs.Core
import "minimap.js" as Mini
import "overview_badge.js" as Badge

// retours-4 L2: during toile's overview (`overview,1`), each saved place drawn on the canvas where
// it is: the outline of the view it shows and its number, light, the current place in the accent.
// Placed through toile's camera (`view`, live while it moves) from the scene's places
// (minimap.js placeOnScreen). Never taking a click: toile handles the overview's clicks.
// OverviewPlaces.qml draws it twice (retours-6 MD): the outlines under the windows (`badges`
// false, the Bottom layer), the numbers above them (`outlines` false, the Top layer), so that a
// window never hides which place is where. The numbers are the minimap's pins (one style for one
// object): a disc, the accent for the current place, Theme.muted for the others, the number in bg.
// A named workspace (retours-7) has its name after its number in the same pill, cut short
// (`nameMax` pixels, elided).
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
    // 0 -> 1 as the places appear.
    property real appear: 0
    readonly property var places: (root.scene && root.scene.places) ? root.scene.places : []
    readonly property int current: root.scene ? root.scene.current : 0
    readonly property real stagger: 0.04

    onShownChanged: root.appear = root.shown ? 1 : 0
    Component.onCompleted: root.appear = root.shown ? 1 : 0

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
            readonly property string name: (Array.isArray(root.names) && root.names.length >= place.modelData.n) ? String(root.names[place.modelData.n - 1] || "") : (typeof place.modelData.name === "string" ? place.modelData.name : "")
            readonly property real nameW: place.name !== "" ? Math.min(root.nameMax, Math.ceil(nameMetrics.advanceWidth)) : 0
            readonly property real badgeW: place.name !== "" ? number.implicitWidth + Constants.sizeXs + place.nameW + Constants.sizeMd + Constants.sizeXs : Math.max(place.badgeH, number.implicitWidth + Constants.sizeMd)
            readonly property var badgeAt: (root.badges && place.r) ? Badge.place(place.r, place.badgeW, place.badgeH, Constants.sizeMd, root.safeRect, root.avoidRects) : null

            Rectangle {
                id: badge

                objectName: "overviewBadge" + place.modelData.n
                visible: place.badgeAt !== null
                x: place.badgeAt ? place.badgeAt.x - place.x : 0
                y: place.badgeAt ? place.badgeAt.y - place.y : 0
                width: place.badgeW
                height: place.badgeH
                radius: height / 2
                color: place.isCurrent ? Theme.focus : Qt.tint(Theme.opaqueBg, Theme.muted)

                Text {
                    id: number

                    anchors.verticalCenter: parent.verticalCenter
                    x: place.name !== "" ? Constants.sizeMd / 2 + Constants.size2Xs : (parent.width - number.implicitWidth) / 2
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
                    visible: place.name !== ""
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
