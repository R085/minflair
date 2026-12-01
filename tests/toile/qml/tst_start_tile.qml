import QtQuick
import QtTest
import "../../../config/quickshell/Modules/Dashboard"

// A start menu tile (StartTile) holding a button shown on hover, as a recent application's star:
// the pointer over the button keeps the tile hovered (the button stays shown), and a click on it is
// the button's, never the tile's (pin, not launch).
Item {
    id: scene

    width: 300
    height: 100

    StartTile {
        id: tile

        property int activations: 0

        x: 0
        y: 0
        width: 300
        height: 40
        onActivated: activations++

        Rectangle {
            id: star

            property int clicks: 0

            x: 260
            y: 8
            width: 24
            height: 24
            visible: tile.hovered
            color: "gold"

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onClicked: star.clicks++
            }
        }
    }

    TestCase {
        name: "StartTile"
        when: windowShown

        function test_star_stays_and_takes_its_click() {
            mouseMove(scene, 100, 20);
            tryCompare(tile, "hovered", true);
            verify(star.visible);
            let seen = [];
            for (let x of [262, 266, 270, 274, 278, 280]) {
                mouseMove(scene, x, 20);
                wait(10);
                seen.push(tile.hovered && star.visible);
            }
            compare(JSON.stringify(seen), JSON.stringify([true, true, true, true, true, true]));
            mouseClick(scene, 272, 20);
            compare(star.clicks, 1);
            compare(tile.activations, 0, "the tile did not launch");
            mouseClick(scene, 100, 20);
            compare(tile.activations, 1);
        }
    }
}
