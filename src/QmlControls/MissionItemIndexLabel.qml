import QtQuick          2.3
import QtQuick.Controls 1.2
import QtGraphicalEffects 1.0

import QGroundControl.ScreenTools 1.0
import QGroundControl.Palette     1.0

Canvas {
    id:     root

    width:  _width
    height: _height

    signal clicked(point position)

    property string label                           ///< Label to show to the side of the index indicator
    property int    index:                  0       ///< Index to show in the indicator, 0 will show single char label instead, -1 first char of label in indicator full label to the side
    property bool   checked:                false
    property bool   small:                  !checked
    property bool   child:                  false
    property bool   highlightSelected:      false
    property bool   simpleHome:             false   // AQGC Simple UI v1.2: home point in map/home purple
    property bool   simplePin:              false   // AQGC Simple UI v1.2: Go here target = orange pin, no letter or label
    property bool   simpleStyle:            false   // AQGC Simple UI v1.2 (Figma S23): dark circle + orange number, selected = blue
    property var    color:                  simplePin ? "#ff7a1a" : simpleHome ? "#a688ff" : simpleStyle ? (checked ? "#5b8cff" : "#14161a") : checked ? "green" : (child ? qgcPal.mapIndicatorChild : qgcPal.mapIndicator)
    property real   anchorPointX:           simplePin ? _width / 2 : _height / 2
    property real   anchorPointY:           simplePin ? _height * 43 / 48 : _height / 2  // pin: the tip
    property bool   specifiesCoordinate:    true
    property real   gimbalYaw
    property real   vehicleYaw
    property bool   showGimbalYaw:          false
    property bool   showSequenceNumbers:    true

    // Simple UI v1.2 (Figma S04 / S36): home = dark rounded square, purple border, purple house (no letter)
    property real   _simpleHomeSize:    Math.round(ScreenTools.defaultFontPixelHeight * (simplePin ? 1.4 : 1.55))
    property bool   _simpleShape:       simpleHome || simplePin
    property real   _width:             _simpleShape ? _simpleHomeSize : showGimbalYaw ? Math.max(_gimbalYawWidth, labelControl.visible ? labelControl.width : indicator.width) : (labelControl.visible ? labelControl.width : indicator.width)
    property real   _height:            _simpleShape ? _simpleHomeSize : showGimbalYaw ? _gimbalYawWidth : (labelControl.visible ? labelControl.height : indicator.height)
    property real   _gimbalYawRadius:   ScreenTools.defaultFontPixelHeight
    property real   _gimbalYawWidth:    _gimbalYawRadius * 2
    property real   _smallRadiusRaw:    Math.ceil((ScreenTools.defaultFontPixelHeight * ScreenTools.smallFontPointRatio) / 2)
    property real   _smallRadius:       _smallRadiusRaw + ((_smallRadiusRaw % 2 == 0) ? 1 : 0) // odd number for better centering
    property real   _normalRadiusRaw:   Math.ceil(ScreenTools.defaultFontPixelHeight * 0.66)
    property real   _normalRadius:      _normalRadiusRaw + ((_normalRadiusRaw % 2 == 0) ? 1 : 0)
    property real   _indicatorRadius:   small ? _smallRadius : _normalRadius
    property real   _gimbalRadians:     degreesToRadians(vehicleYaw + gimbalYaw - 90)
    property real   _labelMargin:       2
    property real   _labelRadius:       _indicatorRadius + _labelMargin
    property string _label:             label.length > 1 ? label : ""
    property string _index:             index === 0 || index === -1 ? label.charAt(0) : (showSequenceNumbers ? index : "")

    onColorChanged:         requestPaint()
    onShowGimbalYawChanged: requestPaint()
    onGimbalYawChanged:     requestPaint()
    onVehicleYawChanged:    requestPaint()

    QGCPalette { id: qgcPal }

    function degreesToRadians(degrees) {
        return (Math.PI/180)*degrees
    }

    function paintGimbalYaw(context) {
        if (showGimbalYaw) {
            context.save()
            context.globalAlpha = 0.75
            context.beginPath()
            context.moveTo(anchorPointX, anchorPointY)
            context.arc(anchorPointX, anchorPointY, _gimbalYawRadius,  _gimbalRadians + degreesToRadians(45), _gimbalRadians + degreesToRadians(-45), true /* clockwise */)
            context.closePath()
            context.fillStyle = "white"
            context.fill()
            context.restore()
        }
    }

    onPaint: {
        var context = getContext("2d")
        context.clearRect(0, 0, width, height)
        paintGimbalYaw(context)
    }

    Behavior on _indicatorRadius { PropertyAnimation {} }

    Rectangle {
        id:                     labelControl
        anchors.leftMargin:     -((_labelMargin * 2) + indicator.width)
        anchors.rightMargin:    -(_labelMargin * 2)
        anchors.fill:           labelControlLabel
        color:                  "white"
        opacity:                0.5
        radius:                 _labelRadius
        visible:                _label.length !== 0 && !small && !_simpleShape
    }

    QGCLabel {
        id:                     labelControlLabel
        anchors.topMargin:      -_labelMargin
        anchors.bottomMargin:   -_labelMargin
        anchors.leftMargin:     _labelMargin
        anchors.left:           indicator.right
        anchors.top:            indicator.top
        anchors.bottom:         indicator.bottom
        color:                  "black"
        text:                   _label
        verticalAlignment:      Text.AlignVCenter
        visible:                labelControl.visible
    }

    Rectangle {
        id:                             indicator
        anchors.horizontalCenter:       parent.left
        anchors.verticalCenter:         parent.top
        anchors.horizontalCenterOffset: anchorPointX
        anchors.verticalCenterOffset:   anchorPointY
        width:                          _indicatorRadius * 2
        height:                         width
        color:                          root.color
        radius:                         _indicatorRadius
        visible:                        !_simpleShape
        border.color:                   simpleStyle && !checked ? Qt.rgba(1,1,1,0.25) : "transparent"
        border.width:                   simpleStyle && !checked ? 1 : 0

        QGCLabel {
            anchors.fill:           parent
            horizontalAlignment:    Text.AlignHCenter
            verticalAlignment:      Text.AlignVCenter
            color:                  simpleStyle && !checked ? "#ff7a1a" : "white"
            font.bold:              simpleStyle
            font.pointSize:         ScreenTools.defaultFontPointSize
            fontSizeMode:           Text.Fit
            text:                   _index
        }
    }

    Rectangle {
        id:                 simpleHomeBox
        anchors.fill:       parent
        visible:            simpleHome
        radius:             width * 0.22
        color:              "#14161a"
        border.color:       root.color
        border.width:       Math.max(2, Math.round(width * 3 / 56))
        Image {
            id:                 simpleHomeIcon
            anchors.centerIn:   parent
            width:              parent.width * 0.5
            height:             width
            sourceSize.width:   width
            sourceSize.height:  height
            source:             simpleHome ? "qrc:/simple/icons/home.svg" : ""
            visible:            false
        }
        ColorOverlay {
            anchors.fill:   simpleHomeIcon
            source:         simpleHomeIcon
            color:          root.color
            visible:        simpleHome
        }
    }

    Image {
        id:                 simplePinIcon
        anchors.fill:       parent
        sourceSize.width:   width
        sourceSize.height:  height
        source:             simplePin ? "qrc:/simple/icons/pin.svg" : ""
        visible:            false
    }
    ColorOverlay {
        anchors.fill:   simplePinIcon
        source:         simplePinIcon
        color:          root.color
        visible:        simplePin
    }

    // Extra circle to indicate selection
    Rectangle {
        width:          indicator.width * 2
        height:         width
        radius:         width * 0.5
        color:          Qt.rgba(0,0,0,0)
        border.color:   Qt.rgba(1,1,1,0.5)
        border.width:   1
        visible:        checked && highlightSelected && !_simpleShape
        anchors.centerIn: indicator
    }

    // The mouse click area is always the size of a normal indicator
    Item {
        id:                 mouseAreaFill
        anchors.margins:    _simpleShape ? 0 : (small ? -(_normalRadius - _smallRadius) : 0)
        anchors.fill:       simpleHome ? simpleHomeBox : simplePin ? simplePinIcon : indicator
    }

    QGCMouseArea {
        fillItem:   mouseAreaFill
        onClicked: (mouse) => {
            focus = true
            parent.clicked(Qt.point(mouse.x, mouse.y))
        }
    }
}
