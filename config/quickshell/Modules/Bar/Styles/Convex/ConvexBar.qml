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
    readonly property real centerX: Math.round((root.width - centerWidth) / 2)
    readonly property bool isOccupied: convexCenter.isOccupied
    readonly property bool isExpanded: true
    readonly property string activeBarStyle: "convex"
    // The band of the notification bubbles under the notch (this item's coordinates, the window's),
    // or null: ConvexDesktop adds it to its input mask.
    readonly property var bubbleMask: bubbles.maskRect

    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    height: root.baseBarHeight

    ConvexShape {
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
        maxBubbleWidth: Math.max(minBubbleWidth, convexCenter.notifW - convexCenter.flareW * 2)
        bubbleRadius: Constants.sizeLg
        suspended: convexCenter.isOverlayActive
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

}
