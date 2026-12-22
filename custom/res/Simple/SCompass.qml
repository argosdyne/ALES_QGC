import QtQuick 2.12
import "."

// Heading dial (Figma v1.2 S49, bug #41567): N fixed at the top (north up, like the map), the arrow is the drone
// nose and turns with the heading, number = heading in degrees. Sits on the S49 card, so no fill of its own.
Item {
    id: c
    property real heading: NaN          // degrees, 0 = north
    property real designSize: 200
    width: SimpleTheme.px(designSize); height: width

    Rectangle {
        anchors.fill: parent; radius: width / 2
        color: "transparent"
        border.width: SimpleTheme.px(2); border.color: SimpleTheme.line
    }
    SText {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.08
        text: "N"; size: 30; bold: true; color: SimpleTheme.textDanger
    }
    // drone nose arrow, turned by the heading around the dial centre
    Item {
        anchors.fill: parent
        rotation: isNaN(c.heading) ? 0 : c.heading
        visible: !isNaN(c.heading)
        Behavior on rotation { RotationAnimation { duration: 150; direction: RotationAnimation.Shortest } }
        Canvas {
            id: arrow
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.27
            width: parent.width * 0.24; height: parent.height * 0.34
            onPaint: {
                var g = getContext("2d"); g.reset()
                g.fillStyle = SimpleTheme.info
                g.beginPath(); g.moveTo(width / 2, 0); g.lineTo(width, height); g.lineTo(width / 2, height * 0.78); g.lineTo(0, height); g.closePath(); g.fill()
            }
        }
    }
    SText {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: parent.height * 0.1
        text: isNaN(c.heading) ? "—" : Math.round((c.heading % 360 + 360) % 360) + "°"
        size: 34; bold: true
    }
}
