import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import "../keybinds.js" as KB

AppSidebar {
    id: sidebarRoot

    required property var keybindsRoot

    title: KB.ui("title", keybindsRoot.lang)
    subtitle: KB.ui("subtitle", keybindsRoot.lang)

    SidebarSectionLabel {
        text: KB.ui("categories", keybindsRoot.lang)
    }

    // All Keybinds (Tab)
    SidebarNavItem {
        iconName: "keyboard"
        labelText: KB.ui("all", keybindsRoot.lang)
        statusText: keybindsRoot.totalKeybinds > 0 ? (keybindsRoot.totalKeybinds + "") : ""
        isActive: keybindsRoot.selectedCategory === "All"
        onRowClicked: keybindsRoot.selectCategory("All")
    }

    Repeater {
        model: keybindsRoot.hyprlandData

        SidebarNavItem {
            iconName: keybindsRoot.categoryIcon(modelData.section)
            labelText: modelData.title || modelData.section
            statusText: modelData.bindCount > 0 ? (modelData.bindCount + "") : ""
            isActive: keybindsRoot.selectedCategory === modelData.section
            onRowClicked: keybindsRoot.selectCategory(modelData.section)
        }

    }

    Item {
        Layout.preferredHeight: Constants.sizeMd
    }

}
