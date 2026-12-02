import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Components
import qs.Core.Services

QuickSettingsTile {
    id: root

    property bool isLimitActive: false
    property bool isVisible: true
    property bool disabled: false
    readonly property string batteryStateText: {
        if (!SystemInfoService.hasBattery)
            return Constants.pick("Pas de batterie", "No battery");

        let status = SystemInfoService.batteryStatus;
        if (!status || status === "Unknown")
            return Constants.percent(SystemInfoService.batteryLevel);

        // The kernel's words (power_supply status), in the HUD's language.
        let words = {
            "Charging": Constants.pick("En charge", "Charging"),
            "Discharging": Constants.pick("Sur batterie", "Discharging"),
            "Full": Constants.pick("Pleine", "Full"),
            "Not charging": Constants.pick("Pas en charge", "Not charging")
        };
        return Constants.percent(SystemInfoService.batteryLevel) + " • " + (words[status] || status);
    }

    isActive: root.isLimitActive
    icon: (SystemInfoService.batteryStatus === "Charging" || root.isActive) ? "charger-filled" : "charger"
    label: Constants.pick("Batterie", "Battery")
    subtitle: root.batteryStateText
    onMenuClicked: clicked()
    onClicked: {
        if (!root.disabled)
            toggleProcess.running = true;

    }

    Timer {
        id: updateTimer

        interval: 5000
        running: root.isVisible
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            statusProcess.running = true;
        }
    }

    Process {
        id: statusProcess

        command: [Quickshell.shellDir + "/Scripts/system/toggle_battery_limit.sh", "status"]

        stdout: SplitParser {
            onRead: (data) => {
                if (!data)
                    return ;

                let val = data.trim();
                root.visible = true;
                if (val === "1") {
                    root.isLimitActive = true;
                    root.disabled = false;
                } else if (val === "0") {
                    root.isLimitActive = false;
                    root.disabled = false;
                } else if (val === "unsupported") {
                    root.disabled = true;
                    root.isLimitActive = false;
                }
            }
        }

    }

    Process {
        id: toggleProcess

        command: ["sudo", Quickshell.shellDir + "/Scripts/system/toggle_battery_limit.sh", "toggle"]
        onRunningChanged: {
            if (!running)
                statusProcess.running = true;

        }

        stdout: SplitParser {
            onRead: (data) => {
                if (data && data.trim() === "1")
                    root.isLimitActive = true;
                else if (data && data.trim() === "0")
                    root.isLimitActive = false;
            }
        }

    }

}
