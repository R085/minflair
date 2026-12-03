import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Core
import qs.Core.Services
import qs.Core.Windows

Item {
    id: root

    property string widgetId: "dashboard"
    property bool isOpen: false
    readonly property bool _visible: contentLoader.item ? contentLoader.item._visible : false
    // Where its panel takes input (SidebarWindow.maskRect), or null.
    readonly property var maskRect: contentLoader.item ? contentLoader.item.maskRect : null
    // Its shape while it shows (SidebarWindow.silhouette), or null.
    readonly property var silhouette: contentLoader.item ? contentLoader.item.silhouette : null
    // The panel open, in the screen's coordinates (SidebarWindow.openRect, its target width), or
    // null: for a host that sizes a layer for it.
    readonly property var openRect: contentLoader.item ? contentLoader.item.openRect : null
    readonly property int panelWidth: contentLoader.item ? contentLoader.item.targetWidth : 0
    // SidebarWindow.openGate.
    property bool openGate: true

    signal widgetOpened()
    signal widgetClosed()
    signal fullyClosed()

    onIsOpenChanged: {
        if (contentLoader.item && contentLoader.item.isOpen !== root.isOpen)
            contentLoader.item.isOpen = root.isOpen;

    }

    Loader {
        id: contentLoader

        anchors.fill: parent
        sourceComponent: sidebarComponent
        onStatusChanged: {
            if (status === Loader.Ready && item)
                item.isOpen = root.isOpen;

        }
    }

    Connections {
        function onIsOpenChanged() {
            if (contentLoader.item && root.isOpen !== contentLoader.item.isOpen)
                root.isOpen = contentLoader.item.isOpen;

        }

        function onWidgetOpened() {
            root.widgetOpened();
        }

        function onWidgetClosed() {
            root.widgetClosed();
        }

        function onFullyClosed() {
            root.fullyClosed();
        }

        target: contentLoader.item
        ignoreUnknownSignals: true
    }

    // SidebarWindow for convex mode (left side, vertical)
    Component {
        id: sidebarComponent

        SidebarWindow {
            id: sidebarWindow

            widgetId: root.widgetId
            isOpen: root.isOpen
            openGate: root.openGate
            anchors.fill: parent
            positionAtLeft: true
            // Anchored at the top (born from the band's top end): typing in the search field
            // changes the height under it, the field never moves.
            alignTop: true
            backgroundColor: Theme.bg
            preferredWidth: sideContent.implicitWidth + (Constants.sizeLg * 2) + 8
            contentHeight: sideContent.implicitHeight

            Flickable {
                id: sideFlickable

                Layout.fillWidth: true
                Layout.fillHeight: true
                implicitWidth: sideContent.implicitWidth
                implicitHeight: sideContent.implicitHeight
                contentWidth: width
                contentHeight: sideContent.implicitHeight
                clip: true
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds

                DashboardContent {
                    id: sideContent

                    width: sideFlickable.width
                    widget: sidebarWindow
                    flickable: sideFlickable
                }

                ScrollIndicator.vertical: ScrollIndicator {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    visible: sideFlickable.contentHeight > sideFlickable.height
                }

            }

        }

    }

    Binding on isOpen {
        value: AppState.isWidgetOpen(root.widgetId)
    }

}
