import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Settings.Components

Item {
    id: root

    implicitWidth: configColumn.implicitWidth
    implicitHeight: configColumn.implicitHeight

    ColumnLayout {
        id: configColumn

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Constants.sizeSm

        ThemedText {
            text: Constants.pick("Réglages de session", "Session settings")
            customSize: Constants.sizeMd
            font.weight: Font.Bold
            color: Theme.fg
        }

        Divider {
        }

        SettingSpinBox {
            label: Constants.pick("Concentration", "Focus")
            description: Constants.pick("Minutes par session", "Minutes per session")
            from: 5
            to: 120
            stepSize: 5
            defaultValue: 25
            value: PomodoroService.focusMinutes
            suffix: "\u00a0min"
            onMoved: (val) => {
                PomodoroService.focusMinutes = Math.round(val);
            }
        }

        SettingSpinBox {
            label: Constants.pick("Pause courte", "Short break")
            description: Constants.pick("Minutes entre deux sessions", "Minutes between sessions")
            from: 1
            to: 30
            stepSize: 1
            defaultValue: 5
            value: PomodoroService.shortBreakMinutes
            suffix: "\u00a0min"
            onMoved: (val) => {
                PomodoroService.shortBreakMinutes = Math.round(val);
            }
        }

        SettingSpinBox {
            label: Constants.pick("Pause longue", "Long break")
            description: Constants.pick("Minutes après un cycle", "Minutes after a cycle")
            from: 5
            to: 60
            stepSize: 5
            defaultValue: 15
            value: PomodoroService.longBreakMinutes
            suffix: "\u00a0min"
            onMoved: (val) => {
                PomodoroService.longBreakMinutes = Math.round(val);
            }
        }

        SettingSpinBox {
            label: Constants.pick("Pause longue toutes les", "Long break every")
            description: Constants.pick("Sessions par cycle", "Sessions per cycle")
            from: 2
            to: 12
            stepSize: 1
            defaultValue: 4
            value: PomodoroService.longBreakEvery
            suffix: "\u00a0sessions"
            onMoved: (val) => {
                PomodoroService.longBreakEvery = Math.round(val);
            }
        }

        Divider {
        }

        SettingToggle {
            label: Constants.pick("Enchaîner les phases", "Auto-start next phase")
            description: Constants.pick("Lancer la suivante seule", "Start the next one automatically")
            checked: PomodoroService.autoStart
            onToggled: (checked) => {
                PomodoroService.autoStart = checked;
            }
        }

        SettingToggle {
            label: "Notifications"
            description: Constants.pick("Avertir en fin de phase", "Notify when a phase ends")
            checked: PomodoroService.notifications
            onToggled: (checked) => {
                PomodoroService.notifications = checked;
            }
        }

        SettingToggle {
            label: Constants.pick("Son", "Sound")
            description: Constants.pick("Carillon en fin de phase", "Chime when a phase ends")
            checked: PomodoroService.soundEnabled
            onToggled: (checked) => {
                PomodoroService.soundEnabled = checked;
            }
        }

        Item {
            Layout.fillHeight: true
        }

    }

}
