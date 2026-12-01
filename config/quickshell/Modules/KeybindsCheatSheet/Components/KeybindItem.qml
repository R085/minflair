import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components

Item {
    id: root

    property var uiElements: []
    property string desc: ""
    // A touchpad gesture doing the same (toile's binds), shown before the keys: its words, and the
    // short form after the touchpad icon ("2 ↕ / pincer"; keybinds.js gestureLabel).
    property string gesture: ""
    property string gestureLabel: gesture

    Layout.fillWidth: true
    implicitHeight: Math.max(contentRow.implicitHeight, 28)

    RowLayout {
        id: contentRow

        anchors.fill: parent
        spacing: Constants.sizeMd

        ThemedText {
            text: root.desc
            customSize: Constants.sizeSm
            color: Theme.fg
            Layout.fillWidth: true
            elide: Text.ElideRight
            Layout.alignment: Qt.AlignVCenter
        }

        Rectangle {
            visible: root.gesture !== ""
            Accessible.role: Accessible.StaticText
            Accessible.name: root.gesture
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: gestureRow.implicitWidth + Constants.sizeMd
            implicitHeight: Constants.size2Xl + 2
            radius: height / 2
            color: "transparent"
            border.color: Theme.border
            border.width: 1

            HoverHandler {
                id: gestureHover
            }

            ThemedTooltip {
                objectName: "gestureTooltip"
                text: root.gesture
                visible: gestureHover.hovered && root.gestureLabel !== root.gesture
            }

            Row {
                id: gestureRow

                anchors.centerIn: parent
                spacing: Constants.size2Xs

                SvgIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "touchpad"
                    iconSize: Constants.sizeMd
                    iconColor: Theme.muted
                    flat: true
                }

                ThemedText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.gestureLabel
                    color: Theme.muted
                    customSize: Constants.sizeSm
                }

            }

        }

        Row {
            spacing: Constants.size2Xs
            Layout.alignment: Qt.AlignVCenter

            Repeater {
                model: root.uiElements

                delegate: Item {
                    required property var modelData

                    // A cap shows its icon (assets/) and its label; its words (modelData.text) are
                    // read aloud and in the tooltip.
                    readonly property bool hasIcon: modelData.isKey && (modelData.icon || "") !== ""
                    readonly property string shown: modelData.label !== undefined ? modelData.label : modelData.text

                    width: modelData.isKey ? keyCapBase.width : sepText.implicitWidth
                    height: 26
                    Accessible.role: modelData.isKey ? Accessible.StaticText : Accessible.NoRole
                    Accessible.name: modelData.isKey ? modelData.text : ""

                    HoverHandler {
                        id: capHover

                        enabled: parent.hasIcon
                    }

                    ThemedTooltip {
                        objectName: "capTooltip"
                        text: modelData.text
                        visible: capHover.hovered && hasIcon
                    }

                    Rectangle {
                        id: keyCapBase

                        visible: modelData.isKey
                        width: Math.max(capRow.implicitWidth + Constants.sizeMd, Constants.size2Xl + 2)
                        height: Constants.size2Xl + 2
                        radius: Constants.size2Xs + 2
                        color: Theme.bgTertiary
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            id: keyCapSurface

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            height: parent.height - 2
                            radius: Constants.size2Xs + 2
                            color: Theme.bgTertiary
                            border.color: Theme.border
                            border.width: 1

                            Row {
                                id: capRow

                                anchors.centerIn: parent
                                spacing: Constants.size2Xs

                                SvgIcon {
                                    visible: hasIcon
                                    anchors.verticalCenter: parent.verticalCenter
                                    icon: hasIcon ? modelData.icon : ""
                                    iconSize: Constants.sizeMd
                                    iconColor: Theme.fg
                                    flat: true
                                }

                                ThemedText {
                                    id: capText

                                    visible: text !== ""
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.isKey ? shown : ""
                                    color: Theme.fg
                                    customSize: Constants.sizeSm
                                    font.bold: true
                                }

                            }

                        }

                    }

                    ThemedText {
                        id: sepText

                        visible: !modelData.isKey
                        text: !modelData.isKey ? shown : ""
                        color: Theme.muted
                        customSize: Constants.sizeSm
                        font.bold: true
                        anchors.verticalCenter: parent.verticalCenter
                    }

                }

            }

        }

    }

}
