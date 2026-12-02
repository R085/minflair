import QtQuick
import QtTest
import qs.Core.Services
import "../../../config/quickshell/Modules/Settings/NotificationSettings"

// Settings > Notifications (retours-7 X1): the time left's style, "Barre" (default) or "Tirets",
// written to SettingsService.notifProgressStyle; texts in the OS's language.
Item {
    id: scene

    width: 500
    height: 300

    Component {
        id: pageFactory

        NotificationSettings {
            width: 500
            height: 300
        }
    }

    TestCase {
        name: "NotificationSettings"
        when: windowShown

        function cleanup() {
            SettingsService.notifProgressStyle = "bar";
            FileSearchService.lang = "fr";
        }

        function test_choice_reaches_the_setting() {
            const page = createTemporaryObject(pageFactory, scene);
            const row = findChild(page, "notifProgressStyle");
            verify(row !== null);
            compare(row.currentValue, "bar", "the bar by default");
            compare(row.model.map((m) => m.text), ["Barre", "Tirets"]);
            row.activated("dashes");
            compare(SettingsService.notifProgressStyle, "dashes");
            compare(row.currentValue, "dashes");
            row.activated("bogus");
            compare(SettingsService.notifProgressStyle, "bar", "anything else is the bar");
        }

        function test_english() {
            FileSearchService.lang = "en";
            const page = createTemporaryObject(pageFactory, scene);
            const row = findChild(page, "notifProgressStyle");
            compare(row.label, "Time left");
            compare(row.model.map((m) => m.text), ["Bar", "Dashes"]);
        }
    }
}
