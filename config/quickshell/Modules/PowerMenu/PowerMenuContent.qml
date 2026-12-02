import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Components
import qs.Core.Services
import "../../Core/Utils/runtime_dir.js" as RuntimeDir

Item {
    id: root

    property var widget: null
    property var menuModel: [{
        "id": "lock",
        "label": Constants.pick("Verrouiller", "Lock"),
        "icon": "lock",
        "command": ["sh", "-c", "sleep 0.3; socat - \"UNIX-CONNECT:$1\"", "sh", RuntimeDir.socket(Quickshell.env("MINFLAIR_RUNTIME_DIR"), "lockScreen")],
        "confirm": false
    }, {
        "id": "suspend",
        "label": Constants.pick("Mettre en veille", "Suspend"),
        "icon": "moon",
        "command": ["sh", "-c", "mpc -q pause; amixer set Master mute; systemctl suspend"],
        "confirm": true
    }, {
        "id": "logout",
        "label": Constants.pick("Se déconnecter", "Log out"),
        "icon": "logout",
        "command": ["sh", "-c", "if command -v uwsm >/dev/null 2>&1 && uwsm check is-active 2>/dev/null; then uwsm stop; else hyprctl dispatch 'hl.dsp.exit()' || loginctl terminate-user \"\"; fi"],
        "confirm": true
    }, {
        "id": "reboot",
        "label": Constants.pick("Redémarrer", "Restart"),
        "icon": "reload",
        "command": ["systemctl", "reboot"],
        "confirm": true
    }, {
        "id": "shutdown",
        "label": Constants.pick("Éteindre", "Shut down"),
        "icon": "power",
        "command": ["systemctl", "poweroff"],
        "confirm": true
    }]
    property int pendingActionIndex: -1
    property alias initialFocusItem: menuView
    readonly property int buttonWidth: 64
    readonly property int buttonHeight: Constants.size5Xl

    function closeWidget() {
        if (root.widget && typeof root.widget.close === "function")
            root.widget.close();
        else if (root.widget && root.widget.close !== undefined)
            root.widget.close();
        else if (root.widget && root.widget.isOpen !== undefined)
            root.widget.isOpen = false;
        AppState.activeWidget = "";
        root.pendingActionIndex = -1;
    }

    function runAction(index) {
        if (index >= 0 && index < root.menuModel.length) {
            let modelData = root.menuModel[index];
            if (modelData.confirm) {
                root.pendingActionIndex = index;
            } else {
                actionProc.command = modelData.command;
                actionProc.startDetached();
                root.closeWidget();
            }
        }
    }

    function resetPowerMenu() {
        root.pendingActionIndex = -1;
        menuView.currentIndex = 0;
        menuView.forceActiveFocus();
    }

    implicitWidth: buttonWidth * root.menuModel.length
    implicitHeight: buttonHeight
    width: implicitWidth
    height: implicitHeight
    Component.onCompleted: {
        resetPowerMenu();
    }
    onPendingActionIndexChanged: {
        if (pendingActionIndex === -1) {
            menuView.forceActiveFocus();
        } else {
            confirmMenu.currentIndex = 0;
            confirmMenu.forceActiveFocus();
        }
    }

    Process {
        id: actionProc
    }

    ActionMenu {
        id: menuView

        anchors.fill: parent
        visible: opacity > 0
        opacity: root.pendingActionIndex === -1 ? 1 : 0
        scale: root.pendingActionIndex === -1 ? 1 : 0.95
        enabled: root.pendingActionIndex === -1
        actionModel: root.menuModel
        onActionTriggered: (index) => {
            root.runAction(index);
        }

        Behavior on opacity {
            NumberAnimation {
                duration: Constants.animNormal
                easing.type: Easing.OutCubic
            }

        }

        Behavior on scale {
            NumberAnimation {
                duration: Constants.animNormal
                easing.type: Constants.easeStandard
            }

        }

    }

    RowLayout {
        id: confirmView

        anchors.fill: parent
        visible: opacity > 0
        opacity: root.pendingActionIndex !== -1 ? 1 : 0
        scale: root.pendingActionIndex !== -1 ? 1 : 0.95
        enabled: root.pendingActionIndex !== -1
        spacing: 0

        Item {
            Layout.preferredWidth: Constants.sizeLg
        }

        ThemedText {
            // « Redémarrer ? » (no-break space before « ? »), "Restart?".
            text: (root.pendingActionIndex !== -1 ? root.menuModel[root.pendingActionIndex].label : "") + Constants.pick("\u00a0?", "?")
            font.bold: true
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignLeft
        }

        ActionMenu {
            id: confirmMenu

            actionModel: [{
                "label": Constants.pick("Annuler", "Cancel"),
                "icon": "x"
            }, {
                "label": Constants.pick("Confirmer", "Confirm"),
                "icon": "check"
            }]
            onActionTriggered: (index) => {
                if (index === 1) {
                    let modelData = root.menuModel[root.pendingActionIndex];
                    actionProc.command = modelData.command;
                    actionProc.startDetached();
                    root.closeWidget();
                } else {
                    root.pendingActionIndex = -1;
                }
            }
        }

        Behavior on opacity {
            NumberAnimation {
                duration: Constants.animNormal
                easing.type: Easing.OutCubic
            }

        }

        Behavior on scale {
            NumberAnimation {
                duration: Constants.animNormal
                easing.type: Constants.easeStandard
            }

        }

    }

}
