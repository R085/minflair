pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Core.Services

// retours-4 L2: the places drawn on the canvas during toile's overview (OverviewPlacesView), on
// toile's monitor: their outlines in the Bottom layer (under the windows, over the wallpaper, no
// input), their numbers in the Top layer (retours-6 MD: above the windows, a window never hides
// which place is where; retours-7 parked: a click on a number's pill goes there, a double-click
// renames the workspace, every other click stays toile's). Mapped only while the overview is on and while its places morph out; it watches toile's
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

        // The outlines' copy watches toile (one reference for both layers: same life) and keeps
        // the windows while the places morph out.
        sourceComponent: OverviewPlacesLayer {
            outlinesLayer: true
            screen: root._screenNamed(ToileService.monitor)
            shown: root.wanted
            onAppearChanged: root._appear = appear
            Component.onCompleted: ToileService.watch(true)
            Component.onDestruction: {
                ToileService.watch(false);
                root._appear = 0;
            }
        }

    }

    Loader {
        id: labelsLoader

        active: placesLoader.active

        sourceComponent: OverviewPlacesLayer {
            outlinesLayer: false
            screen: root._screenNamed(ToileService.monitor)
            shown: root.wanted
        }

    }

}
