import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Settings.Components

AppContainer {
    id: root

    property string osName: SystemStats.osName
    property string hostModel: SystemStats.hostModel
    property string kernel: SystemStats.kernel
    property string hostname: SystemStats.hostname
    property string username: SystemStats.username
    property string shell: SystemStats.shell
    property string wm: SystemStats.wm
    property string packages: SystemStats.packages
    property string display: SystemStats.display
    property string cpuModel: SystemStats.cpuModel
    property string cpuCores: SystemStats.cpuCores
    property string memTotal: SystemStats.memTotal
    property string diskTotal: SystemStats.diskTotal
    property string gpuName: SystemStats.gpuName

    // System Overview Hero Card
    Card {
        Layout.fillWidth: true
        contentPadding: Constants.sizeLg
        cardRadius: Constants.sizeSm
        useBorder: true

        RowLayout {
            spacing: Constants.sizeLg

            AnimatedMinflair {
                iconSize: Constants.size5Xl
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Constants.size2Xs

                ThemedText {
                    text: root.username + "@" + root.hostname
                    font.weight: Font.Bold
                    customSize: Constants.sizeMd
                    color: Theme.fg
                }

                ThemedText {
                    text: root.osName + (root.kernel !== "" ? (" (" + root.kernel + ")") : "")
                    customSize: Constants.sizeSm
                    color: Theme.muted
                }

            }

        }

    }

    AppGroup {
        title: Constants.pick("Système", "System")
        icon: "info"

        InfoRow {
            label: "Minflair"
            value: "v" + Constants.appVersion
        }

        InfoRow {
            label: Constants.pick("Modèle", "Host model")
            value: root.hostModel
            visible: root.hostModel !== ""
        }

        InfoRow {
            label: "OS"
            value: root.osName
        }

        InfoRow {
            label: Constants.pick("Noyau", "Kernel")
            value: Constants.measure(root.kernel)
        }

        InfoRow {
            label: Constants.pick("Bureau / WM", "Desktop / WM")
            value: Constants.measure(root.wm)
        }

        InfoRow {
            label: "Shell"
            value: Constants.measure(root.shell)
        }

        InfoRow {
            label: Constants.pick("Paquets", "Packages")
            value: Constants.measure(root.packages)
        }

        InfoRow {
            label: Constants.pick("Écran", "Display")
            value: Constants.measure(root.display)
        }

    }

    AppGroup {
        title: Constants.pick("Matériel", "Hardware")
        icon: "cpu"

        InfoRow {
            label: Constants.pick("Processeur", "Processor")
            value: root.cpuModel
        }

        InfoRow {
            label: Constants.pick("Cœurs et threads", "Cores & threads")
            value: Constants.measure(root.cpuCores)
        }

        InfoRow {
            label: Constants.pick("Mémoire", "Memory")
            value: Constants.measure(root.memTotal)
        }

        InfoRow {
            label: Constants.pick("Stockage (/)", "Storage (/)")
            value: Constants.measure(root.diskTotal)
        }

        InfoRow {
            label: Constants.pick("Carte graphique", "Graphics")
            value: root.gpuName
            visible: root.gpuName !== "" && root.gpuName !== "None"
        }

    }

    AppGroup {
        title: Constants.pick("Mises à jour", "Updates")
        icon: "update"

        SettingToggle {
            label: Constants.pick("Vérifier automatiquement", "Check automatically")
            bindTarget: UpdateService
            bindProperty: "packageManagerChecksEnabled"
        }

        ThemedSelect {
            enabled: UpdateService.packageManagerChecksEnabled
            opacity: enabled ? 1 : 0.5
            label: Constants.pick("Intervalle", "Interval")
            description: Constants.pick("Entre deux vérifications", "Between two checks")
            model: [1, 6, 12, 24].map((n) => Constants.pick(n + "\u00a0h", n + (n === 1 ? " hour" : " hours")))
            currentIndex: {
                let val = UpdateService.packageManagerCheckInterval;
                if (val === 3.6e+06)
                    return 0;

                if (val === 2.16e+07)
                    return 1;

                if (val === 4.32e+07)
                    return 2;

                if (val === 8.64e+07)
                    return 3;

                return 3;
            }
            onActivated: (index) => {
                let intervals = [3.6e+06, 2.16e+07, 4.32e+07, 8.64e+07];
                UpdateService.packageManagerCheckInterval = intervals[index];
            }
        }

    }

}
