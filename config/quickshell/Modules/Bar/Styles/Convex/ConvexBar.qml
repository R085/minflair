import QtQuick
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Bar
import qs.Modules.Bar.Components
import qs.Modules.Notifications as NotificationsModule
import "../../../../Core/Utils/NotifBubbles.js" as Bubbles

Item {
    id: root

    property var notificationService: null
    property var mainPanelWidget: null
    property var controlCenterWidget: null
    property var notificationsCenterWidget: null
    readonly property real baseBarHeight: BarStyleConfig.barHeight("convex")
    readonly property real leftWidth: leftSection.width
    readonly property real rightWidth: rightSection.width
    readonly property real centerWidth: convexCenter.currentWidth
    readonly property real centerHeight: convexCenter.currentHeight
    // The most the capsule takes down from the top while it moves (with its row's tooltip), and
    // whether it is still (ConvexDesktop: the top band's layer).
    readonly property real centerReach: convexCenter.reachHeight + convexCenter.tooltipRoom
    readonly property bool centerSettled: convexCenter.settled
    // Bubbles are on screen (shown, or still leaving).
    readonly property bool bubblesPresent: bubbles.present
    readonly property real centerX: Math.round((root.width - centerWidth) / 2)
    readonly property bool isOccupied: convexCenter.isOccupied
    readonly property bool isExpanded: true
    readonly property string activeBarStyle: "convex"
    // The band of the notification bubbles under the notch (this item's coordinates, the window's),
    // or null: ConvexDesktop adds it to its input mask.
    readonly property var bubbleMask: bubbles.maskRect
    // toile's camera sits on a window it maximized, on this screen (ConvexDesktop): the band
    // between the capsules fills down to the bar's base, the frame's colour above the window,
    // whose top corners meet the frame's as on the other sides (retours-6 audit D n° 2). In and
    // out on the common motion (the camera's glide), instant with the animations off; nothing
    // runs at rest.
    property bool bandFilled: false
    property real bandFill: bandFilled ? 1 : 0

    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    height: root.baseBarHeight

    // The capsule's edge over the windows while it is more than its idle pill (a notification, an
    // OSD, its row, a panel): outline, and a light shadow without Hyprland's. Under the shape.
    SurfaceEdge {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: barShape.height
        z: -1
        visible: opacity > 0
        opacity: convexCenter.isOccupied ? 1 : 0
        path: visible ? barShape.centerEdgePath(barShape.topBezel, barShape.flareWidth, barShape.flareHeight, barShape.bottomRadius, barShape.centerX, barShape.centerW, barShape.centerHeight, barShape.baseHeight, barShape.centerBottomRadius, barShape.bandFill) : ""

        Behavior on opacity {
            NumberAnimation {
                duration: Constants.motionShort
                easing.type: Constants.easeStandard
            }

        }

    }

    ConvexShape {
        id: barShape

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: Math.max(root.baseBarHeight, root.centerHeight)
        baseHeight: root.baseBarHeight
        leftW: root.leftWidth
        centerX: root.centerX
        centerW: root.centerWidth
        centerHeight: root.centerHeight
        rightW: root.rightWidth
        z: -1
        enableShadow: false
        centerBottomRadius: convexCenter.currentRadius
        bandFill: root.bandFill
    }

    // A burst of notifications: the first in the notch, the next ones as bubbles born from its body,
    // under it (drawn behind the bar's shape, so that they come out of the notch).
    NotificationsModule.NotificationBubbles {
        id: bubbles

        z: -2
        width: root.width
        height: root.baseBarHeight
        notificationService: root.notificationService
        active: SettingsService.barConvexMode && !DisplayProfileService.gameModeActive
        capsuleRect: Bubbles.notchCapsule(root.centerX, root.centerWidth, root.centerHeight, convexCenter.flareW)
        maxBubbleWidth: Math.max(Constants.size5Xl * 4, convexCenter.notifW - convexCenter.flareW * 2)
        // One width for the whole stack: the capsule's body showing a notification, so that the
        // bubbles line up under it, edge to edge, with its radius.
        minBubbleWidth: maxBubbleWidth
        bubbleRadius: Constants.radiusCard
        // They stand back while a panel of the capsule is open and during toile's overview (its
        // places' numbers); while one of the HUD's own windows has the keyboard (its title), only
        // the normal ones do: a critical one stays.
        suspended: convexCenter.isOverlayActive || ToileService.overview
        suspendNormal: AppState.activeHudWindow !== ""
        externalHover: convexCenter.isNotifHovered
    }

    BarLeftSection {
        id: leftSection

        anchors.left: parent.left
        anchors.top: parent.top
        height: root.baseBarHeight
        mainPanelWidget: root.mainPanelWidget
        notificationService: root.notificationService
        sidePadding: 36
        mainBar: root
        contentMargin: Constants.sizeXs
    }

    ConvexCenter {
        id: convexCenter

        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        notificationService: root.notificationService
        mainBar: root
        extraPadding: Constants.size3Xl
    }

    BarRightSection {
        id: rightSection

        anchors.right: parent.right
        anchors.top: parent.top
        height: root.baseBarHeight
        notificationService: root.notificationService
        sidePadding: 36
        mainBar: root
        contentMargin: Constants.sizeXs
        controlCenterWidget: root.controlCenterWidget
        notificationsCenterWidget: root.notificationsCenterWidget
    }

    Behavior on bandFill {
        enabled: Constants.motionMedium > 0

        NumberAnimation {
            duration: Constants.motionMedium
            easing.type: Constants.easeStandard
        }

    }

}
