pragma Singleton
import QtQuick

// Test stand-in for Minflair's AppState: records the widgets asked to close.
QtObject {
    property var closed: []

    function closeWidget(id) {
        closed = closed.concat([id]);
    }
}
