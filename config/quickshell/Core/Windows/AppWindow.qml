import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Components
import qs.Core.Services

FloatingWindow {
    id: root

    property string widgetId: ""
    property string windowTitle: ""
    property string windowIcon: ""
    default property alias content: innerLayout.data
    property color backgroundColor: Theme.opaqueBg
    property int contentPadding: Constants.sizeLg
    property bool isOpen: false
    property bool _windowVisible: false

    // One of the HUD's own windows (Settings, the cheat sheet...) has the keyboard: the
    // notification bubbles stand back (AppState.activeHudWindow), so as not to cover its title.
    readonly property bool hudActive: root._windowVisible && frameLayout.Window.active

    signal windowClosed()
    signal fullyClosed()
    signal windowReadyForFocus()

    function triggerDelayedFocus() {
        focusDelayTimer.start();
    }

    onHudActiveChanged: {
        if (root.hudActive)
            AppState.activeHudWindow = root.widgetId;
        else if (AppState.activeHudWindow === root.widgetId)
            AppState.activeHudWindow = "";
    }
    Component.onDestruction: {
        if (AppState.activeHudWindow === root.widgetId)
            AppState.activeHudWindow = "";
    }
    title: windowTitle
    color: backgroundColor
    visible: _windowVisible
    onClosed: {
        isOpen = false;
    }
    onIsOpenChanged: {
        if (isOpen) {
            root._windowVisible = true;
            focusDelayTimer.start();
        } else {
            root._windowVisible = false;
            root.windowClosed();
            root.fullyClosed();
        }
    }

    Timer {
        id: focusDelayTimer

        interval: 50
        repeat: false
        onTriggered: root.windowReadyForFocus()
    }

    ColumnLayout {
        id: frameLayout

        anchors.fill: parent
        anchors.margins: root.contentPadding
        spacing: root.contentPadding > 0 ? Constants.sizeLg : 0
        opacity: root.isOpen ? 1 : 0

        ColumnLayout {
            id: innerLayout

            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: root.contentPadding > 0 ? Constants.sizeLg : 0
        }

        Behavior on opacity {
            NumberAnimation {
                duration: HyprlandService.enableAnimations ? Constants.animFast : 0
                easing.type: Easing.OutQuad
            }

        }

    }

}
