import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Settings.Components

AppContainer {
    id: root

    readonly property var layoutDefinitions: [
        { code: "us", name: Constants.pick("Anglais (US)", "English (US)") },
        { code: "gb", name: Constants.pick("Anglais (R.-U.)", "English (UK)") },
        { code: "latam", name: Constants.pick("Espagnol (Amérique latine)", "Spanish (LatAm)") },
        { code: "es", name: Constants.pick("Espagnol (Espagne)", "Spanish (ES)") },
        { code: "ara", name: Constants.pick("Arabe", "Arabic") },
        { code: "fr", name: Constants.pick("Français (AZERTY)", "French (AZERTY)") },
        { code: "ca", name: Constants.pick("Français (Canada)", "French (Canada)") },
        { code: "de", name: Constants.pick("Allemand (QWERTZ)", "German (QWERTZ)") },
        { code: "it", name: Constants.pick("Italien", "Italian") },
        { code: "pt", name: Constants.pick("Portugais", "Portuguese") },
        { code: "br", name: Constants.pick("Portugais (Brésil)", "Portuguese (Brazil)") },
        { code: "ru", name: Constants.pick("Russe", "Russian") },
        { code: "ua", name: Constants.pick("Ukrainien", "Ukrainian") },
        { code: "tr", name: Constants.pick("Turc", "Turkish") },
        { code: "se", name: Constants.pick("Suédois", "Swedish") },
        { code: "no", name: Constants.pick("Norvégien", "Norwegian") },
        { code: "dk", name: Constants.pick("Danois", "Danish") },
        { code: "fi", name: Constants.pick("Finnois", "Finnish") },
        { code: "cz", name: Constants.pick("Tchèque", "Czech") },
        { code: "gr", name: Constants.pick("Grec", "Greek") },
        { code: "il", name: Constants.pick("Hébreu", "Hebrew") }
    ]

    readonly property var layoutNameMap: {
        let map = {};
        for (let i = 0; i < layoutDefinitions.length; i++) {
            map[layoutDefinitions[i].code] = layoutDefinitions[i].name;
        }
        return map;
    }

    AppGroup {
        title: Constants.pick("Dispositions du clavier", "Keyboard layouts")
        icon: "keyboard"
        showDividers: false
        // Each row draws its own divider, so the gap between rows matches the
        // gap around the divider instead of the default 24px rhythm.
        contentSpacing: Constants.sizeSm

        Repeater {
            model: SettingsService.enabledKbLayouts

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Constants.sizeSm

                SettingRowTemplate {
                    label: root.layoutNameMap[modelData] || modelData
                    description: index === 0 ? Constants.pick("Principale", "Primary") : (Constants.pick("Disposition ", "Layout ") + (index + 1))

                    SvgIconButton {
                        icon: "trash"
                        visible: SettingsService.enabledKbLayouts.length > 1
                        onClicked: {
                            let layouts = [...SettingsService.enabledKbLayouts];
                            let idx = layouts.indexOf(modelData);
                            if (idx !== -1) {
                                layouts.splice(idx, 1);
                                SettingsService.enabledKbLayouts = layouts;
                            }
                        }
                    }
                }

                Divider {
                    Layout.fillWidth: true
                    visible: true
                }
            }
        }

        ThemedSelect {
            label: Constants.pick("Ajouter une disposition", "Add layout")
            description: Constants.pick("Choisir une langue", "Pick a language")
            searchable: true
            comboWidth: 200
            model: [Constants.pick("Aucune", "None")].concat(root.layoutDefinitions.map(d => d.name))
            currentIndex: 0
            onActivated: (index) => {
                if (index === 0) return;

                let code = root.layoutDefinitions[index - 1].code;
                if (SettingsService.enabledKbLayouts.indexOf(code) === -1) {
                    let layouts = [...SettingsService.enabledKbLayouts];
                    layouts.push(code);
                    SettingsService.enabledKbLayouts = layouts;
                }

                currentIndex = Qt.binding(() => 0);
            }
        }
    }

    AppGroup {
        title: Constants.pick("Presse-papiers", "Clipboard")
        icon: "clipboard"

        ThemedSelect {
            label: Constants.pick("Taille de l'historique", "History size")
            description: Constants.pick("Entrées affichées au plus", "Most entries shown")
            model: [25, 50, 100, 200, 500].map((n) => Constants.countText(n, "entrée", "entrées", "item", "items"))
            currentIndex: {
                let items = SettingsService.clipboardMaxItems;
                if (items === 25)
                    return 0;

                if (items === 50)
                    return 1;

                if (items === 100)
                    return 2;

                if (items === 200)
                    return 3;

                if (items === 500)
                    return 4;

                return 1;
            }
            onActivated: (index) => {
                let vals = [25, 50, 100, 200, 500];
                SettingsService.clipboardMaxItems = vals[index];
            }
        }

    }

}
