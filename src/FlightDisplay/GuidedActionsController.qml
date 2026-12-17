/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick                  2.3
import QtQuick.Controls         1.2
import QtQuick.Controls.Styles  1.4
import QtQuick.Dialogs          1.2
import QtLocation               5.3
import QtPositioning            5.3
import QtQuick.Layouts          1.2

import QGroundControl                           1.0
import QGroundControl.ScreenTools               1.0
import QGroundControl.Controls                  1.0
import QGroundControl.Palette                   1.0
import QGroundControl.Vehicle                   1.0
import QGroundControl.FlightMap                 1.0

/// This provides the smarts behind the guided mode commands, minus the user interface. This way you can change UI
/// without affecting the underlying functionality.
Item {
    id: _root

    property var missionController
    property var confirmDialog
    property var actionList
    property var guidedValueSlider
    property var orbitMapCircle

    readonly property string emergencyStopTitle:            qsTr("EMERGENCY STOP")
    readonly property string armTitle:                      qsTr("Arm")
    readonly property string forceArmTitle:                 qsTr("Force Arm")
    readonly property string disarmTitle:                   qsTr("Disarm")
    readonly property string rtlTitle:                      qsTr("Return")
    readonly property string takeoffTitle:                  qsTr("Takeoff")
    readonly property string gripperTitle:                  qsTr("Gripper Function")
    readonly property string landTitle:                     qsTr("Land")
    readonly property string startMissionTitle:             qsTr("Start Mission")
    readonly property string mvStartMissionTitle:           qsTr("Start Mission (MV)")
    readonly property string continueMissionTitle:          qsTr("Continue Mission")
    readonly property string resumeMissionUploadFailTitle:  qsTr("Resume FAILED")
    readonly property string pauseTitle:                    qsTr("Pause")
    readonly property string continueGoToTitle:             qsTr("Continue GoTo")
    readonly property string mvPauseTitle:                  qsTr("Pause (MV)")
    readonly property string changeAltTitle:                qsTr("Change Altitude")
    readonly property string changeCruiseSpeedTitle:        qsTr("Change Max Ground Speed")
    readonly property string changeAirspeedTitle:           qsTr("Change Airspeed")
    readonly property string orbitTitle:                    qsTr("Orbit")
    readonly property string landAbortTitle:                qsTr("Land Abort")
    readonly property string setWaypointTitle:              qsTr("Set Waypoint")
    readonly property string gotoTitle:                     qsTr("Go To Location")
    readonly property string vtolTransitionTitle:           qsTr("VTOL Transition")
    readonly property string roiTitle:                      qsTr("ROI")
    readonly property string setHomeTitle:                  qsTr("Set Home")
    readonly property string actionListTitle:               qsTr("Action")

    readonly property string armMessage:                        qsTr("Arm the vehicle.")
    readonly property string forceArmMessage:                   qsTr("WARNING: This will force arming of the vehicle bypassing any safety checks.")
    readonly property string disarmMessage:                     qsTr("Disarm the vehicle")
    readonly property string emergencyStopMessage:              qsTr("WARNING: THIS WILL STOP ALL MOTORS. IF VEHICLE IS CURRENTLY IN THE AIR IT WILL CRASH.")
    readonly property string takeoffMessage:                    qsTr("Takeoff from ground and hold position.")
    readonly property string gripperMessage:                       qsTr("Grab or Release the cargo")
    readonly property string startMissionMessage:               qsTr("Takeoff from ground and start the current mission.")
    readonly property string continueMissionMessage:            qsTr("Continue the mission from the current waypoint.")
    readonly property string resumeMissionUploadFailMessage:    qsTr("Upload of resume mission failed. Confirm to retry upload")
    readonly property string landMessage:                       qsTr("Land the vehicle at the current position.")
    readonly property string rtlMessage:                        qsTr("Return to the launch position of the vehicle.")
    readonly property string changeAltMessage:                  qsTr("Change the altitude of the vehicle up or down.")
    readonly property string changeCruiseSpeedMessage:          qsTr("Change the maximum horizontal cruise speed.")
    readonly property string changeAirspeedMessage:             qsTr("Change the equivalent airspeed setpoint")
    readonly property string gotoMessage:                       qsTr("Move the vehicle to the specified location.")
             property string setWaypointMessage:                qsTr("Adjust current waypoint to %1.").arg(_actionData)
    readonly property string orbitMessage:                      qsTr("Orbit the vehicle around the specified location.")
    readonly property string landAbortMessage:                  qsTr("Abort the landing sequence.")
    readonly property string pauseMessage:                      qsTr("Pause the vehicle at it's current position, adjusting altitude up or down as needed.")
    readonly property string continueGoToMessage:               qsTr("Continue GoTo from current waypoint.")
    readonly property string mvPauseMessage:                    qsTr("Pause all vehicles at their current position.")
    readonly property string vtolTransitionFwdMessage:          qsTr("Transition VTOL to fixed wing flight.")
    readonly property string vtolTransitionMRMessage:           qsTr("Transition VTOL to multi-rotor flight.")
    readonly property string roiMessage:                        qsTr("Make the specified location a Region Of Interest.")
    readonly property string setHomeMessage:                    qsTr("Set vehicle home as the specified location. This will affect Return to Home position")

    readonly property int actionRTL:                        1
    readonly property int actionLand:                       2
    readonly property int actionTakeoff:                    3
    readonly property int actionArm:                        4
    readonly property int actionDisarm:                     5
    readonly property int actionEmergencyStop:              6
    readonly property int actionChangeAlt:                  7
    readonly property int actionGoto:                       8
    readonly property int actionSetWaypoint:                9
    readonly property int actionOrbit:                      10
    readonly property int actionLandAbort:                  11
    readonly property int actionStartMission:               12
    readonly property int actionContinueMission:            13
    readonly property int actionResumeMission:              14
    readonly property int _actionUnused:                    15
    readonly property int actionResumeMissionUploadFail:    16
    readonly property int actionPause:                      17
    readonly property int actionMVPause:                    18
    readonly property int actionMVStartMission:             19
    readonly property int actionVtolTransitionToFwdFlight:  20
    readonly property int actionVtolTransitionToMRFlight:   21
    readonly property int actionROI:                        22
    readonly property int actionActionList:                 23
    readonly property int actionForceArm:                   24
    readonly property int actionChangeSpeed:                25
    readonly property int actionGripper:                    26
    readonly property int actionSetHome:                    27
    // Deliberately not exposed in the Action menu or joystick assignments.
    readonly property int actionTetherPowerOff:             28
    readonly property int actionTetherLand:                 29
    readonly property int actionTetherRTL:                  30
    property var tetherStation: QGroundControl.corePlugin.elistairStationManager
    readonly property var tetherBattery: _activeVehicle && _activeVehicle.batteries.count > 0 ? _activeVehicle.batteries.get(0) : null

    function tetherPowerOffMessage() {
        var fresh = _activeVehicle && !_activeVehicle.vehicleLinkManager.communicationLost
        var percent = fresh && tetherBattery ? Number(tetherBattery.percentRemaining.rawValue) : NaN
        var seconds = fresh && tetherBattery ? Number(tetherBattery.timeRemaining.rawValue) : NaN
        var level = isFinite(percent) && percent >= 0 && percent <= 100 ? Math.round(percent) + " %" : qsTr("battery level unavailable")
        var remaining = isFinite(seconds) && seconds > 0 ? qsTr("about %1 min").arg(Math.max(1, Math.round(seconds / 60))) : qsTr("remaining time unavailable")
        return qsTr("Tether power OFF: the drone will fly on its onboard battery only (%1, %2).").arg(level).arg(remaining)
    }
    Connections {
        target: _root.tetherStation
        onPowerOffConfirmationRequested: _root.confirmAction(_root.actionTetherPowerOff, _root.tetherStation.powerOffRequestId)
        onNoPowerActionRequested: _root.confirmAction(rtl ? _root.actionTetherRTL : _root.actionTetherLand, incident)
        onControlChanged: {
            if (!_root.tetherStation.powerOffPending && _root._deferredAutomaticActions.length)
                Qt.callLater(_root.showDeferredAutomaticConfirmation)
        }
    }
    function cancelTetherPowerOff() {
        if (tetherStation) tetherStation.cancelPowerOff()
    }
    readonly property int actionContinueGoTo:               31
    // YS-04 in-flight LiDAR Stop, opened from the LiDAR panel. Not in the Action menu or joystick assignments.
    readonly property int actionLidarStop:                  32
    // GoTo: a toolbar flight mode change during a running GoTo goes through the confirm slider.
    readonly property int actionGotoFlightMode:             33
    readonly property string gotoFlightModeTitle:           qsTr("Change Flight Mode")
    readonly property string gotoFlightModeMessage:         qsTr("Change flight mode to %1 during GoTo?")
    readonly property var lidarAcquisition:                 mainWindow.lidarAcquisition

    // The map owns the target and progress state. This reference only connects that state to
    // the existing guided-action confirmation flow used by the left tool strip.
    property var gotoProgressMap
    readonly property bool gotoProgressActive:  gotoProgressMap && gotoProgressMap.gotoProgressActive
    readonly property bool gotoPaused:          gotoProgressActive && gotoProgressMap.gotoProgressPaused

    property var    _activeVehicle:             QGroundControl.multiVehicleManager.activeVehicle
    property bool   _communicationLost:         _activeVehicle && _activeVehicle.vehicleLinkManager.communicationLost
    property bool   _useChecklist:              QGroundControl.settingsManager.appSettings.useChecklist.rawValue && QGroundControl.corePlugin.options.preFlightChecklistUrl.toString().length
    property bool   _enforceChecklist:          _useChecklist && QGroundControl.settingsManager.appSettings.enforceChecklist.rawValue
    property bool   _checklistPassed:           _activeVehicle ? (_useChecklist ? (_enforceChecklist ? _activeVehicle.checkListState === Vehicle.CheckListPassed : true) : true) : true
    property bool   _canArm:                    _activeVehicle ? (_checklistPassed && (!_activeVehicle.healthAndArmingCheckReport.supported || _activeVehicle.healthAndArmingCheckReport.canArm)) : false
    property bool   _canTakeoff:                _activeVehicle ? (_checklistPassed && (!_activeVehicle.healthAndArmingCheckReport.supported || _activeVehicle.healthAndArmingCheckReport.canTakeoff)) : false
    property bool   _canStartMission:           _activeVehicle ? (_checklistPassed && (!_activeVehicle.healthAndArmingCheckReport.supported || _activeVehicle.healthAndArmingCheckReport.canStartMission)) : false
    property bool   _initialConnectComplete:    _activeVehicle ? _activeVehicle.initialConnectComplete : false

    property bool showEmergenyStop:     _guidedActionsEnabled && !_hideEmergenyStop && _vehicleArmed && _vehicleFlying
    property bool showArm:              _guidedActionsEnabled && !_vehicleArmed && _canArm
    property bool showForceArm:         _guidedActionsEnabled && !_vehicleArmed
    property bool showDisarm:           _guidedActionsEnabled && _vehicleArmed && !_vehicleFlying
    property bool showRTL:              _guidedActionsEnabled && _vehicleArmed && _activeVehicle.guidedModeSupported && _vehicleFlying && !_vehicleInRTLMode
    property bool showTakeoff:          _guidedActionsEnabled && _activeVehicle.takeoffVehicleSupported && !_vehicleFlying && _canTakeoff
    property bool showLand:             _guidedActionsEnabled && _activeVehicle.guidedModeSupported && _vehicleArmed && !_activeVehicle.fixedWing && !_vehicleInLandMode

    property bool _missionStartBlocked: _activeVehicle && _activeVehicle.missionResetMonitor ? _activeVehicle.missionResetMonitor.startFailureMode !== 0 : false
    property bool showStartMission:     _guidedActionsEnabled && _missionAvailable && _vehicleMissionConfirmed && !_missionSyncInProgress && !_missionActive && !_vehicleFlying && _canStartMission && !_missionStartBlocked
    property bool showContinueMission:  _guidedActionsEnabled && _missionAvailable && _vehicleMissionConfirmed && !_missionSyncInProgress && !_missionActive && _vehicleArmed && _vehicleFlying && (_currentMissionIndex < _missionItemCount - 1) && !gotoProgressActive
    property bool showPause:            _guidedActionsEnabled && _vehicleArmed && _activeVehicle.pauseVehicleSupported && _vehicleFlying &&
                                        !(gotoProgressActive ? gotoPaused : _vehiclePaused) && !_fixedWingOnApproach
    property bool showContinueGoTo:     gotoProgressActive && gotoPaused && _guidedActionsEnabled && !_communicationLost && _vehicleArmed && _vehicleFlying
    property bool showChangeAlt:        _guidedActionsEnabled && _vehicleFlying && _activeVehicle.guidedModeSupported && _vehicleArmed && !_missionActive
    property bool showChangeSpeed:      _guidedActionsEnabled && _vehicleFlying && _activeVehicle.guidedModeSupported && _vehicleArmed && !_missionActive && _speedLimitsAvailable
    property bool showOrbit:            _guidedActionsEnabled && _vehicleFlying && __orbitSupported && !_missionActive
    property bool showROI:              _guidedActionsEnabled && _vehicleFlying && __roiSupported && !_missionActive
    property bool showLandAbort:        _guidedActionsEnabled && _vehicleFlying && _fixedWingOnApproach
    property bool showGotoLocation:     _guidedActionsEnabled && !_communicationLost && _vehicleFlying
    property bool showSetHome:          _guidedActionsEnabled
    property bool showActionList:       _guidedActionsEnabled && (showStartMission || showResumeMission || showChangeAlt || showLandAbort || actionList.hasCustomActions)
    property bool showGripper:          _initialConnectComplete ? _activeVehicle.hasGripper : false
    property string changeSpeedTitle:   _fixedWing ? changeAirspeedTitle : changeCruiseSpeedTitle
    property string changeSpeedMessage: _fixedWing ? changeAirspeedMessage : changeCruiseSpeedMessage

    // Note: The '_missionItemCount - 2' is a hack to not trigger resume mission when a mission ends with an RTL item
    property bool showResumeMission:    _activeVehicle && !_vehicleArmed && _vehicleWasFlying && _missionAvailable && _vehicleMissionConfirmed && !_missionSyncInProgress && _resumeMissionIndex > 0 && (_resumeMissionIndex < _missionItemCount - 2)

    property bool guidedUIVisible:      confirmDialog.visible || actionList.visible

    property var    _corePlugin:            QGroundControl.corePlugin
    property var    _corePluginOptions:     QGroundControl.corePlugin.options
    property bool   _guidedActionsEnabled:  (!ScreenTools.isDebug && _corePluginOptions.guidedActionsRequireRCRSSI && _activeVehicle) ? _rcRSSIAvailable : _activeVehicle
    property string _flightMode:            _activeVehicle ? _activeVehicle.flightMode : ""
    property bool   _missionAvailable:      missionController.containsItems
    property bool   _vehicleMissionConfirmed: missionController.vehicleMissionConfirmed
    property bool   _missionSyncInProgress: missionController.syncInProgress
    property bool   _missionActive:         _activeVehicle ? _vehicleArmed && (_vehicleInLandMode || _vehicleInRTLMode || _vehicleInMissionMode) : false
    property bool   _vehicleArmed:          _activeVehicle ? _activeVehicle.armed  : false
    property bool   _vehicleFlying:         _activeVehicle ? _activeVehicle.flying  : false
    property bool   _vehicleLanding:        _activeVehicle ? _activeVehicle.landing  : false
    property bool   _vehiclePaused:         false
    property bool   _vehicleInMissionMode:  false
    property bool   _vehicleInRTLMode:      false
    property bool   _vehicleInLandMode:     false
    property int    _missionItemCount:      missionController.missionItemCount
    property int    _currentMissionIndex:   missionController.currentMissionIndex
    property int    _resumeMissionIndex:    missionController.resumeMissionIndex
    property bool   _hideEmergenyStop:      !_corePluginOptions.flyView.guidedBarShowEmergencyStop
    property bool   _hideOrbit:             !_corePluginOptions.flyView.guidedBarShowOrbit
    property bool   _hideROI:               !_corePluginOptions.flyView.guidedBarShowROI
    property bool   _vehicleWasFlying:      false
    property bool   _rcRSSIAvailable:       _activeVehicle ? _activeVehicle.rcRSSI > 0 && _activeVehicle.rcRSSI <= 100 : false
    property bool   _fixedWingOnApproach:   _activeVehicle ? _activeVehicle.fixedWing && _vehicleLanding : false
    property bool   _fixedWing:             _activeVehicle ? _activeVehicle.fixedWing || _activeVehicle.vtolInFwdFlight : false
    property bool  _speedLimitsAvailable:   _activeVehicle && ((_fixedWing && _activeVehicle.haveFWSpeedLimits) || (!_fixedWing && _activeVehicle.haveMRSpeedLimits))
    property var   _gripperFunction:        undefined

    // You can turn on log output for GuidedActionsController by turning on GuidedActionsControllerLog category
    property bool __guidedModeSupported:    _activeVehicle ? _activeVehicle.guidedModeSupported : false
    property bool __pauseVehicleSupported:  _activeVehicle ? _activeVehicle.pauseVehicleSupported : false
    property bool __roiSupported:           _activeVehicle ? !_hideROI && _activeVehicle.roiModeSupported : false
    property bool __orbitSupported:         _activeVehicle ? !_hideOrbit && _activeVehicle.orbitModeSupported : false
    property bool __flightMode:             _flightMode

    function _outputState() {
        if (_corePlugin.guidedActionsControllerLogging()) {
            console.log(qsTr("_activeVehicle(%1) _vehicleArmed(%2) guidedModeSupported(%3) _vehicleFlying(%4) _vehicleWasFlying(%5) _vehicleInRTLMode(%6) pauseVehicleSupported(%7) _vehiclePaused(%8) _flightMode(%9) _missionItemCount(%10) roiSupported(%11) orbitSupported(%12) _missionActive(%13) _hideROI(%14) _hideOrbit(%15)").arg(_activeVehicle ? 1 : 0).arg(_vehicleArmed ? 1 : 0).arg(__guidedModeSupported ? 1 : 0).arg(_vehicleFlying ? 1 : 0).arg(_vehicleWasFlying ? 1 : 0).arg(_vehicleInRTLMode ? 1 : 0).arg(__pauseVehicleSupported ? 1 : 0).arg(_vehiclePaused ? 1 : 0).arg(_flightMode).arg(_missionItemCount).arg(__roiSupported).arg(__orbitSupported).arg(_missionActive).arg(_hideROI).arg(_hideOrbit))
        }
    }

    function setupSlider(actionCode) {
        // generic defaults
        guidedValueSlider.configureAsLinearSlider()
        guidedValueSlider.setIsSpeedSlider(false)

        if (actionCode === actionTakeoff) {
                guidedValueSlider.setMinVal(_activeVehicle.minimumTakeoffAltitude())
                guidedValueSlider.setValue(_activeVehicle ? _activeVehicle.minimumTakeoffAltitude() : 0)
                guidedValueSlider.setDisplayText(qsTr("Height"))
        } else if (actionCode === actionChangeSpeed) {
            guidedValueSlider.setIsSpeedSlider(true)
            if (_fixedWing) {
                guidedValueSlider.setDisplayText(qsTr("Set Airspeed"))
                guidedValueSlider.setMinVal(QGroundControl.unitsConversion.metersSecondToAppSettingsSpeedUnits(_activeVehicle.minimumEquivalentAirspeed()).toFixed(1))
                guidedValueSlider.setMaxVal(QGroundControl.unitsConversion.metersSecondToAppSettingsSpeedUnits(_activeVehicle.maximumEquivalentAirspeed()).toFixed(1))
                guidedValueSlider.setValue(_activeVehicle.airSpeed.value)
            } else if (!_fixedWing && _activeVehicle.haveMRSpeedLimits) {
                guidedValueSlider.setDisplayText(qsTr("Set Speed"))
                guidedValueSlider.setMinVal(QGroundControl.unitsConversion.metersSecondToAppSettingsSpeedUnits(0.1).toFixed(1))
                guidedValueSlider.setMaxVal(QGroundControl.unitsConversion.metersSecondToAppSettingsSpeedUnits(_activeVehicle.maximumHorizontalSpeedMultirotor()).toFixed(1))
                guidedValueSlider.setValue(QGroundControl.unitsConversion.metersSecondToAppSettingsSpeedUnits(_activeVehicle.maximumHorizontalSpeedMultirotor()/2).toFixed(1))
            }
        } else if (actionCode === actionChangeAlt || actionCode === actionOrbit || actionCode === actionPause) {
            guidedValueSlider.setDisplayText(qsTr("New Alt(rel)"))
            guidedValueSlider.configureAsRelativeAltSliderExp()
        }
    }

    on_ActiveVehicleChanged: _outputState()

    Component.onCompleted:              _outputState()
    on_VehicleArmedChanged:             _outputState()
    on_VehicleInRTLModeChanged:         _outputState()
    on_VehiclePausedChanged:            _outputState()
    on__FlightModeChanged:              _outputState()
    on__GuidedModeSupportedChanged:     _outputState()
    on__PauseVehicleSupportedChanged:   _outputState()
    on__RoiSupportedChanged:            _outputState()
    on__OrbitSupportedChanged:          _outputState()
    on_MissionItemCountChanged:         _outputState()
    on_MissionActiveChanged:            _outputState()

    on_CurrentMissionIndexChanged: {
        if (_corePlugin.guidedActionsControllerLogging()) {
            console.log("_currentMissionIndex", _currentMissionIndex)
        }
    }
    on_ResumeMissionIndexChanged: {
        if (_corePlugin.guidedActionsControllerLogging()) {
            console.log("_resumeMissionIndex", _resumeMissionIndex)
        }
    }
    onShowResumeMissionChanged: {
        if (_corePlugin.guidedActionsControllerLogging()) {
            console.log("showResumeMission", showResumeMission)
        }
        _outputState()
    }
    onShowStartMissionChanged: {
        if (_corePlugin.guidedActionsControllerLogging()) {
            console.log("showStartMission", showStartMission)
        }
        _outputState()
        if (showStartMission) {
            requestAutomaticConfirmation(actionStartMission)
        }
    }
    onShowContinueMissionChanged: {
        if (_corePlugin.guidedActionsControllerLogging()) {
            console.log("showContinueMission", showContinueMission)
        }
        _outputState()
        if (showContinueMission) {
            requestAutomaticConfirmation(actionContinueMission)
        }
    }
    onShowContinueGoToChanged: {
        if (showContinueGoTo) {
            requestAutomaticConfirmation(actionContinueGoTo, {
                "map":        gotoProgressMap,
                "vehicle":    _activeVehicle,
                "coordinate": gotoProgressMap.gotoProgressCoordinate
            })
        }
    }
    onShowRTLChanged: {
        if (_corePlugin.guidedActionsControllerLogging()) {
            console.log("showRTL", showRTL)
        }
        _outputState()
    }
    onShowChangeAltChanged: {
        if (_corePlugin.guidedActionsControllerLogging()) {
            console.log("showChangeAlt", showChangeAlt)
        }
        _outputState()
    }
    onShowROIChanged: {
        if (_corePlugin.guidedActionsControllerLogging()) {
            console.log("showROI", showROI)
        }
        _outputState()
    }
    onShowOrbitChanged: {
        if (_corePlugin.guidedActionsControllerLogging()) {
            console.log("showOrbit", showOrbit)
        }
        _outputState()
    }
    onShowGotoLocationChanged: {
        if (_corePlugin.guidedActionsControllerLogging()) {
            console.log("showGotoLocation", showGotoLocation)
        }
        _outputState()
    }
    onShowLandAbortChanged: {
        if (showLandAbort) {
            requestAutomaticConfirmation(actionLandAbort)
        }
    }

    on_VehicleFlyingChanged: {
        _outputState()
        if (!_vehicleFlying) {
            // We use _vehicleWasFLying to help trigger Resume Mission only if the vehicle actually flew and came back down.
            // Otherwise it may trigger during the Start Mission sequence due to signal ordering or armed and resume mission index.
            _vehicleWasFlying = true
        }
    }

    property var _actionData

    on_FlightModeChanged: {
        _vehiclePaused =        _activeVehicle ? _flightMode === _activeVehicle.pauseFlightMode : false
        _vehicleInRTLMode =     _activeVehicle ? _flightMode === _activeVehicle.rtlFlightMode || _flightMode === _activeVehicle.smartRTLFlightMode : false
        _vehicleInLandMode =    _activeVehicle ? _flightMode === _activeVehicle.landFlightMode : false
        _vehicleInMissionMode = _activeVehicle ? _flightMode === _activeVehicle.missionFlightMode : false // Must be last to get correct signalling for showStartMission popups
    }

    Connections {
        target:                     missionController
        function onResumeMissionUploadFail() { requestAutomaticConfirmation(actionResumeMissionUploadFail) }
    }

    Connections {
        target:                             mainWindow
        function onArmVehicleRequest() { armVehicleRequest() }
        function onForceArmVehicleRequest() { forceArmVehicleRequest() }
        function onDisarmVehicleRequest() { disarmVehicleRequest() }
        function onVtolTransitionToFwdFlightRequest() { vtolTransitionToFwdFlightRequest() }
        function onVtolTransitionToMRFlightRequest() { vtolTransitionToMRFlightRequest() }
    }

    function armVehicleRequest() {
        confirmAction(actionArm)
    }

    function forceArmVehicleRequest() {
        confirmAction(actionForceArm)
    }

    function disarmVehicleRequest() {
        if (showEmergenyStop) {
            confirmAction(actionEmergencyStop)
        } else {
            confirmAction(actionDisarm)
        }

    }

    function vtolTransitionToFwdFlightRequest() {
        confirmAction(actionVtolTransitionToFwdFlight)
    }

    function vtolTransitionToMRFlightRequest() {
        confirmAction(actionVtolTransitionToMRFlight)
    }

    // Automatic prompts must not replace an operator's pending tether safety decision.
    // Keep them until the current confirmation closes, then recheck their validity.
    property var _deferredAutomaticActions: []

    Connections {
        target: _root.confirmDialog
        function onVisibleChanged() {
            if (!_root.confirmDialog.visible) Qt.callLater(_root.showDeferredAutomaticConfirmation)
        }
    }

    function tetherConfirmationActive() {
        return confirmDialog && confirmDialog.visible &&
                (confirmDialog.action === actionTetherPowerOff ||
                 confirmDialog.action === actionTetherLand || confirmDialog.action === actionTetherRTL)
    }

    function requestAutomaticConfirmation(actionCode, actionData, mapIndicator) {
        if (tetherConfirmationActive() || (tetherStation && tetherStation.powerOffPending)) {
            var pending = _deferredAutomaticActions.slice()
            for (var i = pending.length - 1; i >= 0; --i) {
                if (pending[i].action === actionCode) pending.splice(i, 1)
            }
            var request = { "action": actionCode, "data": actionData, "indicator": mapIndicator, "vehicle": _activeVehicle }
            if (actionCode === actionLandAbort) pending.unshift(request)
            else pending.push(request)
            _deferredAutomaticActions = pending
            return
        }
        confirmAction(actionCode, actionData, mapIndicator)
    }

    function showDeferredAutomaticConfirmation() {
        if (!confirmDialog || confirmDialog.visible || (tetherStation && tetherStation.powerOffPending)) return
        var pending = _deferredAutomaticActions.slice()
        while (pending.length) {
            var request = pending.shift()
            _deferredAutomaticActions = pending
            if (!request.vehicle || request.vehicle !== _activeVehicle) continue
            if (request.action === actionStartMission && !showStartMission) continue
            if (request.action === actionContinueMission && !showContinueMission) continue
            if (request.action === actionLandAbort && !showLandAbort) continue
            if (request.action === actionContinueGoTo) {
                if (!showContinueGoTo || !gotoProgressMap || !request.data || request.data.map !== gotoProgressMap) continue
                var current = gotoProgressMap.gotoProgressCoordinate
                var original = request.data.coordinate
                if (!current || !original || current.latitude !== original.latitude || current.longitude !== original.longitude) continue
            }
            confirmAction(request.action, request.data, request.indicator)
            if (confirmDialog.visible) return
        }
    }

    function closeAll() {
        if (confirmDialog && confirmDialog.action === actionTetherPowerOff && confirmDialog.visible) cancelTetherPowerOff()
        confirmDialog.visible =     false
        actionList.visible =        false
        guidedValueSlider.visible =    false
    }

    function setGotoProgressMap(map) {
        gotoProgressMap = map
    }

    function clearGotoProgressMap(map) {
        if (gotoProgressMap === map) {
            gotoProgressMap = undefined
        }
    }

    // Called when an action is about to be executed in order to confirm
    function confirmAction(actionCode, actionData, mapIndicator) {
        var showImmediate = true
        closeAll()
        confirmDialog.action = actionCode
        confirmDialog.actionData = actionData
        confirmDialog.hideTrigger = actionCode !== actionTetherPowerOff
        confirmDialog.mapIndicator = mapIndicator
        confirmDialog.optionText = ""
        _actionData = actionData

        setupSlider(actionCode)

        switch (actionCode) {
        case actionTetherLand:
        case actionTetherRTL:
            if (!tetherStation || !tetherStation.noPowerPrompt || actionData !== tetherStation.noPowerIncident || !_activeVehicle) return
            confirmDialog.title = actionCode === actionTetherLand ? qsTr("Tether: Land now") : qsTr("Tether: RTL to Station")
            confirmDialog.message = actionCode === actionTetherLand ? qsTr("Land at the current position. Tether power is lost; the drone is on its onboard battery.") : qsTr("Return to Home and land. Verify that Home is the station location.")
            confirmDialog.hideTrigger = Qt.binding(function() { return !_root.tetherStation.noPowerPrompt || _root.tetherStation.noPowerVehicleNeedsConfirmation || actionData !== _root.tetherStation.noPowerIncident || _root.tetherStation.linkLost || _root.tetherStation.noReply || !_root._activeVehicle || _root._activeVehicle.vehicleLinkManager.communicationLost })
            break
        case actionTetherPowerOff:
            if (!tetherStation || !tetherStation.powerOffPending || actionData !== tetherStation.powerOffRequestId) return
            confirmDialog.title = qsTr("Tether power OFF")
            confirmDialog.message = Qt.binding(function() { return _root.tetherPowerOffMessage() })
            confirmDialog.hideTrigger = Qt.binding(function() { return !_root.tetherStation.powerOffPending || !_root.tetherStation.hasMonitoring || _root.tetherStation.linkLost || !_root.tetherStation.powerRemote })
            break
        case actionGotoFlightMode:
            if (!gotoProgressActive || gotoProgressMap.gotoCancelled || !actionData || !actionData.flightMode) return
            confirmDialog.title = gotoFlightModeTitle
            confirmDialog.message = gotoFlightModeMessage.arg(qsTranslate("APMCopterMode", actionData.flightMode))
            // Closes if the GoTo ends another way (RC switch, failsafe) or the link drops.
            confirmDialog.hideTrigger = Qt.binding(function() {
                return !_root.gotoProgressActive || _root.gotoProgressMap.gotoCancelled || _root._communicationLost
            })
            break
        case actionLidarStop:
            if (!lidarAcquisition || !lidarAcquisition.recording) return
            confirmDialog.title = qsTr("Stop LiDAR")
            confirmDialog.message = Qt.binding(function() { return _root.lidarAcquisition ? _root.lidarAcquisition.stopConfirmMessage() : "" })
            confirmDialog.hideTrigger = Qt.binding(function() { return !_root.lidarAcquisition || !_root.lidarAcquisition.recording })
            break
        case actionArm:
            if (_vehicleFlying || !_guidedActionsEnabled) {
                return
            }
            confirmDialog.title = armTitle
            confirmDialog.message = armMessage
            confirmDialog.hideTrigger = Qt.binding(function() { return !showArm })
            break;
        case actionForceArm:
            confirmDialog.title = forceArmTitle
            confirmDialog.message = forceArmMessage
            confirmDialog.hideTrigger = Qt.binding(function() { return !showForceArm })
            break;
        case actionDisarm:
            if (_vehicleFlying) {
                return
            }
            confirmDialog.title = disarmTitle
            confirmDialog.message = disarmMessage
            confirmDialog.hideTrigger = Qt.binding(function() { return !showDisarm })
            break;
        case actionEmergencyStop:
            confirmDialog.title = emergencyStopTitle
            confirmDialog.message = emergencyStopMessage
            confirmDialog.hideTrigger = Qt.binding(function() { return !showEmergenyStop })
            break;
        case actionTakeoff:
            confirmDialog.title = takeoffTitle
            confirmDialog.message = takeoffMessage
            confirmDialog.hideTrigger = Qt.binding(function() { return !showTakeoff })
            guidedValueSlider.visible = true
            break;
        case actionStartMission:
            showImmediate = false
            confirmDialog.title = startMissionTitle
            confirmDialog.message = startMissionMessage
            confirmDialog.hideTrigger = Qt.binding(function() { return !showStartMission })
            break;
        case actionMVStartMission:
            confirmDialog.title = mvStartMissionTitle
            confirmDialog.message = startMissionMessage
            confirmDialog.hideTrigger = true
            break;
        case actionContinueMission:
            showImmediate = false
            confirmDialog.title = continueMissionTitle
            confirmDialog.message = continueMissionMessage
            confirmDialog.hideTrigger = Qt.binding(function() { return !showContinueMission })
            break;
        case actionResumeMission:
            // Resume Mission is handled in mission end dialog
            return
        case actionResumeMissionUploadFail:
            confirmDialog.title = resumeMissionUploadFailTitle
            confirmDialog.message = resumeMissionUploadFailMessage
            confirmDialog.hideTrigger = Qt.binding(function() { return !showResumeMission })
            break;
        case actionLand:
            confirmDialog.title = landTitle
            confirmDialog.message = landMessage
            confirmDialog.hideTrigger = Qt.binding(function() { return !showLand })
            break;
        case actionRTL:
            confirmDialog.title = rtlTitle
            confirmDialog.message = rtlMessage
            if (_activeVehicle.supportsSmartRTL) {
                confirmDialog.optionText = qsTr("Smart RTL")
                confirmDialog.optionChecked = false
            }
            confirmDialog.hideTrigger = Qt.binding(function() { return !showRTL })
            break;
        case actionChangeAlt:
            confirmDialog.title = changeAltTitle
            confirmDialog.message = changeAltMessage
            confirmDialog.hideTrigger = Qt.binding(function() { return !showChangeAlt })
            guidedValueSlider.visible = true
            break;
        case actionGoto:
            confirmDialog.title = gotoTitle
            confirmDialog.message = actionData && actionData.gotoSummary ? actionData.gotoSummary : (actionData.coordinate ?
                qsTr("GoTo %1, %2\nAltitude: %3 - %4")
                    .arg(actionData.coordinate.latitude.toFixed(actionData.map ? actionData.map.gotoCoordinateDecimals : 6))
                    .arg(actionData.coordinate.longitude.toFixed(actionData.map ? actionData.map.gotoCoordinateDecimals : 6))
                    .arg(actionData.altitudeText).arg(QGroundControl.altitudeModeShortDescription(actionData.altitudeMode)) : gotoMessage)
            confirmDialog.hideTrigger = Qt.binding(function() {
                return !showGotoLocation || (actionData.coordinate &&
                    (actionData.vehicle !== _activeVehicle || actionData.vehicle.vehicleLinkManager.communicationLost ||
                     actionData.altitudeMode !== Number(QGroundControl.settingsManager.flyViewSettings.gotoAltitudeReference.rawValue)))
            })
            break;
        case actionSetWaypoint:
            confirmDialog.title = setWaypointTitle
            confirmDialog.message = setWaypointMessage
            break;
        case actionOrbit:
            confirmDialog.title = orbitTitle
            confirmDialog.message = orbitMessage
            confirmDialog.hideTrigger = Qt.binding(function() { return !showOrbit })
            guidedValueSlider.visible = true
            break;
        case actionLandAbort:
            confirmDialog.title = landAbortTitle
            confirmDialog.message = landAbortMessage
            confirmDialog.hideTrigger = Qt.binding(function() { return !showLandAbort })
            break;
        case actionPause:
            confirmDialog.title = pauseTitle
            confirmDialog.message = pauseMessage
            confirmDialog.hideTrigger = Qt.binding(function() { return !showPause })
            guidedValueSlider.visible = true
            break;
        case actionContinueGoTo:
            confirmDialog.title = continueGoToTitle
            confirmDialog.message = continueGoToMessage
            confirmDialog.hideTrigger = Qt.binding(function() { return !showContinueGoTo })
            break;
        case actionMVPause:
            confirmDialog.title = mvPauseTitle
            confirmDialog.message = mvPauseMessage
            confirmDialog.hideTrigger = true
            break;
        case actionVtolTransitionToFwdFlight:
            confirmDialog.title = vtolTransitionTitle
            confirmDialog.message = vtolTransitionFwdMessage
            confirmDialog.hideTrigger = true
            break
        case actionVtolTransitionToMRFlight:
            confirmDialog.title = vtolTransitionTitle
            confirmDialog.message = vtolTransitionMRMessage
            confirmDialog.hideTrigger = true
            break
        case actionROI:
            confirmDialog.title = roiTitle
            confirmDialog.message = roiMessage
            confirmDialog.hideTrigger = Qt.binding(function() { return !showROI })
            break;
        case actionActionList:
            actionList.show()
            return
        case actionChangeSpeed:
            confirmDialog.hideTrigger = true
            confirmDialog.title = changeSpeedTitle
            confirmDialog.message = changeSpeedMessage
            guidedValueSlider.visible = true
            break
        case actionGripper:
            confirmDialog.hideTrigger = true
            confirmDialog.title = gripperTitle
            confirmDialog.message = gripperMessage
            _widgetLayer._gripperMenu.createObject(mainWindow).open()
            break
        case actionSetHome:
            confirmDialog.title = setHomeTitle
            confirmDialog.message = setHomeMessage
            confirmDialog.hideTrigger = Qt.binding(function() { return !showSetHome })
            break
        default:
            console.warn("Unknown actionCode", actionCode)
            return
        }
        confirmDialog.show(showImmediate)
    }

    // Executes the specified action
    function executeAction(actionCode, actionData, sliderOutputValue, optionChecked) {
        var i;
        var rgVehicle;
        switch (actionCode) {
        case actionTetherLand:
        case actionTetherRTL:
            if (tetherStation) tetherStation.executeNoPowerAction(actionData, actionCode === actionTetherRTL)
            break
        case actionTetherPowerOff:
            if (tetherStation) tetherStation.confirmPowerOff(actionData)
            break
        case actionLidarStop:
            if (lidarAcquisition) lidarAcquisition.stop()
            break
        case actionGotoFlightMode:
            if (_activeVehicle && actionData && actionData.flightMode) {
                // Lets the GoTo panel say it was cancelled from the toolbar.
                if (gotoProgressMap) {
                    gotoProgressMap.noteToolbarFlightMode(actionData.flightMode)
                }
                _activeVehicle.flightMode = actionData.flightMode
            }
            break
        case actionRTL:
            if (gotoProgressActive) {
                gotoProgressMap.beginGotoTermination("rtl")
            }
            _activeVehicle.guidedModeRTL(optionChecked)
            break
        case actionLand:
            if (gotoProgressActive) {
                gotoProgressMap.beginGotoTermination("land")
            }
            _activeVehicle.guidedModeLand()
            break
        case actionTakeoff:
            _activeVehicle.guidedModeTakeoff(sliderOutputValue)
            break
        case actionResumeMission:
        case actionResumeMissionUploadFail:
            missionController.resumeMission(missionController.resumeMissionIndex)
            break
        case actionStartMission:
        case actionContinueMission:
            _activeVehicle.startMission()
            break
        case actionMVStartMission:
            rgVehicle = QGroundControl.multiVehicleManager.vehicles
            for (i = 0; i < rgVehicle.count; i++) {
                rgVehicle.get(i).startMission()
            }
            break
        case actionArm:
            _activeVehicle.armed = true
            break
        case actionForceArm:
            _activeVehicle.forceArm()
            break
        case actionDisarm:
            _activeVehicle.armed = false
            break
        case actionEmergencyStop:
            _activeVehicle.emergencyStop()
            break
        case actionChangeAlt:
            _activeVehicle.guidedModeChangeAltitude(sliderOutputValue, false /* pauseVehicle */)
            break
        case actionGoto:
            if (actionData.coordinate) {
                var gotoBlocks = actionData.map ? actionData.map.gotoPreExecutionBlocks(actionData.coordinate,
                                                                                         actionData.targetAltitudeMeters,
                                                                                         actionData.altitudeMode) : []
                if (gotoBlocks.length) {
                    if (actionData.source === "coordinates") {
                        // Back to the Go to coordinates window, with the values entered
                        // (and the altitude from the slider); it shows the reasons itself.
                        actionData.map.reopenGotoCoordinates(actionData.coordinate, Number(actionData.targetAltitudeMeters), gotoBlocks)
                    } else {
                        // Every failed check is shown, not only the first (Tuleap bug #36984).
                        actionData.map.showGotoBlockedTarget(actionData.coordinate, gotoBlocks)
                    }
                    break
                }
                if (showGotoLocation && actionData.vehicle === _activeVehicle &&
                        actionData.altitudeMode === Number(QGroundControl.settingsManager.flyViewSettings.gotoAltitudeReference.rawValue) &&
                        actionData.map.sendGotoCommand(actionData.coordinate)) {
                    actionData.map.completeGotoSelection(actionData.coordinate, actionData.altitudeMode)
                }
            } else {
                _activeVehicle.guidedModeGotoLocation(actionData)
            }
            break
        case actionSetWaypoint:
            _activeVehicle.setCurrentMissionSequence(actionData)
            break
        case actionOrbit:
            _activeVehicle.guidedModeOrbit(orbitMapCircle.center, orbitMapCircle.radius() * (orbitMapCircle.clockwiseRotation ? 1 : -1), _activeVehicle.altitudeAMSL.rawValue + sliderOutputValue)
            break
        case actionLandAbort:
            _activeVehicle.abortLanding(50)     // hardcoded value for climbOutAltitude that is currently ignored
            break
        case actionPause:
            if (gotoProgressActive) {
                gotoProgressMap.pauseGotoProgress()
            }
            _activeVehicle.guidedModeChangeAltitude(sliderOutputValue, true /* pauseVehicle */)
            break
        case actionContinueGoTo:
            if (actionData && actionData.map === gotoProgressMap && gotoProgressActive && gotoPaused &&
                    actionData.vehicle === _activeVehicle && actionData.coordinate && actionData.coordinate.isValid &&
                    gotoProgressMap.sendGotoCommand(actionData.coordinate)) {
                gotoProgressMap.resumeGotoProgress()
            }
            break
        case actionMVPause:
            rgVehicle = QGroundControl.multiVehicleManager.vehicles
            for (i = 0; i < rgVehicle.count; i++) {
                rgVehicle.get(i).pauseVehicle()
            }
            break
        case actionVtolTransitionToFwdFlight:
            _activeVehicle.vtolInFwdFlight = true
            break
        case actionVtolTransitionToMRFlight:
            _activeVehicle.vtolInFwdFlight = false
            break
        case actionROI:
            _activeVehicle.guidedModeROI(actionData)
            break
        case actionChangeSpeed:
            if (_activeVehicle) {
                // We need to convert back to m/s as that is what mavlink standard uses for MAV_CMD_DO_CHANGE_SPEED
                var metersSecondSpeed = QGroundControl.unitsConversion.appSettingsSpeedUnitsToMetersSecond(sliderOutputValue).toFixed(1)
                if (_activeVehicle.vtolInFwdFlight || _activeVehicle.fixedWing) {
                   _activeVehicle.guidedModeChangeEquivalentAirspeedMetersSecond(metersSecondSpeed)
                } else {
                    _activeVehicle.guidedModeChangeGroundSpeedMetersSecond(metersSecondSpeed)
                }
            }
            break
        case actionGripper:           
            _gripperFunction === undefined ? _activeVehicle.sendGripperAction(Vehicle.Invalid_option) : _activeVehicle.sendGripperAction(_gripperFunction)
            break
        case actionSetHome:
            _activeVehicle.doSetHome(actionData)
            break
        default:
            console.warn(qsTr("Internal error: unknown actionCode"), actionCode)
            break
        }
    }
}
