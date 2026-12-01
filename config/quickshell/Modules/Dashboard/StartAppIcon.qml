import QtQuick
import Quickshell
import qs.Core
import qs.Core.Components

// An application's icon (its .desktop Icon: a theme name or a path), as the launcher draws it; a
// rocket when there is none.
Item {
    id: root

    property string icon: ""
    property int size: Constants.size2Xl
    property bool highlighted: false
    // A file:// URL or the icon theme's; "" when there is none.
    readonly property string _source: {
        if (!root.icon)
            return "";

        let path = root.icon;
        let home = Quickshell.env("HOME");
        if (path.startsWith("$HOME"))
            path = home + path.substring(5);
        else if (path.startsWith("~"))
            path = home + path.substring(1);
        if (path.startsWith("/") || path.startsWith("file://"))
            return path.startsWith("file://") ? path : "file://" + path;

        return Quickshell.iconPath(path, true);
    }

    implicitWidth: root.size
    implicitHeight: root.size

    Image {
        id: image

        anchors.fill: parent
        sourceSize: Qt.size(root.size * 2, root.size * 2)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        visible: status === Image.Ready
        source: root._source
    }

    SvgIcon {
        anchors.centerIn: parent
        visible: !image.visible
        icon: "rocket"
        iconSize: Math.round(root.size * 0.8)
        flat: true
        iconColor: root.highlighted ? Theme.accent : Theme.muted
    }

}
