import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Core.Services

AppContainer {
    id: root

    AppGroup {
        title: Constants.pick("Applications par défaut", "Default apps")
        icon: "star"

        ThemedSelect {
            id: playerSelect

            function syncIndex() {
                let current = SettingsService.musicPlayer;
                if (!current || current === "")
                    current = "none";

                let idx = model.indexOf(current);
                playerSelect.currentIndex = idx !== -1 ? idx : 0;
            }

            label: Constants.pick("Lecteur de musique", "Music player")
            description: Constants.pick("Pour les widgets de musique", "For the media widgets")
            model: {
                let players = ["none"];
                for (let i = 0; i < MprisService.availablePlayers.length; i++) {
                    let p = MprisService.availablePlayers[i];
                    if (players.indexOf(p.id) === -1)
                        players.push(p.id);

                }
                if (SettingsService.musicPlayer && players.indexOf(SettingsService.musicPlayer) === -1 && SettingsService.musicPlayer !== "custom" && SettingsService.musicPlayer !== "none" && SettingsService.musicPlayer !== "")
                    players.push(SettingsService.musicPlayer);

                if (players.indexOf("custom") === -1)
                    players.push("custom");

                return players;
            }
            Component.onCompleted: syncIndex()
            onModelChanged: syncIndex()
            onActivated: (index) => {
                let player = model[index];
                if (player === "none") {
                    SettingsService.musicPlayer = "none";
                    SettingsService.musicPlayerCommand = "";
                } else {
                    SettingsService.musicPlayer = player;
                    if (player !== "custom") {
                        let playerObj = MprisService.getPlayerById(player);
                        if (playerObj)
                            SettingsService.musicPlayerCommand = playerObj.exec;
                        else
                            SettingsService.musicPlayerCommand = player;
                    }
                }
            }
            textMap: {
                let map = {
                    "none": Constants.pick("Aucun", "None")
                };
                for (let i = 0; i < MprisService.availablePlayers.length; i++) {
                    let p = MprisService.availablePlayers[i];
                    map[p.id] = p.name;
                }
                map["custom"] = Constants.pick("Autre commande", "Custom command");
                return map;
            }
            iconMap: {
                "spotify": "spotify",
                "youtube-music": "youtube",
                "mpd": "music",
                "kew": "music",
                "vlc": "music",
                "mpv": "music",
                "custom": "terminal"
            }

            Connections {
                function onMusicPlayerChanged() {
                    playerSelect.syncIndex();
                }

                target: SettingsService
            }

            Connections {
                function onAvailablePlayersChanged() {
                    playerSelect.syncIndex();
                }

                target: MprisService
            }

        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeMd
            visible: SettingsService.musicPlayer === "custom"

            ThemedTextField {
                Layout.fillWidth: true
                placeholderText: Constants.pick("Commande du lecteur…", "Player command…")
                text: SettingsService.musicPlayerCommand
                onEditingFinished: {
                    SettingsService.musicPlayerCommand = text;
                }
            }

        }

        ThemedSelect {
            id: browserSelect

            label: Constants.pick("Navigateur", "Browser")
            description: Constants.pick("Pour la recherche web du lanceur", "For the launcher's web search")
            model: {
                let browsers = ["system"];
                for (let i = 0; i < SettingsService.availableBrowsers.length; i++) browsers.push(SettingsService.availableBrowsers[i].id)
                return browsers;
            }
            currentIndex: {
                if (!SettingsService.launcherBrowser)
                    return 0;

                let idx = model.indexOf(SettingsService.launcherBrowser);
                return idx !== -1 ? idx : 0;
            }
            textMap: {
                let map = {
                    "system": Constants.pick("Celui du système", "System default")
                };
                for (let i = 0; i < SettingsService.availableBrowsers.length; i++) {
                    let browser = SettingsService.availableBrowsers[i];
                    map[browser.id] = browser.name;
                }
                return map;
            }
            onActivated: (index) => {
                let id = model[index];
                SettingsService.launcherBrowser = id === "system" ? "" : id;
            }
        }

    }

    AppGroup {
        title: Constants.pick("Citations", "Quotes")
        icon: "quote"

        ThemedSelect {
            label: Constants.pick("Catégorie de citations", "Quote category")
            description: Constants.pick("Pour le widget de citations", "For the quote widget")
            model: QuoteService.categories
            currentIndex: {
                let idx = model.indexOf(SettingsService.quoteCategory);
                return idx !== -1 ? idx : 0;
            }
            onActivated: (index) => {
                SettingsService.quoteCategory = model[index];
            }
        }

    }

    AppGroup {
        title: "GitHub"
        icon: "github"
        showDividers: false

        ColumnLayout {
            Layout.fillWidth: true

            ThemedText {
                text: Constants.pick("Nom d'utilisateur GitHub", "GitHub username")
            }

            ThemedTextField {
                Layout.fillWidth: true
                placeholderText: "octocat"
                text: SettingsService.githubUsername
                onEditingFinished: {
                    SettingsService.githubUsername = text;
                }
            }

        }

        ColumnLayout {
            Layout.fillWidth: true

            ThemedText {
                text: Constants.pick("Jeton d'accès GitHub", "GitHub access token")
            }

            ThemedTextField {
                Layout.fillWidth: true
                placeholderText: "ghp_xxxxxxxxxxxxxxxxxxxx"
                isPassword: true
                text: SettingsService.githubToken
                onEditingFinished: {
                    SettingsService.githubToken = text;
                }
            }

        }

    }

}
