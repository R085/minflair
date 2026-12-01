import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import "../keybinds.js" as KB

AppHeader {
    id: headerRoot

    required property var keybindsRoot
    readonly property alias searchField: searchField

    title: keybindsRoot.categoryTitle(keybindsRoot.selectedCategory)
    category: "HYPRLAND"
    subtitle: keybindsRoot.searchText !== "" ? KB.ui("found", keybindsRoot.lang, keybindsRoot.displayedBinds.filter((b) => !b.is_subheader).length) : KB.ui("count", keybindsRoot.lang, keybindsRoot.selectedCategory === "All" ? keybindsRoot.totalKeybinds : keybindsRoot.categoryBindCount(keybindsRoot.selectedCategory))
    showDivider: true

    Rectangle {
        Layout.preferredWidth: 260
        Layout.preferredHeight: 34
        color: "transparent"
        Layout.alignment: Qt.AlignVCenter

        ThemedSearchBar {
            id: searchField

            anchors.fill: parent
            customSize: Constants.sizeSm
            placeholderText: KB.ui("search", keybindsRoot.lang)
            text: keybindsRoot.searchText
            onSearchRequested: (text) => {
                keybindsRoot.searchText = text;
            }
            textField.Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Escape) {
                    if (keybindsRoot.searchText !== "") {
                        keybindsRoot.searchText = "";
                        event.accepted = true;
                    }
                }
            }
        }

    }

}
