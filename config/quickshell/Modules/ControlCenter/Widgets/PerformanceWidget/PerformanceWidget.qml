import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Core.Windows

Card {
    id: root

    property string powerProfile: SystemInfoService.powerProfile
    property var profilesList: {
        let m = ["power-saver", "balanced"];
        if (SystemInfoService.hasPerformanceProfile)
            m.push("performance");

        return m;
    }

    cardRadius: Constants.sizeSm
    useBorder: false
    backgroundColor: Theme.bgSecondary
    contentPadding: Constants.sizeLg

    ColumnLayout {
        anchors.fill: parent
        spacing: Constants.sizeLg

        ThemedSelect {
            id: profileSelect

            label: Constants.pick("Profil d'énergie", "Power profile")
            comboWidth: 140
            description: {
                let p = root.powerProfile;
                if (p === "power-saver")
                    return Constants.pick("Économise la batterie", "Saves battery");

                if (p === "balanced")
                    return Constants.pick("Profil standard", "Standard profile");

                if (p === "performance")
                    return Constants.pick("Performances maximales", "Maximum performance");

                return "";
            }
            textMap: ({
                "power-saver": Constants.pick("Économie", "Power saver"),
                "balanced": Constants.pick("Équilibré", "Balanced"),
                "performance": Constants.pick("Performances", "Performance")
            })
            model: root.profilesList
            Component.onCompleted: {
                for (let i = 0; i < root.profilesList.length; i++) {
                    if (root.profilesList[i] === SystemInfoService.powerProfile) {
                        profileSelect.currentIndex = i;
                        return ;
                    }
                }
                profileSelect.currentIndex = 0;
            }
            onActivated: (index) => {
                SystemInfoService.applyProfile(root.profilesList[index]);
            }

            Connections {
                function onPowerProfileChanged() {
                    for (let i = 0; i < root.profilesList.length; i++) {
                        if (root.profilesList[i] === SystemInfoService.powerProfile) {
                            profileSelect.currentIndex = i;
                            return ;
                        }
                    }
                    profileSelect.currentIndex = 0;
                }

                target: SystemInfoService
            }

        }

    }

}
