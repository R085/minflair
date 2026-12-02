import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components

// One result of the start menu's search (StartSearchModel): an application, a file or folder, an
// action. `best` marks the result Enter opens from the search field; `current` is the keyboard's
// cursor. A file's row has a button that opens the folder holding it (and its right click does the
// same, Ctrl + Enter from the keyboard).
StartTile {
    id: row

    // "app" | "file" | "action"
    property string kind: "app"
    property var item: null
    property string title: ""
    property string subtitle: ""
    property string folderLabel: ""
    property bool best: false

    signal openFolder()

    selected: row.best && !row.current
    implicitHeight: 44
    onSecondary: {
        if (row.kind === "file")
            row.openFolder();

    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Constants.sizeMd
        anchors.rightMargin: Constants.sizeXs
        spacing: Constants.sizeSm

        StartAppIcon {
            visible: row.kind === "app"
            icon: (row.kind === "app" && row.item) ? (row.item.icon || "") : ""
            size: Constants.size2Xl
            highlighted: row.current || row.best
        }

        SvgIcon {
            visible: row.kind !== "app"
            // Never an application's icon name: those are the theme's (StartAppIcon), not assets/.
            icon: (row.item && row.kind !== "app") ? (row.kind === "file" ? row.item.kind : row.item.icon) : ""
            iconSize: Constants.sizeXl
            flat: true
            iconColor: (row.current || row.best || row.hovered) ? Theme.accent : Theme.fg
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            ThemedText {
                Layout.fillWidth: true
                text: row.title
                textFormat: Text.PlainText
                font.weight: row.best ? Font.Bold : Font.Medium
                elide: Text.ElideMiddle
            }

            ThemedText {
                Layout.fillWidth: true
                visible: row.subtitle !== ""
                text: row.subtitle
                textFormat: Text.PlainText
                customSize: Constants.typeCaption
                color: Theme.muted
                elide: Text.ElideMiddle
            }

        }

        SvgIconButton {
            id: folderButton

            visible: row.kind === "file" && (row.hovered || row.current || row.best)
            icon: "folder"
            iconSize: Constants.sizeMd
            flat: true
            iconColor: folderButton.hovered ? Theme.accent : Theme.muted
            onClicked: row.openFolder()

            ThemedTooltip {
                text: row.folderLabel
                visible: folderButton.hovered && row.folderLabel !== ""
            }

        }

    }

}
