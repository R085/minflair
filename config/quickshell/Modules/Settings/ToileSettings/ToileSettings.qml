import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components

// Settings > Toile: the settings toile gives (`hyprctl toile settings`), by toile's groups, with
// generic controls. Minflair adds none of its own and writes nothing in ~/.config/hypr: a change is
// toile's `set`, and toile keeps it in its own file. Without toile, the page says why it is empty.
AppContainer {
    id: root

    ToileSettingsController {
        id: toileController

        active: root.visible
    }

    AppGroup {
        visible: !toileController.ready
        title: "Toile"
        icon: "layout-filled"

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeMd

            ThemedText {
                Layout.fillWidth: true
                text: toileController.message
                color: Theme.muted
                wrapMode: Text.WordWrap
            }

            ThemedButton {
                visible: toileController.canRetry
                text: Constants.pick("Réessayer", "Retry")
                onClicked: toileController.retry()
            }

        }

    }

    Repeater {
        model: toileController.groups

        AppGroup {
            id: group

            // {group, keys, types}
            readonly property var entry: modelData

            title: group.entry.group
            icon: "layout-filled"

            Repeater {
                model: group.entry.keys

                // ToileSettingRow has required properties: the Repeater then gives modelData and index
                // only as required properties of the delegate, never as context names.
                ToileSettingRow {
                    id: settingRow

                    required property string modelData
                    required property int index

                    controller: toileController
                    key: settingRow.modelData
                    type: group.entry.types[settingRow.index]
                }

            }

        }

    }

}
