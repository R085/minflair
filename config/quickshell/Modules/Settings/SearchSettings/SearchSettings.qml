import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Settings.Components
import "../../../Core/Utils/start_search.js" as Search

// Settings > Search: what the start menu's search goes through (FileSearchService). Like Windows,
// not everything is indexed: the XDG user folders by default, and the folders the user adds or
// removes here; file search can be turned off. The index is Minflair's own private file
// (~/.cache/quickshell, 0600), rebuilt or cleared from here. Nothing is written in ~/.config/hypr.
// Texts in the OS's language.
AppContainer {
    id: root

    readonly property string lang: FileSearchService.lang
    readonly property bool ready: FileSearchService.rootsKnown
    property bool _held: false

    function tr(fr, en) {
        return root.lang === "fr" ? fr : en;
    }

    function hold(on) {
        if (on === root._held)
            return ;

        root._held = on;
        if (on)
            FileSearchService.acquire(false);
        else
            FileSearchService.release();
    }

    function submitFolder() {
        let text = folderField.text.trim();
        if (text === "")
            return ;

        FileSearchService.addRoot(text);
    }

    function addMessage(state) {
        if (state === "missing")
            return root.tr("Dossier introuvable : un chemin complet ou ~/…", "Folder not found: a full path or ~/…");

        if (state === "duplicate")
            return root.tr("Ce dossier est déjà dans la liste.", "This folder is already listed.");

        if (state === "checking")
            return root.tr("Vérification du dossier…", "Checking the folder…");

        return "";
    }

    // The index's state, in a sentence.
    function indexText() {
        let s = FileSearchService.status;
        if (!FileSearchService.filesEnabled)
            return root.tr("La recherche de fichiers est coupée.", "File search is off.");

        if (s === "scanning")
            return root.tr("Indexation en cours…", "Indexing…");

        if (s === "error")
            return root.tr("L'indexation a échoué.", "Indexing failed.");

        if (FileSearchService.indexCreated <= 0)
            return root.tr("Aucun index : il sera fait à la prochaine recherche.", "No index yet: made at the next search.");

        let n = FileSearchService.indexCount;
        let count = root.tr(n + (n > 1 ? " éléments indexés" : " élément indexé"), n + (n === 1 ? " item indexed" : " items indexed"));
        let age = Search.ageText(FileSearchService.indexCreated, Date.now(), root.lang);
        let cut = FileSearchService.indexTruncated ? root.tr(" (limite atteinte)", " (limit reached)") : "";
        return count + ", " + age + cut;
    }

    onVisibleChanged: root.hold(root.visible)
    Component.onCompleted: root.hold(root.visible)
    Component.onDestruction: root.hold(false)

    AppGroup {
        title: root.tr("Recherche de fichiers", "File search")
        icon: "search"

        SettingToggle {
            objectName: "filesToggle"
            label: root.tr("Chercher dans les fichiers", "Search in files")
            description: root.tr("Le menu démarrer trouve aussi vos fichiers", "The start menu finds your files too")
            enabled: root.ready
            checked: FileSearchService.filesEnabled
            onToggled: (checked) => {
                return FileSearchService.setFilesEnabled(checked);
            }
        }

        SettingRowTemplate {
            objectName: "rebuildRow"
            label: root.tr("Reconstruire l'index", "Rebuild the index")
            description: root.indexText()
            enabled: root.ready && FileSearchService.filesEnabled

            SvgIconButton {
                id: rebuildButton

                objectName: "rebuildButton"
                icon: "refresh"
                iconSize: Constants.sizeLg
                onClicked: FileSearchService.rebuild()

                ThemedTooltip {
                    text: root.tr("Reconstruire l'index", "Rebuild the index")
                    visible: rebuildButton.hovered
                }

            }

        }

        SettingRowTemplate {
            label: root.tr("Effacer l'index", "Clear the index")
            description: root.tr("L'index reste sur cet ordinateur, lisible par vous seul", "The index stays on this computer, readable by you only")
            enabled: root.ready

            SvgIconButton {
                id: clearButton

                objectName: "clearButton"
                icon: "trash"
                iconSize: Constants.sizeLg
                onClicked: FileSearchService.clearIndex()

                ThemedTooltip {
                    text: root.tr("Effacer l'index", "Clear the index")
                    visible: clearButton.hovered
                }

            }

        }

    }

    AppGroup {
        title: root.tr("Dossiers indexés", "Indexed folders")
        icon: "folder"
        badge: FileSearchService.usingDefaults ? root.tr("par défaut", "default") : ""
        enabled: FileSearchService.filesEnabled

        ThemedText {
            Layout.fillWidth: true
            visible: root.ready && FileSearchService.roots.length === 0
            text: root.tr("Aucun dossier : seules les applications et les actions sont cherchées.", "No folder: only apps and actions are searched.")
            color: Theme.muted
            wrapMode: Text.WordWrap
        }

        Repeater {
            model: root.ready ? FileSearchService.roots : []

            SettingRowTemplate {
                id: folderRow

                required property string modelData
                required property int index

                objectName: "folderRow"
                label: Search.displayText(Search.tildePath(folderRow.modelData, FileSearchService.home))

                SvgIconButton {
                    id: removeButton

                    objectName: "removeButton"
                    icon: "x"
                    iconSize: Constants.sizeMd
                    onClicked: FileSearchService.removeRoot(folderRow.modelData)

                    ThemedTooltip {
                        text: root.tr("Retirer ce dossier", "Remove this folder")
                        visible: removeButton.hovered
                    }

                }

            }

        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeSm

            ThemedTextField {
                id: folderField

                objectName: "folderField"
                Layout.fillWidth: true
                placeholderText: root.tr("~/Projets, /data/photos…", "~/Projects, /data/photos…")
                enabled: root.ready
            }

            SvgIconButton {
                id: addButton

                objectName: "addButton"
                icon: "plus"
                iconSize: Constants.sizeLg
                enabled: root.ready
                onClicked: root.submitFolder()

                ThemedTooltip {
                    text: root.tr("Ajouter ce dossier", "Add this folder")
                    visible: addButton.hovered
                }

            }

        }

        // What became of the folder typed: not found, already listed, being checked.
        RowLayout {
            objectName: "addMessage"
            Layout.fillWidth: true
            visible: FileSearchService.addState !== ""
            spacing: Constants.sizeXs

            SvgIcon {
                icon: FileSearchService.addState === "checking" ? "search" : (FileSearchService.addState === "duplicate" ? "info" : "warning")
                iconSize: Constants.sizeMd
                flat: true
                iconColor: FileSearchService.addState === "missing" ? Theme.accentComplementary : Theme.muted
            }

            ThemedText {
                objectName: "addMessageText"
                Layout.fillWidth: true
                text: root.addMessage(FileSearchService.addState)
                color: Theme.fg
                wrapMode: Text.WordWrap
            }

        }

        SettingRowTemplate {
            visible: root.ready && !FileSearchService.usingDefaults
            label: root.tr("Rétablir les dossiers par défaut", "Restore the default folders")
            description: root.tr("Bureau, Documents, Téléchargements, Images, Musique, Vidéos", "Desktop, Documents, Downloads, Pictures, Music, Videos")

            SvgIconButton {
                id: resetButton

                objectName: "resetButton"
                icon: "reload"
                iconSize: Constants.sizeLg
                onClicked: FileSearchService.resetRoots()

                ThemedTooltip {
                    text: root.tr("Rétablir les dossiers par défaut", "Restore the default folders")
                    visible: resetButton.hovered
                }

            }

        }

    }

    // Enter in the field adds the folder; an edit takes the last message away.
    Connections {
        function onAccepted() {
            root.submitFolder();
        }

        function onTextChanged() {
            FileSearchService.clearAddState();
        }

        target: folderField.textField
    }

    Connections {
        // A folder added: the field empties.
        function onRootsChanged() {
            if (FileSearchService.addState === "")
                folderField.text = "";

        }

        target: FileSearchService
    }

}
