import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import qs.Core
pragma Singleton

Item {
    id: updateService

    property bool isSystemUpdating: false
    property bool packageManagerChecksEnabled: true
    property int packageManagerCheckInterval: 3.6e+06
    property string pacmanUpdatesCount: "..."
    property string aurUpdatesCount: "..."
    readonly property bool isCheckingUpdates: pacmanProc.running || aurProc.running

    signal checkUpdates()

    onPackageManagerChecksEnabledChanged: {
        if (SettingsService.settingsLoaded)
            SettingsService.saveSettings();

    }
    onPackageManagerCheckIntervalChanged: {
        if (SettingsService.settingsLoaded)
            SettingsService.saveSettings();

    }
    onIsSystemUpdatingChanged: {
        if (!updateService.isSystemUpdating) {
            updateService.pacmanUpdatesCount = "...";
            updateService.aurUpdatesCount = "...";
            checkDelayTimer.start();
        }
    }
    onCheckUpdates: {
        pacmanProc.running = false;
        pacmanProc.running = true;
        aurProc.running = false;
        aurProc.running = true;
    }

    Process {
        id: pacmanProc

        command: ["sh", "-c", "checkupdates | wc -l || echo 0"]

        stdout: SplitParser {
            onRead: (data) => {
                updateService.pacmanUpdatesCount = data.trim();
            }
        }

    }

    Process {
        id: aurProc

        command: ["sh", "-c", SettingsService.aurHelper + " -Qua | wc -l || echo 0"]

        stdout: SplitParser {
            onRead: (data) => {
                updateService.aurUpdatesCount = data.trim();
            }
        }

    }

    // pacman's lock (/var/lib/pacman/db.lck) while it runs: the folder is watched (inotify), never
    // polled (perf audit 7).
    FolderListModel {
        id: pacmanLock

        folder: "file:///var/lib/pacman"
        nameFilters: ["db.lck"]
        showDirs: false
        showHidden: true
        onCountChanged: updateService.isSystemUpdating = pacmanLock.count > 0
    }

    Timer {
        id: hourlyUpdateTimer

        interval: updateService.packageManagerCheckInterval
        running: updateService.packageManagerChecksEnabled
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            pacmanProc.running = false;
            pacmanProc.running = true;
            aurProc.running = false;
            aurProc.running = true;
        }
    }

    Timer {
        id: checkDelayTimer

        interval: 800
        repeat: false
        onTriggered: {
            pacmanProc.running = false;
            pacmanProc.running = true;
            aurProc.running = false;
            aurProc.running = true;
        }
    }

}
