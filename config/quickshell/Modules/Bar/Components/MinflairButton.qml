import QtQuick
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Bar

BarButton {
    id: root

    property int iconSize: Constants.size2Xl + 4
    property bool spinOnHover: true

    widgetId: "dashboard"
    implicitWidth: minflair.implicitWidth
    implicitHeight: minflair.implicitHeight
    height: implicitHeight

    AnimatedMinflair {
        id: minflair

        anchors.centerIn: parent
        iconSize: root.iconSize
        spinOnHover: root.spinOnHover
        hoverFromHost: true
        hovered: root.hovered

        Behavior on scale {
            NumberAnimation {
                duration: Constants.animFast
                easing.type: Easing.OutQuad
            }

        }

    }

}
