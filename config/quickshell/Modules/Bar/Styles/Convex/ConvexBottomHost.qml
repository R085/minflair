import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Bar.Styles.Convex
import qs.Modules.Clipboard
import qs.Modules.Launcher
import qs.Modules.PowerMenu
import qs.Modules.ScreenCapture
import qs.Modules.WallpaperSelector
import "../../../../Core/Components" as Morphing
import "../../../../Core/Utils/HudLayer.js" as Hud

// The drawer on the frame's bottom band (launcher, clipboard, wallpapers, power menu, screen
// capture). It fills its parent and is born from the band, at the middle of its bottom side, and
// folds back into it, in the minimap's language (EdgeMorph). A switch between two of its panels
// while it shows glides its size and cross-fades the content. Nothing runs at rest.
Item {
    id: root

    property int edge: Qt.BottomEdge
    // The frame's band under the drawer.
    property int bezelSize: Constants.sizeXs
    readonly property bool isBottom: true
    readonly property string activeWidgetId: {
        if (AppState.isWidgetOpen("launcher"))
            return "launcher";

        if (AppState.isWidgetOpen("clipboard"))
            return "clipboard";

        if (AppState.isWidgetOpen("wallpaper"))
            return "wallpaper";

        if (AppState.isWidgetOpen("powerMenu"))
            return "powerMenu";

        if (AppState.isWidgetOpen("screenshot"))
            return "screenshot";

        return "";
    }
    property string displayedWidgetId: ""
    readonly property bool isOpen: activeWidgetId !== ""
    property bool _visible: false
    // Where the drawer takes input (its morph's mask), or null folded.
    readonly property var maskRect: contentContainer.maskRect
    // The largest the drawer gets with the panel it shows ({w, h}): its content's largest (a list
    // that grows as results come, an app's actions unfolded: `maxImplicitHeight`), for a host that
    // sizes a layer for it. 0 x 0 with nothing loaded.
    readonly property var maxOpenSize: ({
        "w": root.targetWidth,
        "h": root.contentHeight > 0 ? Math.max(root.contentHeight, (loader.item && loader.item.maxImplicitHeight > 0) ? loader.item.maxImplicitHeight : 0) + root.safeMarginY : 0
    })
    // The drawer may start its morph: a host that draws it in a layer of its own holds it until the
    // layer has the size it needs (SidebarWindow.openGate). Closing never waits.
    property bool openGate: true
    property bool _morphOpen: false
    // Split decision 13: a switch to another panel while the drawer shows takes room first, then
    // content. The host's layer has room for any of its panels while the drawer shows (ConvexPanels;
    // the next panel's size is known only once it is loaded, and a layer that grows while it shows
    // has Qt draw its first buffer of the new size with the former layout) and says `layerReady`;
    // the next panel is loaded only then (`switching` until it is).
    property bool layerReady: true
    property string _pendingWidget: ""
    readonly property bool switching: root._pendingWidget !== ""
    readonly property bool isCompactWidget: displayedWidgetId === "powerMenu" || displayedWidgetId === "screenshot"
    // The frame's curve (the windows' radius; a compact panel keeps a small one) and its concave
    // join to the band.
    property int cornerRadius: isCompactWidget ? Constants.sizeMd : Constants.frameRadius
    property int flareRadius: Constants.frameFlare
    property int contentPadding: isCompactWidget ? 0 : Constants.sizeLg
    property color backgroundColor: Theme.bg
    property real contentWidth: loader.item ? (loader.item.implicitWidth > 0 ? loader.item.implicitWidth : loader.item.width) : 0
    property real contentHeight: loader.item ? (loader.item.implicitHeight > 0 ? loader.item.implicitHeight : loader.item.height) : 0
    // A flare and the padding on each side.
    property real safeMarginX: (flareRadius + contentPadding) * 2
    property real safeMarginY: isCompactWidget ? 0 : (contentPadding * 2)
    property real contentCrossFade: 1
    property real targetWidth: contentWidth > 0 ? contentWidth + safeMarginX : 0
    property real targetHeight: contentHeight > 0 ? contentHeight + safeMarginY : 0
    property real smoothWidth: targetWidth
    property real smoothHeight: targetHeight
    readonly property bool animationsOn: Constants.durationFactor > 0
    // The drawer open, in this item's coordinates: centred, standing on the bottom band.
    readonly property var openRect: ({
        "x": Math.round((root.width - root.smoothWidth) / 2),
        "y": Math.round(root.height - root.bezelSize - root.smoothHeight),
        "w": Math.round(root.smoothWidth),
        "h": Math.round(root.smoothHeight),
        "r": root.cornerRadius
    })
    // A switch of panel while the drawer shows glides; sizes known before it shows land at once.
    readonly property bool _glide: root.animationsOn && root._visible
    readonly property Component activeSourceComponent: {
        switch (displayedWidgetId) {
        case "launcher":
            return launcherComp;
        case "clipboard":
            return clipboardComp;
        case "wallpaper":
            return wallpaperComp;
        case "powerMenu":
            return powerMenuComp;
        case "screenshot":
            return screenshotComp;
        default:
            return null;
        }
    }

    // Its shape while it shows ({x, y, w, h, path}), or null: the frame's bands cast no shadow on it.
    readonly property var silhouette: contentContainer.shown ? ({
        "x": contentContainer.x,
        "y": contentContainer.y,
        "w": contentContainer.width,
        "h": contentContainer.height,
        "path": bg.path
    }) : null

    signal fullyClosed()

    // The switch waiting for room, once the bindings have settled and the layer has it.
    function _trySwitch() {
        if (root._pendingWidget === "")
            return ;

        if (!root.isOpen || root.activeWidgetId === "" || root.activeWidgetId === root.displayedWidgetId) {
            root._pendingWidget = "";
            return ;
        }
        root._pendingWidget = root.activeWidgetId;
        if (!root.layerReady)
            return ;

        // The content first, then the switch is over (never a moment with neither).
        root.contentCrossFade = 0;
        root.displayedWidgetId = root.activeWidgetId;
        contentFadeTimer.restart();
        root._pendingWidget = "";
    }

    // HudLayer.js gateStep (node-tested): opening waits for the layer, closing never waits; closed
    // while its gate still held it, nothing ever showed: folded already, handed back once.
    function _syncMorph() {
        const next = Hud.gateStep({
            "open": root.isOpen,
            "gate": root.openGate,
            "morphOpen": root._morphOpen,
            "shown": contentContainer.shown,
            "visible": root._visible
        });
        root._morphOpen = next.morphOpen;
        if (next.folded) {
            root._visible = false;
            root.displayedWidgetId = "";
            root.fullyClosed();
        }
    }

    function close() {
        if (root.activeWidgetId !== "")
            AppState.closeWidget(root.activeWidgetId);
        else
            AppState.closeAllWidgets();
    }

    function activateCurrentItem() {
        if (!loader.item)
            return ;

        if ("widget" in loader.item || loader.item.hasOwnProperty("widget"))
            loader.item.widget = widgetProxy;

        if (typeof loader.item.resetLauncher === "function")
            loader.item.resetLauncher();

        if (typeof loader.item.resetClipboard === "function")
            loader.item.resetClipboard();

        if (typeof loader.item.resetWallpaperSelector === "function")
            loader.item.resetWallpaperSelector();

        if (typeof loader.item.resetPowerMenu === "function")
            loader.item.resetPowerMenu();

        if (typeof loader.item.resetScreenCapture === "function")
            loader.item.resetScreenCapture();

        Qt.callLater(() => {
            if (loader.item) {
                if (loader.item.initialFocusItem)
                    loader.item.initialFocusItem.forceActiveFocus();
                else if (typeof loader.item.forceActiveFocus === "function")
                    loader.item.forceActiveFocus();
            }
        });
    }

    visible: _visible
    onActiveWidgetIdChanged: {
        if (activeWidgetId !== "") {
            if (isOpen && displayedWidgetId !== "" && displayedWidgetId !== activeWidgetId) {
                // Switching widgets while drawer is already open: room first (_trySwitch), then the
                // content morphs the container and fades in.
                _pendingWidget = activeWidgetId;
                Qt.callLater(root._trySwitch);
            } else {
                displayedWidgetId = activeWidgetId;
                contentCrossFade = 1;
            }
        }
    }
    onIsOpenChanged: {
        if (!isOpen)
            _pendingWidget = "";

        if (isOpen) {
            // The content first, so that its size is known before the surface shows.
            if (activeWidgetId !== "")
                displayedWidgetId = activeWidgetId;

            _visible = true;
            activateCurrentItem();
        }
        // Closing: the drawer folds; the end of the fold unloads it (at once with animations off).
        root._syncMorph();
    }
    onOpenGateChanged: root._syncMorph()
    onLayerReadyChanged: Qt.callLater(root._trySwitch)

    Timer {
        id: contentFadeTimer

        interval: 35
        repeat: false
        onTriggered: {
            contentCrossFade = 1;
            root.activateCurrentItem();
        }
    }

    // Its edge over the windows (outline; a light shadow without Hyprland's), under it.
    Morphing.SurfaceEdge {
        x: contentContainer.x
        y: contentContainer.y
        width: contentContainer.width
        height: contentContainer.height
        visible: contentContainer.shown
        path: visible ? bg.path : ""
    }

    Morphing.EdgeMorph {
        id: contentContainer

        objectName: "drawerMorph"
        open: root._morphOpen
        openRect: root.openRect
        bounds: ({
            "x": 0,
            "y": 0,
            "w": root.width,
            "h": root.height
        })
        seedDepth: 0
        seedLength: root.cornerRadius * 2
        openDuration: Constants.animExpressive
        closeDuration: Constants.animNormal
        animationsOn: root.animationsOn
        // The content is cut along the drawer's shape while it morphs.
        shape: bg
        Keys.forwardTo: (loader.item && loader.item.initialFocusItem) ? [loader.item.initialFocusItem] : []
        Keys.enabled: root.isOpen
        Keys.onEscapePressed: {
            root.close();
        }
        onFoldDone: {
            if (root.isOpen)
                return ;

            root._visible = false;
            root.displayedWidgetId = "";
            root.fullyClosed();
        }

        ConvexDrawerShape {
            id: bg

            anchors.fill: parent
            color: root.backgroundColor
            cornerRadius: root.cornerRadius
            flareRadius: root.flareRadius
            edge: root.edge
            enableShadow: false
        }

        contentData: Loader {
            id: loader

            sourceComponent: root.activeSourceComponent
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Math.round(root.safeMarginY / 2)
            width: root.contentWidth
            height: root.contentHeight
            opacity: root.contentCrossFade
            onLoaded: {
                root.activateCurrentItem();
            }
        }

    }

    QtObject {
        id: widgetProxy

        property bool isOpen: root.isOpen
        property int cornerRadius: root.cornerRadius
        property int preferredWidth: root.contentWidth
        property int preferredHeight: root.contentHeight

        function close() {
            root.close();
        }

        onIsOpenChanged: {
            if (!isOpen && root.isOpen)
                root.close();

        }
    }

    Binding {
        target: widgetProxy
        property: "isOpen"
        value: root.isOpen
    }

    Component {
        id: launcherComp

        LauncherContent {
            widget: widgetProxy
        }

    }

    Component {
        id: clipboardComp

        ClipboardContent {
            widget: widgetProxy
        }

    }

    Component {
        id: wallpaperComp

        WallpaperSelectorContent {
            widget: widgetProxy
        }

    }

    Component {
        id: powerMenuComp

        PowerMenuContent {
            widget: widgetProxy
        }

    }

    Component {
        id: screenshotComp

        ScreenCaptureContent {
            widget: widgetProxy
        }

    }

    // A switch of panel while the drawer shows
    Behavior on smoothHeight {
        enabled: root._glide

        NumberAnimation {
            duration: Constants.animSlow
            easing.type: Easing.OutQuint
        }

    }

    Behavior on smoothWidth {
        enabled: root._glide

        NumberAnimation {
            duration: Constants.animSlow
            easing.type: Easing.OutQuint
        }

    }

    Behavior on cornerRadius {
        enabled: root._glide

        NumberAnimation {
            duration: Constants.animSlow
            easing.type: Easing.OutQuint
        }

    }

    Behavior on contentCrossFade {
        enabled: HyprlandService.enableAnimations

        NumberAnimation {
            duration: Constants.animFast
            easing.type: Easing.OutCubic
        }

    }

}
