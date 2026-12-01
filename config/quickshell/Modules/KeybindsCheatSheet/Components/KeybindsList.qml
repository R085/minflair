import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import "../keybinds.js" as KB

ColumnLayout {
    // searchField moved to parent
    // ThemedSearchBar moved to parent

    id: rightFlick

    property var currentBinds: []
    property string lang: "en"
    // toile's rows are not in yet (the sheet waits for them): "loading" rather than "none".
    property bool loading: false
    property var groupedBinds: {
        let groups = [];
        let currentGroup = null;
        for (let i = 0; i < currentBinds.length; i++) {
            let item = currentBinds[i];
            if (item.is_subheader) {
                if (currentGroup !== null && currentGroup.binds.length > 0)
                    groups.push(currentGroup);

                currentGroup = {
                    "name": item.name,
                    "binds": []
                };
            } else {
                if (currentGroup === null)
                    currentGroup = {
                    "name": KB.sectionName("General", rightFlick.lang),
                    "binds": []
                };

                currentGroup.binds.push(item);
            }
        }
        if (currentGroup !== null && currentGroup.binds.length > 0)
            groups.push(currentGroup);

        return groups;
    }

    signal searchRequested(string text)

    function focusSearch() {
    }

    spacing: 0

    AppContainer {
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentPadding: 0

        Repeater {
            model: rightFlick.groupedBinds

            AppGroup {
                title: modelData.name || KB.sectionName("General", rightFlick.lang)
                icon: "keyboard"
                badge: (modelData.binds ? modelData.binds.length : 0) + ""

                Repeater {
                    model: modelData.binds

                    KeybindItem {
                        Layout.fillWidth: true
                        uiElements: modelData.uiElements || []
                        desc: modelData.desc || ""
                        gesture: modelData.gesture || ""
                        gestureLabel: modelData.gestureLabel || modelData.gesture || ""
                    }

                }

            }

        }

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 300
            visible: currentBinds.length === 0

            GhostEmptyState {
                anchors.centerIn: parent
                text: KB.ui(rightFlick.loading ? "loading" : "empty", rightFlick.lang)
                isAnimating: currentBinds.length === 0
            }

        }

    }

}
