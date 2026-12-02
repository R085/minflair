import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components

AppHeader {
    id: headerRoot

    required property var managerRoot
    property var contentComp: null
    readonly property alias searchField: searchField
    // The categories' names, as the sidebar shows them.
    readonly property var categoryNames: ({
        "internet": "Internet",
        "development": Constants.pick("Développement", "Development"),
        "multimedia": Constants.pick("Multimédia", "Multimedia"),
        "gaming": Constants.pick("Jeux", "Gaming"),
        "utilities": Constants.pick("Utilitaires", "Utilities"),
        "office": Constants.pick("Bureautique", "Office")
    })

    title: {
        if (managerRoot.actionMode === "install")
            return managerRoot.selectedCategory === "featured" ? Constants.pick("Découvrir", "Discover") : (headerRoot.categoryNames[managerRoot.selectedCategory] || managerRoot.selectedCategory);

        if (managerRoot.actionMode === "remove")
            return Constants.pick("Paquets installés", "Installed packages");

        return Constants.pick("Mises à jour", "Updates");
    }
    category: "PACMAN & AUR"
    subtitle: {
        if (managerRoot.isSearching)
            return Constants.pick("Recherche…", "Searching…");

        if (managerRoot.actionMode === "update")
            return managerRoot.allResults.length > 0 ? Constants.countText(managerRoot.allResults.length, "mise à jour", "mises à jour", "update", "updates") : Constants.pick("Tout est à jour", "All up to date");

        if (managerRoot.searchText.length > 0)
            return Constants.countText(managerRoot.resultsModel.count, "paquet trouvé", "paquets trouvés", "package found", "packages found");

        if (managerRoot.actionMode === "remove")
            return Constants.countText(managerRoot.resultsModel.count, "paquet installé", "paquets installés", "package installed", "packages installed");

        return Constants.pick("Logiciels choisis et dépôts communautaires", "Curated software and community repos");
    }
    showDivider: true

    Rectangle {
        visible: managerRoot.actionMode !== "update"
        Layout.preferredWidth: 260
        Layout.preferredHeight: 34
        color: "transparent"
        Layout.alignment: Qt.AlignVCenter

        ThemedSearchBar {
            id: searchField

            anchors.fill: parent
            customSize: Constants.sizeSm
            placeholderText: managerRoot.actionMode === "remove" ? Constants.pick("Chercher parmi les installés (/)…", "Search installed (/)…") : Constants.pick("Chercher à installer (/)…", "Search to install (/)…")
            text: managerRoot.searchText
            onSearchRequested: (text) => {
                managerRoot.searchText = text;
                managerRoot.stopSearchTimers();
                managerRoot.restartDebounceTimer();
            }
            textField.onTextChanged: {
                if (searchField.textField.text.length > 0 && !searchField.textField.activeFocus)
                    searchField.textField.forceActiveFocus();

            }
            textField.Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Escape) {
                    if (managerRoot.searchText !== "") {
                        managerRoot.searchText = "";
                        event.accepted = true;
                        return ;
                    }
                    if (headerRoot.contentComp)
                        headerRoot.contentComp.focusListView();
                    else
                        searchField.textField.focus = false;
                    event.accepted = true;
                    return ;
                }
                managerRoot.handleKeyPress(event, true);
            }
        }

    }

}
