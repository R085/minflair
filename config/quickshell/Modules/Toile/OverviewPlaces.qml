pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Core.Services

// retours-4 L2: the places drawn on the canvas during toile's overview (OverviewPlacesView), on
// toile's monitor, in the Bottom layer (under the windows, over the wallpaper), taking no click and
// no key. Mapped only while the overview is on and while its places morph out; it watches toile's
// view and scene only then (ToileService.watch, reference counted with the minimap's).
Item {
    id: root

    readonly property bool wanted: ToileService.available && ToileService.overview
    // The places' morph (OverviewPlacesView.appear): the window stays while they morph out.
    property real _appear: 0

    // retours-5 patch: a toile too old to take the overview's clicks itself (its hello does not name
    // `overview_pick`: a click there would reach the app, not zoom): the capsule says once that the
    // beta session must restart.
    onWantedChanged: {
        if (root.wanted)
            ToileService.need("overview_pick");

    }

    function _screenNamed(name) {
        let screens = Quickshell.screens;
        for (let i = 0; i < screens.length; i++) {
            if (screens[i].name === name)
                return screens[i];

        }
        return null;
    }

    Loader {
        id: placesLoader

        active: (root.wanted || root._appear > 0) && root._screenNamed(ToileService.monitor) !== null

        sourceComponent: PanelWindow {
            id: surface

            screen: root._screenNamed(ToileService.monitor)
            color: "transparent"
            focusable: false
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "minflair-overview-places"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            Component.onCompleted: ToileService.watch(true)
            Component.onDestruction: ToileService.watch(false)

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
                shown: root.wanted
                onAppearChanged: root._appear = placesView.appear
                Component.onDestruction: root._appear = 0
            }

            // No input at all: toile handles the overview's clicks.
            mask: Region {
            }

        }

    }

}
