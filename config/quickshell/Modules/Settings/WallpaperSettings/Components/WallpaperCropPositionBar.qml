import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Settings.Components

SettingSegmented {
    id: positionBarRoot

    required property var previewRoot
    readonly property string currentPos: {
        let cur = HyprlandService.wpCropGravity;
        if (previewRoot.isWider) {
            if (cur.includes("left"))
                return "left";

            if (cur.includes("right"))
                return "right";

            return "center";
        } else {
            if (cur.includes("top"))
                return "top";

            if (cur.includes("bottom"))
                return "bottom";

            return "center";
        }
    }
    readonly property var optionsModel: {
        if (previewRoot.isWider)
            return [{
            "text": Constants.pick("Gauche", "Left"),
            "value": "left"
        }, {
            "text": Constants.pick("Centre", "Center"),
            "value": "center"
        }, {
            "text": Constants.pick("Droite", "Right"),
            "value": "right"
        }];
        else
            return [{
            "text": Constants.pick("Haut", "Top"),
            "value": "top"
        }, {
            "text": Constants.pick("Centre", "Center"),
            "value": "center"
        }, {
            "text": Constants.pick("Bas", "Bottom"),
            "value": "bottom"
        }];
    }

    label: Constants.pick("Point d'intérêt", "Focus point")
    model: optionsModel
    currentValue: currentPos
    visible: previewRoot.isCropMode && (previewRoot.isWider || previewRoot.isTaller)
    onActivated: (val) => {
        previewRoot.selectPosition(val);
    }
}
