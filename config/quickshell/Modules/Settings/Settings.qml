import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Core.Windows
import qs.Modules.Settings.BarSettings
import qs.Modules.Settings.Components
import qs.Modules.Settings.EffectsSettings
import qs.Modules.Settings.InputAndClipboardSettings
import qs.Modules.Settings.IntegrationsSettings
import qs.Modules.Settings.MouseSettings
import qs.Modules.Settings.NotificationSettings
import qs.Modules.Settings.PersonalizationSettings
import qs.Modules.Settings.SearchSettings
import qs.Modules.Settings.SystemInfo
import qs.Modules.Settings.ToileSettings
import qs.Modules.Settings.WallpaperSettings
import qs.Modules.Settings.WindowSettings

AppWindow {
    id: root

    property var pageComponents: [personalizationComp, barSettingsComp, effectsComp, windowComp, integrationsComp, mouseComp, inputAndClipboardComp, systemInfoComp, wallpaperComp, toileComp, searchComp, notificationsComp]
    property int activeTab: 0
    readonly property var navOrder: [0, 8, 1, 11, 2, 3, 9, 5, 6, 4, 10, 7]
    // Each page's header, in the HUD's language: a short title, what it holds in a few words.
    readonly property var tabMetadata: ({
        "0": {
            "title": Constants.pick("Apparence", "Appearance"),
            "subtitle": Constants.pick("Thèmes, couleurs, polices", "Themes, colors, fonts"),
            "category": Constants.pick("BUREAU", "DESKTOP")
        },
        "1": {
            "title": Constants.pick("Barre", "Bar"),
            "subtitle": Constants.pick("Style, widgets, horloge", "Style, widgets, clock"),
            "category": Constants.pick("BUREAU", "DESKTOP")
        },
        "2": {
            "title": Constants.pick("Effets", "Effects"),
            "subtitle": Constants.pick("Animations, opacité, flou, ombres", "Animations, opacity, blur, shadows"),
            "category": Constants.pick("BUREAU", "DESKTOP")
        },
        "3": {
            "title": Constants.pick("Fenêtres et écrans", "Windows & displays"),
            "subtitle": Constants.pick("Écrans, échelle, marges, bordures", "Monitors, scale, gaps, borders"),
            "category": Constants.pick("BUREAU", "DESKTOP")
        },
        "4": {
            "title": Constants.pick("Intégrations", "Integrations"),
            "subtitle": Constants.pick("Applis par défaut, citations, GitHub", "Default apps, quotes, GitHub"),
            "category": Constants.pick("GESTION", "MANAGEMENT")
        },
        "5": {
            "title": Constants.pick("Souris et pavé tactile", "Mouse & touchpad"),
            "subtitle": Constants.pick("Pointeur, défilement, curseur", "Pointer, scrolling, cursor"),
            "category": Constants.pick("SAISIE", "INPUT")
        },
        "6": {
            "title": Constants.pick("Clavier et presse-papiers", "Keyboard & clipboard"),
            "subtitle": Constants.pick("Dispositions, historique", "Layouts, history"),
            "category": Constants.pick("SAISIE", "INPUT")
        },
        "7": {
            "title": Constants.pick("Système", "System"),
            "subtitle": Constants.pick("Matériel, logiciels, mises à jour", "Hardware, software, updates"),
            "category": Constants.pick("À PROPOS", "ABOUT")
        },
        "8": {
            "title": Constants.pick("Fond d'écran", "Wallpaper"),
            "subtitle": Constants.pick("Cadrage, diaporama, transitions", "Framing, shuffle, transitions"),
            "category": Constants.pick("BUREAU", "DESKTOP")
        },
        "9": {
            "title": "Toile",
            "subtitle": Constants.pick("Réglages du canevas, appliqués en direct", "Canvas settings, applied live"),
            "category": "TOILE"
        },
        "10": {
            "title": Constants.pick("Recherche", "Search"),
            "subtitle": Constants.pick("Dossiers et index du menu démarrer", "Start menu folders and index"),
            "category": Constants.pick("GESTION", "MANAGEMENT")
        },
        "11": {
            "title": "Notifications",
            "subtitle": Constants.pick("Temps restant des bulles", "Bubbles' time left"),
            "category": Constants.pick("BUREAU", "DESKTOP")
        }
    })
    readonly property var currentTabMeta: tabMetadata[activeTab] || tabMetadata[0]

    widgetId: "minflair_settings"
    windowTitle: "Minflair Settings"
    contentPadding: 0
    onIsOpenChanged: {
        if (isOpen) {
            if (AppState.pendingSettingsTab !== -1) {
                activeTab = AppState.pendingSettingsTab;
                AppState.pendingSettingsTab = -1;
            } else {
                activeTab = 0;
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 0

        SettingsSidebar {
            id: sidebar

            Layout.fillHeight: true
            activeTab: root.activeTab
            onTabClicked: (id) => {
                root.activeTab = id;
            }
        }

        ColumnLayout {
            id: contentContainer

            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            AppHeader {
                title: root.currentTabMeta.title
                category: root.currentTabMeta.category
                subtitle: root.currentTabMeta.subtitle
                showDivider: true
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                PageTransitionView {
                    anchors.fill: parent
                    activeIndex: root.activeTab
                    order: root.navOrder
                    onContentNeedsUpdate: (index) => {
                        pageLoader.sourceComponent = root.pageComponents[index];
                    }

                    Loader {
                        id: pageLoader

                        anchors.fill: parent
                        sourceComponent: personalizationComp
                    }

                }

            }

        }

    }

    Shortcut {
        sequence: "Ctrl+Tab"
        enabled: root.isOpen && root.pageComponents && root.pageComponents.length > 1
        onActivated: {
            let currentIdx = root.navOrder.indexOf(root.activeTab);
            if (currentIdx === -1)
                currentIdx = 0;

            let nextIdx = (currentIdx + 1) % root.navOrder.length;
            root.activeTab = root.navOrder[nextIdx];
        }
    }

    Shortcut {
        sequence: "Ctrl+Shift+Tab"
        enabled: root.isOpen && root.pageComponents && root.pageComponents.length > 1
        onActivated: {
            let currentIdx = root.navOrder.indexOf(root.activeTab);
            if (currentIdx === -1)
                currentIdx = 0;

            let prevIdx = (currentIdx - 1 + root.navOrder.length) % root.navOrder.length;
            root.activeTab = root.navOrder[prevIdx];
        }
    }

    Component {
        id: personalizationComp

        PersonalizationSettings {
            anchors.fill: parent
        }

    }

    Component {
        id: barSettingsComp

        BarSettings {
            anchors.fill: parent
        }

    }

    Component {
        id: effectsComp

        EffectsSettings {
            anchors.fill: parent
        }

    }

    Component {
        id: windowComp

        WindowSettings {
            anchors.fill: parent
        }

    }

    Component {
        id: integrationsComp

        IntegrationsSettings {
            anchors.fill: parent
        }

    }

    Component {
        id: mouseComp

        MouseSettings {
            anchors.fill: parent
        }

    }

    Component {
        id: inputAndClipboardComp

        InputAndClipboardSettings {
            anchors.fill: parent
        }

    }

    Component {
        id: systemInfoComp

        SystemInfo {
            anchors.fill: parent
        }

    }

    Component {
        id: wallpaperComp

        WallpaperSettings {
            anchors.fill: parent
        }

    }

    Component {
        id: searchComp

        SearchSettings {
            anchors.fill: parent
        }

    }

    Component {
        id: notificationsComp

        NotificationSettings {
            anchors.fill: parent
        }

    }

    Component {
        id: toileComp

        ToileSettings {
            anchors.fill: parent
        }

    }

}
