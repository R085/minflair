import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Modules.Settings.Components

// One of toile's settings with a generic control: a switch (bool), a slider (num), segments or a
// list (enum). The value shown is toile's; a change goes to toile (`set`) and comes back from it.
// A slider sends on release (or 150 ms after the last wheel or key step), not at every pixel.
ColumnLayout {
    id: row

    objectName: "toileSettingRow"

    required property var controller
    required property string key
    required property string type
    readonly property var setting: row.controller.setting(row.key)
    readonly property bool atDefault: row.controller.isDefault(row.key)
    readonly property string label: row.setting ? row.setting.label : ""
    readonly property string help: row.setting ? row.setting.help : ""
    // A slider being moved: its value, until toile answered (NaN otherwise).
    property real _pending: NaN

    function _commit() {
        commitTimer.stop();
        if (isNaN(row._pending))
            return ;

        const v = row._pending;
        row.controller.apply(row.key, v, function() {
            if (row._pending === v)
                row._pending = NaN;

        });
    }

    Layout.fillWidth: true
    spacing: Constants.size2Xs

    Timer {
        id: commitTimer

        interval: 150
        repeat: false
        onTriggered: row._commit()
    }

    // bool
    SettingToggle {
        id: toggle

        objectName: "toileToggle"
        visible: row.type === "bool"
        Layout.fillWidth: true
        label: row.label
        description: row.help
        onToggled: (checked) => {
            row.controller.apply(row.key, checked, function(ok) {
                // Refused: back to toile's value.
                if (!ok && row.setting)
                    toggle.checked = row.setting.value === true;

            });
        }

        // toile's value, again after each click (a click alone would end a plain binding).
        Binding on checked {
            value: row.setting ? row.setting.value === true : false
            when: row.type === "bool"
        }

    }

    // num
    SettingRowTemplate {
        visible: row.type === "num"
        Layout.fillWidth: true
        label: row.label
        description: row.help

        RowLayout {
            spacing: Constants.sizeSm

            ThemedText {
                Layout.preferredWidth: 48
                horizontalAlignment: Text.AlignRight
                text: row.setting && row.type === "num" ? row.controller.format(row.key, isNaN(row._pending) ? row.setting.value : row._pending) : ""
                color: Theme.muted
                font.bold: true
            }

            ThemedSlider {
                id: slider

                objectName: "toileSlider"
                Layout.preferredWidth: 220
                Layout.fillWidth: false
                from: row.setting && row.type === "num" ? row.setting.min : 0
                to: row.setting && row.type === "num" ? row.setting.max : 1
                stepSize: row.setting && row.type === "num" ? row.setting.step : 0.01
                value: row.setting && row.type === "num" ? (isNaN(row._pending) ? row.setting.value : row._pending) : 0
                showValue: false
                onMoved: (v) => {
                    row._pending = v;
                    if (!slider.pressed)
                        commitTimer.restart();

                }
                onPressedChanged: {
                    if (!slider.pressed)
                        row._commit();

                }
            }

        }

    }

    // enum: segments up to three choices, a list beyond.
    SettingSegmented {
        objectName: "toileSegments"
        visible: row.type === "enum" && row.setting !== null && row.setting.choices.length <= 3
        Layout.fillWidth: true
        label: row.label
        description: row.help
        model: {
            if (!row.setting || row.type !== "enum")
                return [];

            return row.setting.choices.map((c) => {
                return {
                    "text": c.label,
                    "value": c.value
                };
            });
        }
        currentValue: row.setting ? row.setting.value : ""
        onActivated: (value) => {
            return row.controller.apply(row.key, value);
        }
    }

    ThemedSelect {
        id: select

        objectName: "toileSelect"
        visible: row.type === "enum" && row.setting !== null && row.setting.choices.length > 3
        Layout.fillWidth: true
        label: row.label
        description: row.help
        comboWidth: 220
        model: row.setting && row.type === "enum" ? row.setting.choices.map((c) => {
            return c.label;
        }) : []
        currentIndex: {
            if (!row.setting || row.type !== "enum")
                return 0;

            for (let i = 0; i < row.setting.choices.length; i++) {
                if (row.setting.choices[i].value === row.setting.value)
                    return i;

            }
            return 0;
        }
        onActivated: (index) => {
            if (row.setting && index >= 0 && index < row.setting.choices.length)
                row.controller.apply(row.key, row.setting.choices[index].value, function(ok) {
                // Refused: the list shows toile's choice again (its bound index did not change).
                if (!ok)
                    select.currentIndexChanged();

            });
        }
    }

    // Back to toile's default, shown only when the value differs from it.
    RowLayout {
        visible: row.setting !== null && !row.atDefault
        Layout.fillWidth: true
        spacing: Constants.sizeXs

        Item {
            Layout.fillWidth: true
        }

        ThemedText {
            text: row.setting ? Constants.pick("Par défaut\u00a0: ", "Default: ") + row.controller.format(row.key, row.setting.def) : ""
            customSize: Constants.sizeXs + 3
            color: Theme.muted
        }

        SvgIconButton {
            icon: "refresh"
            iconSize: Constants.sizeMd
            flat: true
            iconColor: Theme.muted
            onClicked: row.controller.reset(row.key)
        }

    }

}
