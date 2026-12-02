import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Modules.Notifications.Components

Item {
    id: root

    property var notifData
    property bool isConvex: false
    // A critical notification (urgency 2): its icon and title take Theme.danger.
    readonly property bool critical: !!notifData && notifData.urgency === 2
    readonly property var parsedNotif: {
        if (!notifData)
            return {
            "app": "",
            "title": "",
            "message": ""
        };

        let app = (notifData.appName || "").trim();
        let sum = (notifData.summary || "").trim();
        let body = (notifData.body || "").trim();
        // Case 1: summary is generic (e.g. "WhatsApp Web", "WhatsApp") and body contains sender + message separated by newline
        if ((sum.toLowerCase().includes("whatsapp") || (app !== "" && sum.toLowerCase() === app.toLowerCase())) && body.includes("\n")) {
            let lines = body.split("\n").filter(function(l) {
                return l.trim().length > 0;
            });
            if (lines.length >= 2)
                return {
                "app": sum !== "" ? sum : app,
                "title": lines[0].trim(),
                "message": lines.slice(1).join("\n").trim()
            };

        }
        // Case 2: summary is generic and body has "Sender: Message"
        if ((sum.toLowerCase().includes("whatsapp") || (app !== "" && sum.toLowerCase() === app.toLowerCase())) && body.includes(": ")) {
            let colonIdx = body.indexOf(": ");
            let sender = body.substring(0, colonIdx).trim();
            let msg = body.substring(colonIdx + 2).trim();
            if (sender.length > 0 && msg.length > 0)
                return {
                "app": sum !== "" ? sum : app,
                "title": sender,
                "message": msg
            };

        }
        // Case 3: We have a valid appName distinct from summary and System
        let hasDistinctApp = app !== "" && app !== "System" && app.toLowerCase() !== sum.toLowerCase();
        return {
            "app": hasDistinctApp ? app : (sum.toLowerCase().includes("whatsapp") ? sum : ""),
            "title": sum,
            "message": body
        };
    }
    readonly property real textContentHeight: {
        let h = 0;
        if (summaryText.visible && summaryText.text !== "")
            h += summaryText.implicitHeight;

        if (bodyText.visible && bodyText.text !== "")
            h += (h > 0 ? textColumn.spacing : 0) + bodyText.implicitHeight;

        return h > 0 ? h : Constants.size2Xl;
    }
    readonly property int calculatedIconSize: Math.max(Constants.sizeLg, Math.round(textContentHeight))
    // The height of the text's first line: the title's (one line), else the body's first.
    readonly property real firstLineHeight: {
        if (summaryText.visible && summaryText.text !== "")
            return summaryText.height;

        if (bodyText.visible && bodyText.text !== "")
            return bodyText.height / Math.max(1, bodyText.lineCount);

        return textColumn.height;
    }

    implicitHeight: layout.implicitHeight
    // Its width unwrapped (a bubble hugs it; the capsule sets its own width).
    implicitWidth: layout.implicitWidth + Constants.sizeSm * 2

    RowLayout {
        id: layout

        anchors.fill: parent
        anchors.margins: Constants.sizeSm
        spacing: Constants.sizeSm

        // The icon's column, as tall as the row. The icon is placed on the text, not on the row:
        // the capsule is taller than its text (its minimum height), the row's top is not the
        // text's (retours-4 L3). An urgency icon sits on the middle of the first line, an app icon
        // (as tall as the text) on the text block.
        Item {
            id: iconSlot

            Layout.fillHeight: true
            Layout.preferredWidth: iconContainer.width
            implicitHeight: iconContainer.height

            NotificationIcon {
                id: iconContainer

                objectName: "notifIcon"
                y: Math.round(textColumn.y + (iconContainer.isUrgencyIcon ? (root.firstLineHeight - iconContainer.height) / 2 : (textColumn.height - iconContainer.height) / 2))
                width: iconContainer.isUrgencyIcon ? Constants.sizeLg : root.calculatedIconSize
                height: iconContainer.width
                notifData: root.notifData
                bgColor: root.isConvex ? "transparent" : Theme.bgSecondary
                iconColor: root.critical ? Theme.danger : Theme.accent
            }

        }

        ColumnLayout {
            id: textColumn

            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 0

            ThemedText {
                id: summaryText

                objectName: "notifSummary"
                Layout.fillWidth: true
                text: root.parsedNotif.title
                color: root.critical ? Theme.danger : Theme.fg
                customSize: Constants.typeBody
                font.weight: Font.DemiBold
                maximumLineCount: 1
                elide: Text.ElideRight
                wrapMode: Text.Wrap
                visible: root.parsedNotif.title !== ""
            }

            ThemedText {
                id: bodyText

                objectName: "notifBody"
                Layout.fillWidth: true
                text: root.parsedNotif.message
                wrapMode: Text.Wrap
                color: Theme.muted
                customSize: Constants.typeCaption
                maximumLineCount: 2
                elide: Text.ElideRight
                visible: root.parsedNotif.message !== ""
            }

        }

    }

    NotificationProgressBar {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottomMargin: 0
        anchors.leftMargin: Constants.sizeSm
        anchors.rightMargin: Constants.sizeSm
        notifData: root.notifData
    }

}
