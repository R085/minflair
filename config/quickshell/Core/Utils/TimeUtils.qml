import QtQuick
import "lang.js" as Lang
pragma Singleton

QtObject {
    function toDate(value) {
        if (value === undefined || value === null)
            return null;

        if (value instanceof Date)
            return isNaN(value.getTime()) ? null : value;

        let numeric = Number(value);
        if (isNaN(numeric))
            return null;

        // Accept both seconds and milliseconds since epoch.
        return new Date(numeric < 1e+10 ? numeric * 1000 : numeric);
    }

    // How long ago, in the HUD's language (lang: Constants.lang; lang.js timeAgo).
    function timeAgo(value, now, lang) {
        let date = toDate(value);
        let current = toDate(now);
        if (!date || !current)
            return "…";

        return Lang.timeAgo(lang, (current.getTime() - date.getTime()) / 1000);
    }

}
