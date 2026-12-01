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
        icon: "layout"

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
                text: "Réessayer"
                onClicked: toileController.retry()
            }

        }

    }

    Repeater {
        model: toileController.groups

        AppGroup {
            id: group

            required property var modelData

            title: group.modelData.group
            icon: "layout"

            Repeater {
                model: group.modelData.keys

                ToileSettingRow {
                    required property int index
                    required property string modelData

                    controller: toileController
                    key: modelData
                    type: group.modelData.types[index]
                }

            }

        }

    }

}
