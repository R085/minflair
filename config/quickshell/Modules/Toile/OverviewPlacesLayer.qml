pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Core.Services

// One layer of the overview's places (OverviewPlaces.qml): their outlines in the Bottom layer, under
// the windows, or their numbers in the Top layer, above them. Full screen, transparent, no input
// (toile handles the overview's clicks), no keyboard; mapped only during the overview.
PanelWindow {
    id: surface

    required property bool outlinesLayer
    property bool shown: false
    readonly property real appear: placesView.appear

    color: "transparent"
    focusable: false
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: surface.outlinesLayer ? WlrLayer.Bottom : WlrLayer.Top
    WlrLayershell.namespace: surface.outlinesLayer ? "minflair-overview-places" : "minflair-overview-labels"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    OverviewPlacesView {
        id: placesView

        anchors.fill: parent
        scene: ToileService.scene
        view: ToileService.view
        shown: surface.shown
        outlines: surface.outlinesLayer
        badges: !surface.outlinesLayer
    }

    mask: Region {
    }

}
