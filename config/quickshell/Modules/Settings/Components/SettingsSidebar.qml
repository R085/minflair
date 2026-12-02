import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Core
import qs.Core.Components
import qs.Core.Services

AppSidebar {
    id: sidebarRoot

    property int activeTab: 0

    signal tabClicked(int index)

    title: Constants.pick("RÉGLAGES", "SETTINGS")
    subtitle: Constants.pick("PRÉFÉRENCES", "PREFERENCES")

    // Section 1: DESKTOP
    SidebarSectionLabel {
        text: Constants.pick("BUREAU", "DESKTOP")
    }

    // Appearance (Tab 0)
    SidebarNavItem {
        iconName: "color-palette"
        labelText: Constants.pick("Apparence", "Appearance")
        isActive: sidebarRoot.activeTab === 0
        onRowClicked: sidebarRoot.tabClicked(0)
    }

    // Wallpaper (Tab 8)
    SidebarNavItem {
        iconName: "picture"
        labelText: Constants.pick("Fond d'écran", "Wallpaper")
        isActive: sidebarRoot.activeTab === 8
        onRowClicked: sidebarRoot.tabClicked(8)
    }

    // Desktop Bar (Tab 1)
    SidebarNavItem {
        iconName: "bar"
        labelText: Constants.pick("Barre", "Bar")
        isActive: sidebarRoot.activeTab === 1
        onRowClicked: sidebarRoot.tabClicked(1)
    }

    // Notifications (Tab 11): how a bubble shows its time left
    SidebarNavItem {
        iconName: "bell"
        labelText: "Notifications"
        isActive: sidebarRoot.activeTab === 11
        onRowClicked: sidebarRoot.tabClicked(11)
    }

    // Visual Effects (Tab 2)
    SidebarNavItem {
        iconName: "sparkles"
        labelText: Constants.pick("Effets", "Effects")
        isActive: sidebarRoot.activeTab === 2
        onRowClicked: sidebarRoot.tabClicked(2)
    }

    // Windows & Display (Tab 3)
    SidebarNavItem {
        iconName: "monitor"
        labelText: Constants.pick("Fenêtres et écrans", "Windows & displays")
        isActive: sidebarRoot.activeTab === 3
        onRowClicked: sidebarRoot.tabClicked(3)
    }

    // Section: TOILE (the infinite canvas; its settings are toile's own)
    SidebarSectionLabel {
        text: "TOILE"
        sectionTopMargin: Constants.sizeSm
    }

    // Toile (Tab 9)
    SidebarNavItem {
        iconName: "layout-filled"
        labelText: "Toile"
        isActive: sidebarRoot.activeTab === 9
        onRowClicked: sidebarRoot.tabClicked(9)
    }

    // Section 2: INPUT & HARDWARE
    SidebarSectionLabel {
        text: Constants.pick("SAISIE", "INPUT")
        sectionTopMargin: Constants.sizeSm
    }

    // Mouse & Touchpad (Tab 5)
    SidebarNavItem {
        iconName: "cursor"
        labelText: Constants.pick("Souris et pavé tactile", "Mouse & touchpad")
        isActive: sidebarRoot.activeTab === 5
        onRowClicked: sidebarRoot.tabClicked(5)
    }

    // Keyboard & Clipboard (Tab 6)
    SidebarNavItem {
        iconName: "keyboard"
        labelText: Constants.pick("Clavier et presse-papiers", "Keyboard & clipboard")
        isActive: sidebarRoot.activeTab === 6
        onRowClicked: sidebarRoot.tabClicked(6)
    }

    // Section 3: MANAGEMENT
    SidebarSectionLabel {
        text: Constants.pick("GESTION", "MANAGEMENT")
        sectionTopMargin: Constants.sizeSm
    }

    // Integrations & Apps (Tab 4)
    SidebarNavItem {
        iconName: "apps"
        labelText: Constants.pick("Intégrations", "Integrations")
        isActive: sidebarRoot.activeTab === 4
        onRowClicked: sidebarRoot.tabClicked(4)
    }

    // Search (Tab 10): the start menu's folders and index
    SidebarNavItem {
        iconName: "search"
        labelText: Constants.pick("Recherche", "Search")
        isActive: sidebarRoot.activeTab === 10
        onRowClicked: sidebarRoot.tabClicked(10)
    }

    // Section 4: ABOUT
    SidebarSectionLabel {
        text: Constants.pick("À PROPOS", "ABOUT")
        sectionTopMargin: Constants.sizeSm
    }

    // About System (Tab 7 - System Info)
    SidebarNavItem {
        iconName: "info"
        labelText: Constants.pick("Système", "System")
        isActive: sidebarRoot.activeTab === 7
        onRowClicked: sidebarRoot.tabClicked(7)
    }

    Item {
        Layout.preferredHeight: Constants.sizeMd
    }

}
