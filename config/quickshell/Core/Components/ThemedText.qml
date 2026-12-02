import QtQuick
import qs.Core
import qs.Core.Services

Text {
    property int customSize: Constants.sizeSm
    // The type scale's floor (Constants.typeCaption): no text of the HUD is smaller. A glyph used
    // as a mark (a separator dot) sets it to 0.
    property int minSize: Constants.typeCaption

    font.family: Constants.fontFamily
    font.pixelSize: Math.round(Math.max(minSize, customSize) * SettingsService.fontScale)
    color: Theme.fg
}
