pragma Singleton
import QtQuick

// Test stand-in for Minflair's AppState: the widgets open now, and those asked to close.
QtObject {
    property var openWidgets: []
    property var closed: []

    function isWidgetOpen(id) {
        return openWidgets.indexOf(id) !== -1;
    }

    function openWidget(id) {
        if (!isWidgetOpen(id))
            openWidgets = openWidgets.concat([id]);
    }

    function closeWidget(id) {
        closed = closed.concat([id]);
        openWidgets = openWidgets.filter((w) => w !== id);
    }

    function closeAllWidgets() {
        openWidgets = [];
    }
}
