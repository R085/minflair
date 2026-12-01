import QtQuick
import "../../Core/Utils/start_search.js" as Search

// What the start menu's search shows for the text typed (start_search.js): applications first,
// then files, then actions (the launcher last, with the text). Three sections for the keyboard's
// cursor (start_menu.js move): 0 applications, 1 files, 2 actions. QtQuick only: the menu gives it
// the applications, the files (FileSearchService.files) and toile's saved places.
QtObject {
    id: sm

    property string query: ""
    property var apps: []
    // start_search.js prepare: {paths, keys, dirs, count}.
    property var files: null
    property bool filesEnabled: true
    // toile's saved places: [{n}].
    property var places: []
    property string lang: "en"
    readonly property bool active: sm.query.trim() !== ""
    readonly property var actionDefs: Search.actionList(sm.lang, sm.places)
    readonly property var appResults: sm.active ? Search.searchApps(sm.apps, sm.query, Search.APPS_MAX) : []
    readonly property var fileResults: (sm.active && sm.filesEnabled) ? Search.searchFiles(sm.files, sm.query, Search.FILES_MAX) : []
    readonly property var actionResults: sm.active ? Search.searchActions(sm.actionDefs, sm.query, sm.lang, Search.ACTIONS_MAX) : []
    readonly property var sections: [{
        "count": sm.appResults.length,
        "cols": 1
    }, {
        "count": sm.fileResults.length,
        "cols": 1
    }, {
        "count": sm.actionResults.length,
        "cols": 1
    }]

    // {kind: "app" | "file" | "action", item}, or null.
    function at(s, i) {
        let list = s === 0 ? sm.appResults : (s === 1 ? sm.fileResults : (s === 2 ? sm.actionResults : null));
        if (list === null || i < 0 || i >= list.length)
            return null;

        return {
            "kind": s === 0 ? "app" : (s === 1 ? "file" : "action"),
            "item": list[i]
        };
    }

    // The best result (what Enter in the search field opens): the first of the first section.
    function best() {
        for (let s = 0; s < 3; s++) {
            if (sm.sections[s].count > 0)
                return {
                "s": s,
                "i": 0
            };

        }
        return {
            "s": -1,
            "i": 0
        };
    }

}
