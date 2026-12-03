import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import qs.Core
import "../Components"
import qs.Core.Services

// A sidebar against the frame's left or right band (the dashboard, the control centre, the
// notification centre, a tray menu). It is born from the band, at its anchor point (the middle of
// its side, or its top end with `alignTop`), and folds back into it, in the minimap's language
// (EdgeMorph): no slide, no pop. Its size and place glide when its content changes while it shows.
//
// `_visible` (the surface is drawn) falls and `fullyClosed` is emitted when the fold ends, or at
// once with animations off (Constants.durationFactor === 0: power saver, Hyprland's animations
// off, game mode). Nothing runs at rest.
Item {
    id: root

    property string widgetId: ""
    property bool isOpen: false
    property bool positionAtLeft: false
    // The frame's curve (the windows' radius) and its concave join to the band.
    property int cornerRadius: Constants.frameRadius
    // That curve's cubic handle (Constants.frameKappa: 0.552285 for Hyprland's circle).
    property real cornerKappa: Constants.frameKappa
    property int contentPadding: Constants.padPanel
    property int flareHeight: Constants.frameFlare
    property int flareWidth: Constants.frameFlare
    property bool alignTop: false
    // The panel may start its morph: a host that draws it in a layer of its own (HudLayer) holds it
    // until the layer has the size the open panel needs (a layer resized while it shows would show
    // its last frame stretched). Closing never waits; a gate that drops while the panel shows (its
    // layer growing) changes nothing.
    property bool openGate: true
    property int topOffset: (SettingsService.barStyle === "convex" ? 48 : 24)
    readonly property int verticalPadding: flareHeight + contentPadding
    default property alias content: innerLayout.data
    property int _screenHeight: 1080
    property int _screenWidth: 1920
    property int preferredHeight: 0
    property int preferredWidth: 0
    property int contentWidth: -1
    property int contentHeight: -1
    readonly property int widgetWidth: (contentWidth > 0 ? contentWidth : innerLayout.implicitWidth) + contentPadding * 2
    readonly property int widgetHeight: (contentHeight > 0 ? contentHeight : innerLayout.implicitHeight) + (root.verticalPadding * 2)
    property int targetHeight: preferredHeight > 0 ? preferredHeight : (_screenHeight > 0 ? Math.min(widgetHeight, _screenHeight - 120) : widgetHeight)
    property real smoothHeight: targetHeight
    property int targetWidth: preferredWidth > 0 ? preferredWidth : widgetWidth
    property real smoothWidth: targetWidth
    property real smoothY: root.alignTop ? root.topOffset : (root._screenHeight - root.targetHeight) / 2
    readonly property bool animationsOn: Constants.durationFactor > 0
    property int animationDuration: Constants.motionLong
    readonly property int closeDuration: Constants.motionMedium
    property color backgroundColor: Theme.bg
    property bool animateHeight: false
    property bool _visible: false
    // The frame's band the panel's shape starts from (convex: the side bands), and is born from.
    readonly property int bandDepth: SettingsService.barStyle === "convex" ? 8 : 0
    // The panel open, in this item's coordinates (it fills the screen).
    readonly property var openRect: ({
        "x": root.positionAtLeft ? 0 : Math.round(root._screenWidth - root.smoothWidth),
        "y": Math.round(root.smoothY),
        "w": Math.round(root.smoothWidth),
        "h": Math.round(root.smoothHeight),
        "r": root.cornerRadius
    })
    // A change of content while the panel shows glides; sizes known before it shows land at once.
    readonly property bool _glide: root.animationsOn && root._visible
    // Where the panel takes input (its morph's mask: the union of where it starts and where it
    // goes; the open rect at rest; null folded), for a host that keeps an exact input mask.
    readonly property var maskRect: morph.maskRect
    // Its shape while it shows ({x, y, w, h, path}: the path in its own box, placed on the screen),
    // or null: the frame's bands cast no shadow on it (ConvexFrameBand).
    readonly property var silhouette: morph.shown ? ({
        "x": morph.x,
        "y": morph.y,
        "w": morph.width,
        "h": morph.height,
        "path": root._shapePath
    }) : null

    signal widgetOpened()
    signal widgetClosed()
    signal fullyClosed()

    function close() {
        if (widgetId !== "")
            AppState.closeWidget(widgetId);
        else
            root.isOpen = false;
    }

    // The panel's outline at the morph's size, built once per change: the background (which
    // fills the morph) and the edge both use it.
    readonly property string _shapePath: root._path(morph.width, morph.height)

    // The panel's outline at a size: open on the band's side (its root), along which the shape
    // closes; the background fills it, SurfaceEdge strokes it.
    function _path(w, h) {
        let tb = root.bandDepth;
        if (w <= tb || h <= 0)
            return "";

        let maxFw = Math.min(root.flareWidth, Math.max(0, (w - tb) * 0.35));
        let maxFh = Math.min(root.flareHeight, Math.max(0, h * 0.25));
        let maxR = Math.min(root.cornerRadius, Math.max(0, (w - tb - maxFw) * 0.5));
        let k = maxR * root.cornerKappa;
        let kf = maxFw * 0.552285;
        let kh = maxFh * 0.552285;
        if (root.positionAtLeft) {
            let p = `M ${tb} 0 `;
            p += `C ${tb} ${kh}, ${tb + kf} ${maxFh}, ${tb + maxFw} ${maxFh} `;
            p += `L ${w - maxR} ${maxFh} `;
            p += `C ${w - maxR + k} ${maxFh}, ${w} ${maxFh + maxR - k}, ${w} ${maxFh + maxR} `;
            p += `L ${w} ${h - maxFh - maxR} `;
            p += `C ${w} ${h - maxFh - maxR + k}, ${w - maxR + k} ${h - maxFh}, ${w - maxR} ${h - maxFh} `;
            p += `L ${tb + maxFw} ${h - maxFh} `;
            p += `C ${tb + kf} ${h - maxFh}, ${tb} ${h - kh}, ${tb} ${h} `;
            p += `Z`;
            return p;
        } else {
            let p = `M ${w - tb} 0 `;
            p += `C ${w - tb} ${kh}, ${w - tb - kf} ${maxFh}, ${w - tb - maxFw} ${maxFh} `;
            p += `L ${maxR} ${maxFh} `;
            p += `C ${maxR - k} ${maxFh}, 0 ${maxFh + maxR - k}, 0 ${maxFh + maxR} `;
            p += `L 0 ${h - maxFh - maxR} `;
            p += `C 0 ${h - maxFh - maxR + k}, ${maxR - k} ${h - maxFh}, ${maxR} ${h - maxFh} `;
            p += `L ${w - tb - maxFw} ${h - maxFh} `;
            p += `C ${w - tb - kf} ${h - maxFh}, ${w - tb} ${h - kh}, ${w - tb} ${h} `;
            p += `Z`;
            return p;
        }
    }

    function _syncOpen() {
        if (root.isOpen) {
            if (root.openGate)
                morph.open = true;
        } else if (morph.open || morph.shown) {
            morph.open = false;
        } else if (root._visible) {
            // Closed while its gate still held it: nothing ever showed, folded already.
            root._visible = false;
            root.fullyClosed();
        }
    }

    onWidthChanged: {
        if (width > 0)
            _screenWidth = width;

    }
    onHeightChanged: {
        if (height > 0)
            _screenHeight = height;

    }
    visible: _visible
    onOpenGateChanged: root._syncOpen()
    onIsOpenChanged: {
        if (isOpen) {
            _visible = true;
            root._syncOpen();
            root.widgetOpened();
        } else {
            root.widgetClosed();
            // Folds; the end of the fold hides the surface (at once with animations off).
            root._syncOpen();
        }
    }
    Component.onCompleted: {
        // Created open (a panel loaded to be shown): it opens from the band once laid out.
        if (root.isOpen) {
            root._visible = true;
            Qt.callLater(root._syncOpen);
        }
    }

    // A click beside the panel closes it; not the middle button (a middle click beside an open
    // panel does nothing; on toile's canvas a middle drag there moves the view).
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        enabled: root.isOpen
        onClicked: root.close()
    }

    // Its edge over the windows (outline; a light shadow without Hyprland's), under it.
    SurfaceEdge {
        x: morph.x
        y: morph.y
        width: morph.width
        height: morph.height
        visible: morph.shown
        path: visible ? root._shapePath : ""
    }

    // Born from the band at its anchor point, folded back into it.
    EdgeMorph {
        id: morph

        objectName: "sidebarMorph"
        openRect: root.openRect
        bounds: ({
            "x": 0,
            "y": 0,
            "w": root._screenWidth,
            "h": root._screenHeight
        })
        along: root.alignTop ? 0 : 0.5
        seedDepth: root.bandDepth
        seedLength: root.cornerRadius * 2
        openDuration: root.animationDuration
        closeDuration: root.closeDuration
        animationsOn: root.animationsOn
        // The content is cut along the panel's shape while it morphs.
        shape: bg
        onFoldDone: {
            if (root.isOpen)
                return;
            root._visible = false;
            root.fullyClosed();
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Shape {
            id: bg

            // The curve renderer antialiases the path itself, at any size and fractional place: no
            // multisampled layer (it was reallocated on every frame of a morph, as the surface
            // grows, and resampled at the surface's fractional position, which blurred its edge).
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: 0
                strokeColor: "transparent"
                fillColor: root.backgroundColor

                PathSvg {
                    path: root._shapePath
                }

            }

        }

        contentData: ColumnLayout {
            id: innerLayout

            x: root.contentPadding
            y: root.verticalPadding
            width: root.smoothWidth - root.contentPadding * 2
            height: root.smoothHeight - (root.verticalPadding * 2)
        }

    }

    Behavior on smoothY {
        enabled: root._glide

        NumberAnimation {
            duration: Constants.motionMedium
            easing.type: Constants.easeStandard
        }

    }

    Behavior on smoothHeight {
        enabled: root._glide

        NumberAnimation {
            duration: Constants.motionMedium
            easing.type: Constants.easeStandard
        }

    }

    Behavior on smoothWidth {
        enabled: root._glide

        NumberAnimation {
            duration: Constants.motionMedium
            easing.type: Constants.easeStandard
        }

    }

}
