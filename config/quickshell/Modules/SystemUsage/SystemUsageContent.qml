import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Services

Item {
    id: root

    property var widget: null
    readonly property real defaultWidth: 650

    // The live figures run only while this shows (SystemStats' daemon, counted by its views).
    property bool _holdsStats: false

    function _holdStats(on) {
        if (on === root._holdsStats)
            return ;

        root._holdsStats = on;
        if (on)
            SystemStats.acquire();
        else
            SystemStats.release();
    }

    implicitWidth: defaultWidth
    implicitHeight: mainLayout.implicitHeight
    width: implicitWidth
    height: implicitHeight
    onVisibleChanged: root._holdStats(root.visible)
    Component.onCompleted: root._holdStats(root.visible)
    Component.onDestruction: root._holdStats(false)

    ColumnLayout {
        id: mainLayout

        anchors.fill: parent
        // The daemon starts with the first view: until its first sample (0.3 to 0.5 s, once per
        // session), no zeros; after, the last figures until the next.
        opacity: SystemStats.sampled ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Constants.animFast
            }

        }
        spacing: Constants.sizeLg

        // Row 1: CPU + Memory
        RowLayout {
            spacing: Constants.sizeLg
            Layout.fillWidth: true

            StorageCard {
                implicitWidth: 380
                Layout.fillHeight: true
                disks: SystemStats.disks
            }

            MemoryCard {
                Layout.fillWidth: true
                Layout.fillHeight: true
            }

        }

        // Row 2: Storage (with disk selector) + GPU
        RowLayout {
            spacing: Constants.sizeLg
            Layout.fillWidth: true

            CpuCard {
                Layout.fillWidth: true
                implicitWidth: 290
                Layout.fillHeight: true
            }

            GpuCard {
                Layout.fillWidth: visible
                Layout.fillHeight: true
                visible: SystemStats.hasGpu
            }

        }

    }

}
