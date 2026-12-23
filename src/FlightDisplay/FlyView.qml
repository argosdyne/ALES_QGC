/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick                  2.12
import QtQuick.Controls         2.4
import QtQuick.Dialogs          1.3
import QtQuick.Layouts          1.12

import QtLocation               5.3
import QtPositioning            5.3
import QtQuick.Window           2.2
import QtQml.Models             2.1

import QGroundControl               1.0
import QGroundControl.Controllers   1.0
import QGroundControl.Controls      1.0
import QGroundControl.FactSystem    1.0
import QGroundControl.FlightDisplay 1.0
import QGroundControl.FlightMap     1.0
import QGroundControl.Palette       1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Vehicle       1.0

Item {
    id: _root

    // These should only be used by MainRootWindow
    property var planController:    _planController
    property var guidedController:  _guidedController

    PlanMasterController {
        id:                     _planController
        flyView:                true
        Component.onCompleted:  start()
    }

    property bool   _mainWindowIsMap:       mapControl.pipState.state === mapControl.pipState.fullState
    property bool   _isFullWindowItemDark:  _mainWindowIsMap ? mapControl.isSatelliteMap : true
    property var    _activeVehicle:         globals.activeVehicle ? globals.activeVehicle : QGroundControl.multiVehicleManager.activeVehicle
    property var    _missionController:     _planController.missionController
    property var    _geoFenceController:    _planController.geoFenceController
    property var    _rallyPointController:  _planController.rallyPointController
    property real   _margins:               ScreenTools.defaultFontPixelWidth / 2
    property var    _guidedController:      guidedActionsController
    property var    _guidedActionList:      guidedActionList
    property var    _guidedValueSlider:     guidedValueSlider
    property var    _widgetLayer:           widgetLayer
    property real   _toolsMargin:           ScreenTools.defaultFontPixelWidth * 0.75
    property rect   _centerViewport:        Qt.rect(0, 0, width, height)
    property real   _rightPanelWidth:       ScreenTools.defaultFontPixelWidth * 30
    property var    _mapControl:            mapControl

    property real   _fullItemZorder:    0
    property real   _pipItemZorder:     QGroundControl.zOrderWidgets

    property double _ar:                QGroundControl.videoManager.aspectRatio
    property bool   _showGrid:          QGroundControl.settingsManager.videoSettings.gridLines.rawValue > 0
    property var    _dynamicCameras:    globals.activeVehicle ? globals.activeVehicle.cameraManager : null
    property bool   _connected:         globals.activeVehicle ? !globals.activeVehicle.communicationLost : false
    property int    _curCameraIndex:    _dynamicCameras ? _dynamicCameras.currentCamera : 0
    property bool   _isCamera:          _dynamicCameras ? _dynamicCameras.cameras.count > 0 : false
    property var    _camera:            _isCamera ? _dynamicCameras.cameras.get(_curCameraIndex) : null

    function _calcCenterViewPort() {
        var newToolInset = Qt.rect(0, 0, width, height)
        toolstrip.adjustToolInset(newToolInset)
        if (QGroundControl.corePlugin.options.instrumentWidget) {
            flightDisplayViewWidgets.adjustToolInset(newToolInset)
        }
    }

    QGCToolInsets {
        id:                     _toolInsets
        leftEdgeBottomInset:    _pipOverlay.visible ? _pipOverlay.x + _pipOverlay.width : 0
        bottomEdgeLeftInset:    _pipOverlay.visible ? parent.height - _pipOverlay.y : 0
    }

    FlyViewWidgetLayer {
        id:                     widgetLayer
        anchors.top:            parent.top
        anchors.bottom:         parent.bottom
        anchors.left:           parent.left
        anchors.right:          guidedValueSlider.visible ? guidedValueSlider.left : parent.right
        z:                      _fullItemZorder + 1
        parentToolInsets:       _toolInsets
        mapControl:             _mapControl
        visible:                !QGroundControl.videoManager.fullScreen
    }


    FlyViewCustomLayer {
        id:                 customOverlay
        anchors.fill:       widgetLayer
        z:                  _fullItemZorder + 2
        parentToolInsets:   widgetLayer.totalToolInsets
        mapControl:         _mapControl
        tetherCriticalBannerOffset: tetherCriticalBanner.visible ? tetherCriticalBanner.y + tetherCriticalBanner.height + _toolsMargin : 0
        lidarPanelInset:    lidarPanelLoader.item ? lidarPanelLoader.width + _toolsMargin : 0
        visible:            _mainWindowIsMap //!QGroundControl.videoManager.fullScreen
    }

    //-----------------------------------------------------------
    // YellowScan LiDAR panel (YS-03, right side). Opened by toolstrip [LiDAR] / toolbar LiDAR indicator.
    // Tuleap bug #28122: it was inside the custom layer, which is shown only while the map is the main view.
    // With the camera video as main view the panel opened hidden while the camera controls it replaces were
    // hidden. It now sits here, like the Tether panel, so it shows in both views. Same z as before (above
    // the widget layer, below the PiP / FPV windows).
    Loader {
        id:                 lidarPanelLoader
        anchors.right:      widgetLayer.right
        anchors.top:        widgetLayer.top
        anchors.margins:    _toolsMargin
        z:                  customOverlay.z + 1
        visible:            widgetLayer.visible
        active:             mainWindow.lidarPanelShown
        source:             "qrc:/qml/LiDARPanel.qml"

        onLoaded: item.maxHeight = Qt.binding(function() { return widgetLayer.height - (_toolsMargin * 2) })
    }

    // Development tool for visualizing the insets for a paticular layer, enable if needed
    /*
    FlyViewInsetViewer {
        id:                     widgetLayerInsetViewer
        anchors.top:            parent.top
        anchors.bottom:         parent.bottom
        anchors.left:           parent.left
        anchors.right:          guidedValueSlider.visible ? guidedValueSlider.left : parent.right

        z:                      widgetLayer.z + 1

        insetsToView:           customOverlay.totalToolInsets
    }*/

    GuidedActionsController {
        id:                 guidedActionsController
        missionController:  _missionController
        actionList:         _guidedActionList
        guidedValueSlider:     _guidedValueSlider
    }

    /*GuidedActionConfirm {
        id:                         guidedActionConfirm
        anchors.margins:            _margins
        anchors.bottom:             parent.bottom
        anchors.horizontalCenter:   parent.horizontalCenter
        z:                          QGroundControl.zOrderTopMost
        guidedController:           _guidedController
        guidedValueSlider:             _guidedValueSlider
    }*/

    GuidedActionList {
        id:                         guidedActionList
        anchors.margins:            _margins
        anchors.bottom:             parent.bottom
        anchors.horizontalCenter:   parent.horizontalCenter
        z:                          QGroundControl.zOrderTopMost
        guidedController:           _guidedController
    }

    //-- Guided value slider (e.g. altitude)
    GuidedValueSlider {
        id:                 guidedValueSlider
        anchors.margins:    _toolsMargin
        anchors.right:      parent.right
        anchors.top:        parent.top
        anchors.bottom:     parent.bottom
        z:                  QGroundControl.zOrderTopMost
        radius:             ScreenTools.defaultFontPixelWidth / 2
        width:              ScreenTools.defaultFontPixelWidth * 10
        color:              qgcPal.window
        visible:            false
    }

    FlyViewMap {
        id:                     mapControl
        planMasterController:   _planController
        rightPanelWidth:        ScreenTools.defaultFontPixelHeight * 9
        pipMode:                !_mainWindowIsMap
        toolInsets:             customOverlay.totalToolInsets
        mapName:                "FlightDisplayView"
    }

    FlyViewVideo {
        id: videoControl
    }

    FlyViewFPVVideo {
        id: fpvVideoControl
        visible: !QGroundControl.settingsManager.videoSettings.disableFPVVideo.value &&
                 !QGroundControl.videoManager.fullScreen  &&
                 (fpvVideoControl.pipState.state === fpvVideoControl.pipState.pipState ? _pipOverlay._isExpanded : true)
    }

    FPVOverlay {
        id: _fpvOverlay
        // Tuleap bug #17446: bottom right, the FPV window covered the camera panel (SD card free space).
        // Show it top left instead, right of the tool strip and below the map scale, with a margin, where
        // no other fly view panel is. widgetLayer sits at (0, 0) of this view, so its insets match.
        x: widgetLayer.totalToolInsets.leftEdgeTopInset + (_toolsMargin * 2)
        y: widgetLayer.totalToolInsets.topEdgeCenterInset + (_toolsMargin * 2)
        z: _pipItemZorder + 1
        pipOverlay: _pipOverlay
        item1: fpvVideoControl
        item2: QGroundControl.videoManager.hasVideo ? videoControl : null
        show: true //mapControl.isFlyView
    }

    PipView {
        id:                     _pipOverlay
        anchors.left:           parent.left
        anchors.bottom:         parent.bottom
        anchors.margins:        _toolsMargin
        item1IsFullSettingsKey: "MainFlyWindowIsMap"
        item1:                  mapControl
        //item2:                  QGroundControl.videoManager.hasVideo ? videoControl : null
        z:                      _pipItemZorder
        show:                   !QGroundControl.videoManager.fullScreen &&
                                    (videoControl.pipState.state === videoControl.pipState.pipState ||
                                     mapControl.pipState.state === mapControl.pipState.pipState ||
                                     fpvVideoControl.pipState.state === fpvVideoControl.pipState.pipState)
        Component.onCompleted: {
            item2 = (QGroundControl.videoManager.hasVideo ? videoControl :
                                                            (!QGroundControl.settingsManager.videoSettings.disableFPVVideo.value ? fpvVideoControl : null))
        }
        Connections {
            target: QGroundControl.videoManager
            function onHasVideoChanged() {
                if(QGroundControl.videoManager.hasVideo) {
                    if(_pipOverlay.item2 === fpvVideoControl) {
                        fpvVideoControl.pipState.state = fpvVideoControl.pipState.fpvState
                    }
                    _pipOverlay.item2 = videoControl
                } else {
                    if(_pipOverlay.item2 === videoControl) {
                        _pipOverlay.item2 = (!QGroundControl.settingsManager.videoSettings.disableFPVVideo.value ? fpvVideoControl : null)
                    }
                }
            }
        }
        Connections {
            target: QGroundControl.settingsManager.videoSettings.disableFPVVideo
            function onValueChanged(value) {
                if(value && _pipOverlay.item2 === fpvVideoControl) {
                    _pipOverlay.item2 = (QGroundControl.videoManager.hasVideo ? videoControl : null)
                }
            }
        }
    }

    Rectangle {
        id: tetherCriticalBanner
        readonly property var station: QGroundControl.corePlugin.elistairStationManager
        readonly property real leftInset: Math.min(parent.width, ScreenTools.defaultFontPixelWidth * 9 + _toolsMargin)
        readonly property real rightInset: tetherPanelContainer.visible ? tetherPanelContainer.width + 2 * _toolsMargin : _toolsMargin
        readonly property real availableWidth: Math.max(0, parent.width - leftInset - rightInset)
        visible: station && station.noPower
        anchors.top: parent.top
        anchors.topMargin: _toolsMargin
        x: leftInset + Math.max(0, (availableWidth - width) / 2)
        width: Math.min(availableWidth, ScreenTools.defaultFontPixelWidth * 70)
        height: tetherCriticalMessage.implicitHeight + 24
        color: "#d9b300"
        radius: 8
        z: QGroundControl.zOrderTopMost
        QGCLabel {
            id: tetherCriticalMessage
            anchors.fill: parent; anchors.margins: 12
            text: qsTr("Tether power lost in flight - drone on onboard battery.") + (parent.station.noPowerFailsafe === 1 ? "" : qsTr(" Landing recommended. Select an action in the Tether panel."))
            color: "black"; wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter
        }
        MouseArea { anchors.fill: parent; onClicked: mainWindow.tetherPanelVisible = true }
    }
    Rectangle {
        id: tetherPanelContainer
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: _toolsMargin
        width: ScreenTools.defaultFontPixelWidth * 31
        height: Math.min(parent.height - ScreenTools.defaultFontPixelHeight * 2,
                         ScreenTools.defaultFontPixelHeight * 38)
        color: "#1f2328"
        opacity: 1.0
        layer.enabled: true
        radius: ScreenTools.defaultFontPixelWidth * 0.7
        border.color: "#38414b"
        border.width: 1
        z: QGroundControl.zOrderTopMost
        visible: mainWindow.tetherPanelVisible
        clip: true

        // Consume clicks on the panel background so they cannot reach the map.
        // The loaded panel is above this area and keeps its normal controls.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Loader {
            anchors.fill: parent
            active: tetherPanelContainer.visible
            source: "qrc:/qml/ElistairStationPanel.qml"
        }
    }

    // QGCPipOverlay {
    //     id:                     _pipOverlay
    //     anchors.left:           parent.left
    //     anchors.bottom:         parent.bottom
    //     anchors.margins:        _toolsMargin
    //     item1IsFullSettingsKey: "MainFlyWindowIsMap"
    //     item1:                  mapControl
    //     item2:                  QGroundControl.videoManager.hasVideo ? videoControl : null
    //     fullZOrder:             _fullItemZorder
    //     pipZOrder:              _pipItemZorder
    //     show:                   !QGroundControl.videoManager.fullScreen &&
    //                                 (videoControl.pipState.state === videoControl.pipState.pipState || mapControl.pipState.state === mapControl.pipState.pipState)
    // }

    // Loader {
    //     anchors.fill: parent
    //     z: _fullItemZorder + 2
    //     visible: !_mainWindowIsMap
    //     source: "qrc:/qml/CodevCameraVisual.qml"
    // }
}
