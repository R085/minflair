import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Core.Services

AppSidebar {
    id: sidebarRoot

    required property var managerRoot

    title: Constants.pick("PAQUETS", "PACKAGES")
    subtitle: Constants.pick("LOGICIELS ET MISES À JOUR", "SOFTWARE & UPDATES")

    SidebarSectionLabel {
        text: "MODES"
    }

    // Mode 1: Discover
    SidebarNavItem {
        iconName: "rocket"
        labelText: Constants.pick("Découvrir", "Discover")
        statusText: ""
        isActive: managerRoot.actionMode === "install"
        onRowClicked: managerRoot.switchMode("install")
    }

    // Mode 2: Installed
    SidebarNavItem {
        iconName: "box"
        labelText: Constants.pick("Installés", "Installed")
        statusText: managerRoot.actionMode === "remove" && managerRoot.resultsModel.count > 0 ? (managerRoot.resultsModel.count + "") : ""
        isActive: managerRoot.actionMode === "remove"
        onRowClicked: managerRoot.switchMode("remove")
    }

    // Mode 3: Updates
    SidebarNavItem {
        iconName: "update"
        labelText: Constants.pick("Mises à jour", "Updates")
        statusText: {
            if (managerRoot.actionMode === "update" && managerRoot.allResults.length > 0)
                return managerRoot.allResults.length + "";

            return "";
        }
        isActive: managerRoot.actionMode === "update"
        onRowClicked: managerRoot.switchMode("update")
    }

    // Categories Section (Featured for Discover Mode)
    SidebarSectionLabel {
        visible: managerRoot.actionMode === "install"
        text: Constants.pick("SÉLECTION", "FEATURED")
        sectionTopMargin: Constants.sizeMd
    }

    Repeater {
        model: managerRoot.actionMode === "install" ? [{
            "label": Constants.pick("Toute la sélection", "All featured"),
            "val": "featured",
            "icon": "sparkles"
        }, {
            "label": "Internet",
            "val": "internet",
            "icon": "wifi"
        }, {
            "label": Constants.pick("Développement", "Development"),
            "val": "development",
            "icon": "code"
        }, {
            "label": Constants.pick("Multimédia", "Multimedia"),
            "val": "multimedia",
            "icon": "music"
        }, {
            "label": Constants.pick("Jeux", "Gaming"),
            "val": "gaming",
            "icon": "gamepad"
        }, {
            "label": Constants.pick("Utilitaires", "Utilities"),
            "val": "utilities",
            "icon": "tune"
        }, {
            "label": Constants.pick("Bureautique", "Office"),
            "val": "office",
            "icon": "clipboard"
        }] : []

        SidebarNavItem {
            iconName: modelData.icon
            labelText: modelData.label
            isActive: managerRoot.selectedCategory === modelData.val && managerRoot.searchText === ""
            onRowClicked: managerRoot.switchCategory(modelData.val)
        }

    }

    Item {
        Layout.preferredHeight: Constants.sizeMd
    }

}
