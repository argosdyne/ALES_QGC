/****************************************************************************
 * AQGC Simple UI — v1.2 navigation rail (Figma v1.2 S04 384:28019 / S06): 112 px under the status strip.
 * Top: menu (☰ / ✕), Fly · Mission · Saved missions · Settings. Bottom: "Flight actions" with the buttons the fly
 * screen puts in (default property). While the menu is open the places are at 30 %; flight actions stay usable.
 ****************************************************************************/
import QtQuick 2.12
import "."

Rectangle {
    id: rail
    property bool menuOpen: false
    default property alias actions: actionCol.data
    signal menuClicked()

    width: SimpleTheme.px(112)
    color: SimpleTheme.surfaceGlass

    MouseArea { anchors.fill: parent }      // do not pass taps to the map

    Item {
        id: places
        anchors.fill: parent
        SRailButton {
            objectName: "railMenu"
            x: SimpleTheme.px(6); y: SimpleTheme.px(14)
            kind: "menu"
            icon: rail.menuOpen ? "close" : "menu"
            current: rail.menuOpen
            onClicked: rail.menuClicked()
        }
        Rectangle { x: SimpleTheme.px(20); y: SimpleTheme.px(100); width: SimpleTheme.px(72); height: SimpleTheme.px(2); color: SimpleTheme.lineSoft }
        Column {
            x: SimpleTheme.px(6); y: SimpleTheme.px(108)
            spacing: SimpleTheme.px(6)
            opacity: rail.menuOpen ? 0.3 : 1
            enabled: !rail.menuOpen
            SRailButton { objectName: "railFly";   icon: "map";     text: qsTr("Fly");            current: simpleRoot.page === "fly";  onClicked: simpleRoot.showFly() }
            SRailButton { objectName: "railPlan";  icon: "plan";    text: qsTr("Mission");        current: simpleRoot.page === "plan"; onClicked: simpleRoot.showPlan() }
            SRailButton { objectName: "railSaved"; icon: "folder";  text: qsTr("Saved missions"); onClicked: simpleRoot.showSaved() }
            SRailButton { objectName: "railSettings"; icon: "sliders"; text: qsTr("Settings");    current: simpleRoot.page === "settings"; onClicked: simpleRoot.showSettings("general") }
        }
    }

    // Flight actions, from the bottom up
    Column {
        id: actionCol
        x: SimpleTheme.px(6)
        anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(6)
        spacing: SimpleTheme.px(6)
    }
    Rectangle {
        visible: actionCol.visibleChildren.length > 0
        x: SimpleTheme.px(20); width: SimpleTheme.px(72); height: SimpleTheme.px(2); color: SimpleTheme.lineSoft
        anchors.bottom: actionCol.top; anchors.bottomMargin: SimpleTheme.px(6)
    }
    SText {
        visible: actionCol.visibleChildren.length > 0
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: actionCol.top; anchors.bottomMargin: SimpleTheme.px(18)
        width: parent.width - SimpleTheme.px(8)
        horizontalAlignment: Text.AlignHCenter
        text: qsTr("Flight actions"); size: 16; medium: true; fitMin: 0.8
        color: SimpleTheme.textTertiary
    }
}
