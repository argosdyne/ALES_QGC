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
import QGroundControl.Controls      1.0
import QGroundControl.Controllers   1.0
import QGroundControl.Controls      1.0
import QGroundControl.FactSystem    1.0
import QGroundControl.FlightDisplay 1.0
import QGroundControl.FlightMap     1.0
import QGroundControl.Palette       1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Vehicle       1.0

// This is the ui overlay layer for the widgets/tools for Fly View
Item {
    id: _root

    property var    parentToolInsets
    property var    totalToolInsets:        _totalToolInsets
    property var    mapControl

    property bool   _mainWindowIsMap:       mapControl.pipState.state === mapControl.pipState.fullState
    property var    _activeVehicle:         QGroundControl.multiVehicleManager.activeVehicle
    property var    _planMasterController:  globals.planMasterControllerFlyView
    property var    _missionController:     _planMasterController.missionController
    property var    _geoFenceController:    _planMasterController.geoFenceController
    property var    _rallyPointController:  _planMasterController.rallyPointController
    property var    _guidedController:      globals.guidedControllerFlyView
    property real   _margins:               ScreenTools.defaultFontPixelWidth / 2
    property real   _toolsMargin:           ScreenTools.defaultFontPixelWidth * 0.75
    property rect   _centerViewport:        Qt.rect(0, 0, width, height)
    property real   _rightPanelWidth:       ScreenTools.defaultFontPixelWidth * 30
    property alias  _gripperMenu:           gripperOptions

    QGCToolInsets {
        id:                     _totalToolInsets
        leftEdgeTopInset:       toolStrip.leftEdgeTopInset
        leftEdgeCenterInset:    parentToolInsets.leftEdgeCenterInset
        leftEdgeBottomInset:    virtualJoystickMultiTouch.visible ? virtualJoystickMultiTouch.leftEdgeBottomInset : parentToolInsets.leftEdgeBottomInset
        rightEdgeTopInset:      Math.max(instrumentPanel.rightEdgeTopInset, gotoProgressPanel.rightEdgeInset)
        rightEdgeCenterInset:   Math.max(telemetryPanel.rightEdgeCenterInset, photoVideoControl.rightEdgeCenterInset, gotoProgressPanel.rightEdgeInset)
        rightEdgeBottomInset:   virtualJoystickMultiTouch.visible ? virtualJoystickMultiTouch.rightEdgeBottomInset : parentToolInsets.rightEdgeBottomInset
        topEdgeLeftInset:       toolStrip.topEdgeLeftInset
        topEdgeCenterInset:     mapScale.topEdgeCenterInset
        topEdgeRightInset:      instrumentPanel.topEdgeRightInset
        bottomEdgeLeftInset:    virtualJoystickMultiTouch.visible ? virtualJoystickMultiTouch.bottomEdgeLeftInset : parentToolInsets.bottomEdgeLeftInset
        bottomEdgeCenterInset:  telemetryPanel.bottomEdgeCenterInset
        bottomEdgeRightInset:   virtualJoystickMultiTouch.visible ? virtualJoystickMultiTouch.bottomEdgeRightInset : parentToolInsets.bottomEdgeRightInset
    }

    Rectangle {
        id: gotoRejectionToast
        anchors.top: parent.top
        border.color: "#9e8100"
        border.width: 1
        anchors.topMargin: ScreenTools.defaultFontPixelHeight * 0.75
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width * 0.70, ScreenTools.defaultFontPixelWidth * 48)
        height: Math.max(ScreenTools.defaultFontPixelHeight * 2.4,
                         rejectionContent.implicitHeight + ScreenTools.defaultFontPixelHeight)
        visible: mapControl.gotoRejectionMessage.length > 0
        color: "#d9b400"
        radius: ScreenTools.defaultFontPixelWidth / 2
        z: QGroundControl.zOrderWidgets + 2

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.top
            width: gotoBadge.implicitWidth + ScreenTools.defaultFontPixelWidth
            height: gotoBadge.implicitHeight
            color: parent.color
            radius: ScreenTools.defaultFontPixelWidth / 4
            QGCLabel {
                id: gotoBadge
                anchors.centerIn: parent
                text: qsTr("GoTo")
                color: "black"
                // font.pointSize: ScreenTools.smallFontPointSize
            }
        }

        ColumnLayout {
            id: rejectionContent
            anchors.fill: parent
            anchors.margins: ScreenTools.defaultFontPixelWidth
            spacing: ScreenTools.defaultFontPixelHeight / 6

            readonly property int _reasonCount: mapControl.gotoRejectionBlocks ? mapControl.gotoRejectionBlocks.length : 0
            // Link lost or GoTo command failed after sending: a notice, without "GoTo rejected".
            readonly property bool _notice: _reasonCount === 1 && mapControl.gotoNoticeCode(mapControl.gotoRejectionBlocks[0].code)

            // One reason: reason line + guidance line, as in the G-03 design.
            // Several: a heading, then every reason with its own guidance (Tuleap bug #36984).
            QGCLabel {
                Layout.fillWidth: true
                text: rejectionContent._reasonCount > 1 ?
                          qsTr("GoTo rejected: %1 reasons").arg(rejectionContent._reasonCount) :
                          rejectionContent._notice ? mapControl.gotoRejectionMessage :
                          qsTr("GoTo rejected: %1").arg(mapControl.gotoRejectionMessage)
                font.bold: rejectionContent._reasonCount > 1 || rejectionContent._notice
                color: "black"
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
            }
            QGCLabel {
                Layout.fillWidth: true
                visible: rejectionContent._reasonCount <= 1 && mapControl.gotoRejectionGuidance.length > 0
                text: mapControl.gotoRejectionGuidance
                color: "black"
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
            }
            Repeater {
                model: rejectionContent._reasonCount > 1 ? mapControl.gotoRejectionBlocks : []

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    QGCLabel {
                        Layout.fillWidth: true
                        text: "• " + modelData.reason
                        color: "black"
                        wrapMode: Text.WordWrap
                    }
                    QGCLabel {
                        Layout.fillWidth: true
                        Layout.leftMargin: ScreenTools.defaultFontPixelWidth * 1.5
                        visible: modelData.guidance.length > 0
                        text: "→ " + modelData.guidance
                        color: "black"
                        wrapMode: Text.WordWrap
                        font.pointSize: ScreenTools.smallFontPointSize
                    }
                }
            }
        }
        MouseArea {
            anchors.fill: parent
            onClicked: mapControl.dismissGotoRejection()
        }
    }

    FlyViewMissionCompleteDialog {
        missionController:      _missionController
        geoFenceController:     _geoFenceController
        rallyPointController:   _rallyPointController
    }

    Row {
        id:                 multiVehiclePanelSelector
        anchors.margins:    _toolsMargin
        anchors.top:        parent.top
        anchors.right:      parent.right
        width:              _rightPanelWidth
        spacing:            ScreenTools.defaultFontPixelWidth
        visible:            QGroundControl.multiVehicleManager.vehicles.count > 1 && QGroundControl.corePlugin.options.flyView.showMultiVehicleList

        property bool showSingleVehiclePanel:  !visible || singleVehicleRadio.checked

        QGCMapPalette { id: mapPal; lightColors: true }

        QGCRadioButton {
            id:             singleVehicleRadio
            text:           qsTr("Single")
            checked:        true
            textColor:      mapPal.text
        }

        QGCRadioButton {
            text:           qsTr("Multi-Vehicle")
            textColor:      mapPal.text
        }
    }

    MultiVehicleList {
        anchors.margins:    _toolsMargin
        anchors.top:        multiVehiclePanelSelector.bottom
        anchors.right:      parent.right
        width:              _rightPanelWidth
        height:             parent.height - y - _toolsMargin
        visible:            !multiVehiclePanelSelector.showSingleVehiclePanel
    }

    Item {
        id: c2LinkWarningBanner
        anchors.top:            parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        //anchors.topMargin:      _toolsMargin
        anchors.topMargin:      ScreenTools.defaultFontPixelHeight * 2.0 // pushed down below camera LRF readout
        z:                      QGroundControl.zOrderTopMost
        visible:                false//_activeVehicle && (_activeVehicle.linkQualityWarning || _activeVehicle.linkQualityCritical)

        property bool _blinkOn: true

        Timer {
            interval:   350
            repeat:     true
            running:    c2LinkWarningBanner.visible
            onTriggered: c2LinkWarningBanner._blinkOn = !c2LinkWarningBanner._blinkOn
        }

        Rectangle {
            radius:         ScreenTools.defaultFontPixelHeight * 0.4
            color:          _activeVehicle && _activeVehicle.linkQualityCritical ? "#ff2b2b" : "#ffb300"
            opacity:        c2LinkWarningBanner._blinkOn ? 0.9 : 0.2
            border.color:   "black"
            border.width:   1
            anchors.fill:   bannerLabel
            anchors.margins: -ScreenTools.defaultFontPixelWidth * 0.6
        }

        QGCLabel {
            id:                 bannerLabel
            text:               _activeVehicle && _activeVehicle.linkQualityCritical ? qsTr("C2 LINK CRITICAL") : qsTr("C2 LINK WARNING")
            font.pointSize:     ScreenTools.largeFontPointSize
            color:              "white"
            anchors.horizontalCenter: parent.horizontalCenter
        }
    }


    // GuidedActionConfirm {
    //     anchors.margins:            _toolsMargin
    //     anchors.top:                parent.top
    //     anchors.horizontalCenter:   parent.horizontalCenter
    //     z:                          QGroundControl.zOrderTopMost
    //     guidedController:           _guidedController
    //     guidedValueSlider:          _guidedValueSlider
    // }

    FlyViewInstrumentPanel {
        id:                         instrumentPanel
        anchors.margins:            _toolsMargin
        anchors.top:                multiVehiclePanelSelector.visible ? multiVehiclePanelSelector.bottom : parent.top
        anchors.right:              gotoProgressPanel.visible ? gotoProgressPanel.left : parent.right
        width:                      _rightPanelWidth
        spacing:                    _toolsMargin
        visible:                    !mainWindow.tetherPanelVisible && !mainWindow.lidarPanelShown && QGroundControl.corePlugin.options.flyView.showInstrumentPanel && multiVehiclePanelSelector.showSingleVehiclePanel
        availableHeight:            parent.height - y - _toolsMargin

        property real rightEdgeTopInset: visible ? parent.width - x : 0
        property real topEdgeRightInset: visible ? y + height : 0
    }

    PhotoVideoControl {
        id:                     photoVideoControl
        anchors.margins:        _toolsMargin
        anchors.right:          parent.right
        width:                  _rightPanelWidth
        displayAllowed:         !mainWindow.tetherPanelVisible && !mainWindow.lidarPanelShown

        gotoEditorVisible:      gotoTargetEditor.visible || gotoProgressPanel.visible || mapControl.gotoConfirmationPending



        property real rightEdgeCenterInset: visible ? parent.width - x : 0

        state:                  _verticalCenter ? "verticalCenter" : "topAnchor"
        states: [
            State {
                name: "verticalCenter"
                AnchorChanges {
                    target:                 photoVideoControl
                    anchors.top:            undefined
                    anchors.verticalCenter: _root.verticalCenter
                }
            },
            State {
                name: "topAnchor"
                AnchorChanges {
                    target:                 photoVideoControl
                    anchors.verticalCenter: undefined
                    anchors.top:            instrumentPanel.bottom
                }
            }
        ]

        property bool _verticalCenter: !QGroundControl.corePlugin.options.flyView.showInstrumentPanel ||
                                       !QGroundControl.settingsManager.flyViewSettings.alternateInstrumentPanel.rawValue
    }

    //-- Audio Control
    AudioControl {
        anchors.margins: _toolsMargin
        anchors.right: gotoProgressPanel.visible ? gotoProgressPanel.left : parent.right
        width: _rightPanelWidth
        anchors.top: parent.top
        visible: QGroundControl.settingsManager.flyViewSettings.enableAudioController.value &&
                 !QGroundControl.videoManager.fullScreen
    }

    //-- Optical Flow Control
    OpticalFlowControl {
        id: opticalFlowControl
        anchors.margins: _toolsMargin
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        visible: _mainWindowIsMap && QGroundControl.settingsManager.flyViewSettings.enableOpticalFlowController.value
    }

    TelemetryValuesBar {
        id:                 telemetryPanel
        x:                  recalcXPosition()
        anchors.margins:    _toolsMargin

        property real bottomEdgeCenterInset: 0
        property real rightEdgeCenterInset: 0

        // States for custom layout support
        states: [
            State {
                name: "bottom"
                when: telemetryPanel.bottomMode

                AnchorChanges {
                    target: telemetryPanel
                    anchors.top: undefined
                    anchors.bottom: parent.bottom
                    anchors.right: undefined
                    anchors.verticalCenter: undefined
                }

                PropertyChanges {
                    target: telemetryPanel
                    x: recalcXPosition()
                    bottomEdgeCenterInset: visible ? parent.height-y : 0
                    rightEdgeCenterInset: 0
                }
            },

            State {
                name: "right-video"
                when: !telemetryPanel.bottomMode && photoVideoControl.visible

                AnchorChanges {
                    target: telemetryPanel
                    anchors.top: photoVideoControl.bottom
                    anchors.bottom: undefined
                    anchors.right: parent.right
                    anchors.verticalCenter: undefined
                }
                PropertyChanges {
                    target: telemetryPanel
                    bottomEdgeCenterInset: 0
                    rightEdgeCenterInset: visible ? parent.width - x : 0
                }
            },

            State {
                name: "right-novideo"
                when: !telemetryPanel.bottomMode && !photoVideoControl.visible

                AnchorChanges {
                    target: telemetryPanel
                    anchors.top: undefined
                    anchors.bottom: undefined
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                }
                PropertyChanges {
                    target: telemetryPanel
                    bottomEdgeCenterInset: 0
                    rightEdgeCenterInset: visible ? parent.width - x : 0
                }
            }
        ]

        function recalcXPosition() {
            // First try centered
            var halfRootWidth   = _root.width / 2
            var halfPanelWidth  = telemetryPanel.width / 2
            var leftX           = (halfRootWidth - halfPanelWidth) - _toolsMargin
            var rightX          = (halfRootWidth + halfPanelWidth) + _toolsMargin
            if (leftX >= parentToolInsets.leftEdgeBottomInset || rightX <= parentToolInsets.rightEdgeBottomInset ) {
                // It will fit in the horizontalCenter
                return halfRootWidth - halfPanelWidth
            } else {
                // Anchor to left edge
                return parentToolInsets.leftEdgeBottomInset + _toolsMargin
            }
        }
    }

    //-- Virtual Joystick
    Loader {
        id:                         virtualJoystickMultiTouch
        z:                          QGroundControl.zOrderTopMost + 1
        width:                      parent.width  - (_pipOverlay.width / 2)
        height:                     Math.min(parent.height * 0.25, ScreenTools.defaultFontPixelWidth * 16)
        visible:                    _virtualJoystickEnabled && !QGroundControl.videoManager.fullScreen && !(_activeVehicle ? _activeVehicle.usingHighLatencyLink : false)
        anchors.bottom:             parent.bottom
        anchors.bottomMargin:       parentToolInsets.leftEdgeBottomInset + ScreenTools.defaultFontPixelHeight * 2
        anchors.horizontalCenter:   parent.horizontalCenter
        source:                     "qrc:/qml/VirtualJoystick.qml"
        active:                     _virtualJoystickEnabled && !(_activeVehicle ? _activeVehicle.usingHighLatencyLink : false)

        property bool autoCenterThrottle: QGroundControl.settingsManager.appSettings.virtualJoystickAutoCenterThrottle.rawValue

        property bool _virtualJoystickEnabled: QGroundControl.settingsManager.appSettings.virtualJoystick.rawValue

        property real bottomEdgeLeftInset: parent.height-y
        property real bottomEdgeRightInset: parent.height-y

        // Width is difficult to access directly hence this hack which may not work in all circumstances
        property real leftEdgeBottomInset: visible ? bottomEdgeLeftInset + width/18 - ScreenTools.defaultFontPixelHeight*2 : 0
        property real rightEdgeBottomInset: visible ? bottomEdgeRightInset + width/18 - ScreenTools.defaultFontPixelHeight*2 : 0
    }

    FlyViewToolStrip {
        id:                     toolStrip
        anchors.leftMargin:     _toolsMargin + parentToolInsets.leftEdgeCenterInset
        anchors.topMargin:      _toolsMargin + parentToolInsets.topEdgeLeftInset
        anchors.left:           parent.left
        anchors.top:            parent.top
        // Kept above the G-01b dimming overlay so Pause, RTL and Land stay usable
        // while the Go to coordinates window is open in flight.
        z:                      QGroundControl.zOrderWidgets + (gotoCoordinatesOverlay.visible ? 2 : 0)
        maxHeight:              parent.height - y - parentToolInsets.bottomEdgeLeftInset - _toolsMargin
        visible:                _mainWindowIsMap //!QGroundControl.videoManager.fullScreen

        onDisplayPreFlightChecklist: preFlightChecklistPopup.createObject(mainWindow).open()


        property real topEdgeLeftInset: visible ? y + height : 0
        property real leftEdgeTopInset: visible ? x + width : 0
    }

    // G-01b is a modal coordinate-entry dialog: the map stays visible but
    // inactive and dimmed, while GoTo target/route preview remains hidden.
    Rectangle {
        id: gotoCoordinatesOverlay
        anchors.fill: parent
        visible: _mainWindowIsMap && mapControl.gotoSelectionEnabled && mapControl.gotoCoordinatesEntry && mapControl.gotoTargetEditorVisible
        color: "#80000000"
        z: QGroundControl.zOrderWidgets

        MouseArea {
            anchors.fill: parent
        }
    }

    Loader {
        id: gotoTargetEditor
        active: _mainWindowIsMap && mapControl.gotoSelectionEnabled && mapControl.gotoTargetEditorVisible
        visible: active
        source: "qrc:/qml/GoToTargetEditor.qml"
        // G-01b is a compact centred map dialog placed below the flight toolbar.
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.20
        // Match the compact GoTo-coordinate dialog: 40 character-widths is
        // about 330 px at the desktop scale used by Fly View.
        width: Math.min(parent.width - _toolsMargin * 2,
                        ScreenTools.defaultFontPixelWidth * 40)
        height: Math.min(parent.height - _toolsMargin * 2, item ? item.implicitHeight : 0)
        readonly property real rightEdgeInset: 0
        z: QGroundControl.zOrderWidgets + 1
        onLoaded: {
            item.mapControl = mapControl
            item.vehicle = Qt.binding(function() { return _activeVehicle })
            item.altitudeMode = Qt.binding(function() { return Number(QGroundControl.settingsManager.flyViewSettings.gotoAltitudeReference.rawValue) })
            item.initializeAltitude()
        }
    }

    Loader {
        id: gotoAltitudeSlider
        active: _mainWindowIsMap && mapControl.gotoConfirmationPending
        visible: active
        source: "qrc:/qml/GoToAltitudeSlider.qml"
        anchors.right: parent.right
        anchors.rightMargin: _toolsMargin
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: ScreenTools.defaultFontPixelWidth * 10
        z: QGroundControl.zOrderWidgets + 1
        onLoaded: {
            item.mapControl = mapControl
            item.actionData = Qt.binding(function() {
                return globals.guidedControllerFlyView && globals.guidedControllerFlyView.confirmDialog ?
                            globals.guidedControllerFlyView.confirmDialog.actionData : null
            })
        }
    }

    Loader {
        id: gotoProgressPanel
        active: _mainWindowIsMap && mapControl.gotoProgressActive && !mapControl.gotoSelectionEnabled
        visible: active
        source: "qrc:/qml/GoToProgressPanel.qml"
        anchors.right: parent.right
        anchors.rightMargin: _toolsMargin
        y: multiVehiclePanelSelector.visible ?
               multiVehiclePanelSelector.y + multiVehiclePanelSelector.height + _toolsMargin : _toolsMargin
        width: Math.min(parent.width / 3, ScreenTools.defaultFontPixelWidth * 30)
        readonly property real _availableBottom: {
            var bottom = parent.height - Math.max(parentToolInsets.bottomEdgeRightInset,
                                                  telemetryPanel.bottomEdgeCenterInset) - _toolsMargin
            if (telemetryPanel.visible && !telemetryPanel.bottomMode) {
                bottom = Math.min(bottom, telemetryPanel.y - _toolsMargin)
            }
            if (opticalFlowControl.visible) {
                bottom = Math.min(bottom, opticalFlowControl.y - _toolsMargin)
            }
            return bottom
        }
        height: Math.max(0, Math.min(item ? item.implicitHeight : 0,
                                   _availableBottom - y))
        readonly property real rightEdgeInset: visible ? width + _toolsMargin : 0
        z: QGroundControl.zOrderWidgets + 1
        onLoaded: {
            item.mapControl = mapControl
            item.vehicle = Qt.binding(function() { return _activeVehicle })
            item.altitudeMode = Qt.binding(function() { return mapControl.gotoProgressAltitudeMode })
        }
    }

    GripperMenu {
        id: gripperOptions
    }

    VehicleWarnings {
        anchors.centerIn:   parent
        z:                  QGroundControl.zOrderTopMost
    }

    MapScale {
        id:                 mapScale
        anchors.margins:    _toolsMargin
        anchors.left:       toolStrip.right
        anchors.top:        parent.top
        mapControl:         _mapControl
        buttonsOnLeft:      true
        visible:            !ScreenTools.isTinyScreen && QGroundControl.corePlugin.options.flyView.showMapScale && mapControl.pipState.state === mapControl.pipState.fullState

        property real topEdgeCenterInset: visible ? y + height : 0
    }

    Component {
        id: preFlightChecklistPopup
        FlyViewPreFlightChecklistPopup {
        }
    }
}
