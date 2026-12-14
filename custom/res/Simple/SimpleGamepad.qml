/****************************************************************************
 * AQGC Simple UI — Settings › Devices › USB gamepad (Advanced mode; Figma S95 169:45278, 2026-11-18).
 * Replaces the classic Vehicle Setup › Joystick page: choose the gamepad, use it for this drone
 * (vehicle.joystickEnabled, needs a calibration), live axes and buttons, calibration sheet
 * (JoystickConfigController, created only while the sheet is open), stick layout, throttle mode, button actions.
 ****************************************************************************/
import QtQuick 2.12
import QGroundControl 1.0
import QGroundControl.Controllers 1.0
import "."

Column {
    id: gp
    signal backRequested()
    property bool showBack: true       // false inside Vehicle setup › Joystick (Tuleap bug #36763)
    spacing: SimpleTheme.px(16)

    readonly property var  _jm:   typeof joystickManager !== "undefined" ? joystickManager : null
    readonly property var  _joy:  _jm ? _jm.activeJoystick : null
    readonly property var  _veh:  QGroundControl.multiVehicleManager.activeVehicle
    readonly property bool _buttonsOnly: !!_joy && _joy.axisCount === 0
    readonly property bool _calOk: !!_joy && (_joy.calibrated || _buttonsOnly)
    // Settings › Devices opens this page in flight too: gamepad choice, use switch, throttle mode and button actions
    // are locked while the motors run, as in Vehicle setup (code review round 4 #2, Figma S95 note 653:97)
    readonly property bool _armed: !!_veh && _veh.armed
    // tether profile: mission modes and Follow are refused on the tether (SimpleFlyOverlay sets the gamepad's
    // blockedFlightModes): such buttons are marked here (user 2026-12-10)
    // the same "tethered" as SimpleVehicleState: profile Tether and the SAFE-T station on (review (16))
    readonly property var  _station: QGroundControl.corePlugin.elistairStationManager
    readonly property bool _tetherProfile: Number(QGroundControl.corePlugin.settings.simpleProductProfile.rawValue) === 2
                                           && !!_station && _station.enabled
    function _tetherRefused(a) { return a === "Auto" || a === "AutoRTL" || a === "Follow" || (!!_veh && a === _veh.missionFlightMode) }
    readonly property var _tetherButtons: {
        var r = []
        if (!_tetherProfile || !_joy) return r
        var acts = _joy.buttonActions
        for (var i = 0; i < acts.length && i < 32; i++) if (_tetherRefused(acts[i])) r.push(i + 1)
        return r
    }
    property var  axes: []             // raw axis values, -32768..32767
    property var  pressed: ({})        // button index → true
    property int  rev: 0

    // Button actions: the core keeps the English names (they are also the stored keys), so the list shows a
    // translated name and stores the English one (bug #41529). Flight modes use the S79 plain names.
    function actionLabel(a) {
        switch (a) {
        case "No Action":                       return qsTr("No action")
        case "Arm":                             return qsTr("Start motors")
        case "Disarm":                          return qsTr("Stop motors")
        case "Toggle Arm":                      return qsTr("Start / stop motors")
        case "VTOL: Fixed Wing":                return qsTr("VTOL: fixed wing")
        case "VTOL: Multi-Rotor":               return qsTr("VTOL: multirotor")
        case "Continuous Zoom In":              return qsTr("Zoom in (hold)")
        case "Continuous Zoom Out":             return qsTr("Zoom out (hold)")
        case "Step Zoom In":                    return qsTr("Zoom in (step)")
        case "Step Zoom Out":                   return qsTr("Zoom out (step)")
        case "Next Video Stream":               return qsTr("Next video")
        case "Previous Video Stream":           return qsTr("Previous video")
        case "Next Camera":                     return qsTr("Next camera")
        case "Previous Camera":                 return qsTr("Previous camera")
        case "Trigger Camera":                  return qsTr("Take photo")
        case "Start Recording Video":           return qsTr("Start recording")
        case "Stop Recording Video":            return qsTr("Stop recording")
        case "Toggle Recording Video":          return qsTr("Start / stop recording")
        case "Thermal Mode":                    return qsTr("Thermal view")
        case "Thermal Zoom":                    return qsTr("Thermal zoom")
        case "Gimbal Down":                     return qsTr("Gimbal down")
        case "Gimbal Up":                       return qsTr("Gimbal up")
        case "Gimbal Left":                     return qsTr("Gimbal left")
        case "Gimbal Right":                    return qsTr("Gimbal right")
        case "Gimbal Center":                   return qsTr("Gimbal centre")
        case "Gimbal Center / Down (hold 3 s)": return qsTr("Gimbal centre / down (hold 3 s)")
        case "Position Hold / Guided":          return qsTr("Position hold / Guided (hold 2 s)")
        case "Gimbal Yaw Lock":                 return qsTr("Gimbal yaw lock")
        case "Gimbal Yaw Follow":               return qsTr("Gimbal yaw follow")
        case "Emergency Stop":                  return qsTr("Emergency stop")
        case "Gripper Close":                   return qsTr("Gripper close")
        case "Gripper Open":                    return qsTr("Gripper open")
        case "Landing gear deploy":             return qsTr("Landing gear down")
        case "Landing gear retract":            return qsTr("Landing gear up")
        // flight modes (names as the APM plugin reports them)
        case "Loiter":          return qsTranslate("SimpleModeSheet", "Position hold")
        case "Position Hold":   return qsTranslate("SimpleModeSheet", "Position hold (pilot)")
        case "Brake":           return qsTranslate("SimpleModeSheet", "Brake")
        case "Altitude Hold":   return qsTranslate("SimpleModeSheet", "Altitude hold")
        case "Stabilize":       return qsTranslate("SimpleModeSheet", "Stabilize")
        case "Acro":            return qsTranslate("SimpleModeSheet", "Acro")
        case "Sport":           return qsTranslate("SimpleModeSheet", "Sport")
        case "Drift":           return qsTranslate("SimpleModeSheet", "Drift")
        case "Auto":            return qsTranslate("SimpleModeSheet", "Mission")
        case "Guided":          return qsTranslate("SimpleModeSheet", "Guided")
        case "Follow":          return qsTranslate("SimpleModeSheet", "Follow")
        case "Circle":          return qsTranslate("SimpleModeSheet", "Circle")
        case "ZigZag":          return qsTranslate("SimpleModeSheet", "ZigZag")
        case "RTL":             return qsTranslate("SimpleModeSheet", "Return home")
        case "Smart RTL":       return qsTranslate("SimpleModeSheet", "Smart return")
        case "AutoRTL":         return qsTranslate("SimpleModeSheet", "Return after mission")
        case "Land":            return qsTranslate("SimpleModeSheet", "Land")
        case "Slow":            return qsTranslate("SimpleModeSheet", "Low speed · max 3 m/s")
        }
        // payload commands from JoystickMavCommands.json: keep the product name, translate the action
        var lynx = "Gremsy Lynx: "
        if (a.indexOf(lynx) === 0) {
            var r = a.substring(lynx.length)
            var t = r === "Take Photo" ? qsTr("Take photo") : r === "Start Video" ? qsTr("Start recording") : r === "Stop Video" ? qsTr("Stop recording")
                  : r === "Zoom In" ? qsTr("Zoom in") : r === "Zoom Out" ? qsTr("Zoom out") : r === "Zoom Stop" ? qsTr("Stop zoom") : r
            return lynx + t
        }
        return a
    }

    Connections {
        target: gp._joy
        ignoreUnknownSignals: true
        function onRawAxisValueChanged(index, value) {
            var a = gp.axes.slice(); while (a.length <= index) a.push(0); a[index] = value; gp.axes = a
        }
        function onRawButtonPressedChanged(index, isPressed) {
            var p = gp.pressed; p[index] = !!isPressed; gp.pressed = p; gp.rev++
        }
    }

    Row {
        spacing: SimpleTheme.px(20)
        SButton { visible: gp.showBack; designHeight: 64; textSize: 24; icon: "back"; text: qsTr("Devices"); onClicked: gp.backRequested() }
        SText { text: qsTr("USB gamepad"); size: 40; bold: true; anchors.verticalCenter: parent.verticalCenter }
    }
    SText {
        width: parent.width; wrapMode: Text.WordWrap; size: 24; color: SimpleTheme.textSecondary
        text: qsTr("Fly with a USB or Bluetooth gamepad instead of the on-screen sticks. The radio controller stays the main control.")
    }

    SNotice {
        visible: !gp._joy
        width: parent.width; level: "info"
        text: qsTr("No gamepad found. Plug one in by USB or pair it by Bluetooth.")
    }

    // ------------------------------------------------ Gamepad card
    Rectangle {
        visible: !!gp._joy
        width: parent.width; height: gCol.height + SimpleTheme.px(44)
        radius: SimpleTheme.px(16); color: SimpleTheme.surfaceRaised
        Column {
            id: gCol
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            anchors.margins: SimpleTheme.px(22); anchors.leftMargin: SimpleTheme.px(28)
            spacing: SimpleTheme.px(16)
            Item {
                width: parent.width; height: SimpleTheme.px(48)
                SText { anchors.verticalCenter: parent.verticalCenter; width: parent.width - calChip.width - SimpleTheme.px(20); elide: Text.ElideRight
                        text: gp._joy ? gp._joy.name : ""; size: 30; medium: true }
                SStatusChip { id: calChip; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                              text: gp._buttonsOnly ? qsTr("Buttons only") : gp._calOk ? qsTr("Calibrated") : qsTr("Not calibrated")
                              level: gp._calOk ? "ok" : "warn" }
            }
            SText { visible: gp._armed; width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.warn
                    text: qsTr("These settings cannot be changed while the motors are on.") }
            Row {
                visible: !!gp._jm && gp._jm.joystickNames.length > 1
                enabled: !gp._armed; opacity: enabled ? 1 : 0.4
                spacing: SimpleTheme.px(16)
                SText { text: qsTr("Gamepad"); size: 24; color: SimpleTheme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                SComboBox {
                    designWidth: 520
                    model: gp._jm ? gp._jm.joystickNames : []
                    currentIndex: gp._jm ? Math.max(0, gp._jm.joystickNames.indexOf(gp._jm.activeJoystickName)) : 0
                    onActivated: gp._jm.activeJoystickName = gp._jm.joystickNames[index]
                }
            }
            Row {
                enabled: !gp._armed
                spacing: SimpleTheme.px(16)
                SToggle {
                    id: useToggle
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: gp._calOk && !!gp._veh && !gp._armed ? 1 : 0.4
                    checked: !!gp._veh && gp._veh.joystickEnabled && gp._calOk
                    onToggled: {
                        if (gp._calOk && gp._veh) {
                            gp._veh.joystickEnabled = checked
                            gp._veh.saveJoystickSettings()
                            if (checked) QGroundControl.settingsManager.appSettings.virtualJoystick.rawValue = false
                        }
                    }
                }
                SText { anchors.verticalCenter: parent.verticalCenter; size: 24; medium: true; text: qsTr("Use the gamepad for this drone") }
                SText { anchors.verticalCenter: parent.verticalCenter; size: 22; color: SimpleTheme.textSecondary
                        text: !gp._veh ? qsTr("· connect a drone first") : !gp._calOk ? qsTr("· calibrate first") : qsTr("· turns the on-screen sticks off") }
            }

            // live axes
            Column {
                visible: !gp._buttonsOnly
                width: parent.width
                spacing: SimpleTheme.px(8)
                SText { text: qsTr("Axes (move the sticks)"); size: 22; medium: true; color: SimpleTheme.textSecondary }
                Repeater {
                    model: gp._joy ? Math.min(gp._joy.axisCount, 8) : 0
                    Row {
                        spacing: SimpleTheme.px(12)
                        SText { width: SimpleTheme.px(90); text: qsTr("Axis %1").arg(index + 1); size: 20; color: SimpleTheme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                        Rectangle {
                            width: SimpleTheme.px(520); height: SimpleTheme.px(16); radius: height / 2; color: SimpleTheme.bgBase
                            anchors.verticalCenter: parent.verticalCenter
                            readonly property real v: index < gp.axes.length ? gp.axes[index] / 32768 : 0
                            Rectangle { width: SimpleTheme.px(2); height: parent.height; color: SimpleTheme.line; x: parent.width / 2 }
                            Rectangle {
                                height: parent.height; radius: height / 2; color: SimpleTheme.ok
                                width: Math.max(SimpleTheme.px(6), Math.abs(parent.v) * parent.width / 2)
                                x: parent.v >= 0 ? parent.width / 2 : parent.width / 2 - width
                            }
                        }
                    }
                }
            }
            Flow {
                width: parent.width
                spacing: SimpleTheme.px(16)
                SButton { visible: !gp._buttonsOnly; designHeight: 64; textSize: 24; kind: gp._calOk ? "secondary" : "primary"
                          text: qsTr("Calibrate sticks…"); enabled_: !gp._veh || !gp._veh.armed; onClicked: if (enabled_) calSheet.open() }
                Row {
                    visible: !gp._buttonsOnly
                    enabled: !gp._armed; opacity: enabled ? 1 : 0.4
                    spacing: SimpleTheme.px(12)
                    SText { text: qsTr("Throttle"); size: 24; color: SimpleTheme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                    SSegmented {
                        designWidth: 460
                        // index = Joystick.throttleMode: 0 CenterZero (a centred stick is zero throttle), 1 DownZero
                        // (full down is zero, centre = half = hover). The old labels were the wrong way round (round 4 #2).
                        model: [qsTr("Centre = zero throttle"), qsTr("Full down = zero throttle")]
                        currentIndex: gp._joy ? Math.min(1, Math.max(0, gp._joy.throttleMode)) : 0
                        onActivated: { gp._joy.throttleMode = index; currentIndex = Qt.binding(function() { return gp._joy ? Math.min(1, Math.max(0, gp._joy.throttleMode)) : 0 }) }
                    }
                }
            }
        }
    }

    // ------------------------------------------------ Buttons card
    Rectangle {
        visible: !!gp._joy && gp._joy.totalButtonCount > 0
        width: parent.width; height: bCol.height + SimpleTheme.px(44)
        radius: SimpleTheme.px(16); color: SimpleTheme.surfaceRaised
        Column {
            id: bCol
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            anchors.margins: SimpleTheme.px(22); anchors.leftMargin: SimpleTheme.px(28)
            spacing: SimpleTheme.px(14)
            SText { text: qsTr("Buttons"); size: 30; medium: true }
            SText { width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textSecondary
                    text: qsTr("Press a button to find it in the list. Actions are sent only while the gamepad is in use.") }
            SNotice {
                visible: gp._tetherButtons.length > 0
                level: "warn"
                text: qsTr("Tether profile: button %1 selects a mission or Follow. On the tether the app refuses it (missions always in flight, Follow while climbing is locked).").arg(gp._tetherButtons.join(", "))
            }
            Flow {
                width: parent.width
                spacing: SimpleTheme.px(14)
                Repeater {
                    model: gp._joy ? Math.min(gp._joy.totalButtonCount, 32) : 0
                    Rectangle {
                        readonly property int  btn: index
                        readonly property bool down: (gp.rev, !!gp.pressed[btn])
                        width: SimpleTheme.px(600); height: SimpleTheme.px(76); radius: SimpleTheme.px(12)
                        color: down ? SimpleTheme.tint(SimpleTheme.ok) : SimpleTheme.bgBase
                        border.width: gp._tetherProfile && !!gp._joy && gp._tetherRefused(gp._joy.buttonActions[btn]) ? SimpleTheme.px(2) : 0
                        border.color: SimpleTheme.warn
                        Rectangle {
                            x: SimpleTheme.px(12); anchors.verticalCenter: parent.verticalCenter
                            width: SimpleTheme.px(52); height: SimpleTheme.px(44); radius: SimpleTheme.px(8)
                            color: parent.down ? SimpleTheme.ok : SimpleTheme.surfaceControl
                            SText { anchors.centerIn: parent; text: String(index + 1); size: 22; bold: true
                                    color: parent.parent.down ? SimpleTheme.bgBase : SimpleTheme.textPrimary }
                        }
                        SComboBox {
                            x: SimpleTheme.px(80); anchors.verticalCenter: parent.verticalCenter
                            enabled: !gp._armed; opacity: enabled ? 1 : 0.4
                            designWidth: 500
                            readonly property var keys: gp._joy ? gp._joy.assignableActionTitles : []
                            model: keys.map(function(a) { return gp.actionLabel(a) })
                            onActivated: gp._joy.setButtonAction(parent.btn, keys[index])
                            Component.onCompleted: currentIndex = gp._joy ? Math.max(0, keys.indexOf(gp._joy.buttonActions[parent.btn])) : 0
                        }
                    }
                }
            }
        }
    }

    // ------------------------------------------------ Calibration sheet (classic JoystickConfigController)
    SSheet {
        id: calSheet
        designWidth: 1000
        title: qsTr("Calibrate gamepad sticks")
        subtitle: qsTr("Choose the stick layout, press Start and move the sticks as shown. Keep the gamepad still between steps.")
        onClosed: { _ran = false; if (calLoader.item && calLoader.item.calibrating) calLoader.item.cancelButtonClicked() }
        // the last Next saves the calibration and ends it: close the sheet then (it went back to "Press Start" and looked
        // stuck; EasyGripper test 2026-12-10). A cancel ends it too and keeps the sheet open.
        property bool _ran: false
        property bool _cancelled: false
        // the gamepad was unplugged while the sheet is open: close it (round 10 backlog #30; the core controller ends
        // the calibration itself and saves nothing)
        Connections {
            target: gp
            function on_JoyChanged() { if (!gp._joy && calSheet.visible) calSheet.close() }
        }
        Connections {
            target: calSheet.ctl
            ignoreUnknownSignals: true
            function onCalibratingChanged() {
                if (calSheet.ctl.calibrating) { calSheet._ran = true; calSheet._cancelled = false; return }
                if (calSheet._ran && !calSheet._cancelled && calSheet.visible) calSheet.close()
                calSheet._ran = false
            }
        }
        Loader {
            id: calLoader
            active: calSheet.visible
            sourceComponent: Component { JoystickConfigController { Component.onCompleted: start() } }
        }
        readonly property var ctl: calLoader.item
        Row {
            spacing: SimpleTheme.px(16)
            SText { text: qsTr("Stick layout"); size: 24; color: SimpleTheme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
            SSegmented {
                designWidth: 520
                model: [qsTr("Mode 1"), qsTr("Mode 2"), qsTr("Mode 3"), qsTr("Mode 4")]
                currentIndex: calSheet.ctl ? calSheet.ctl.transmitterMode - 1 : 1
                enabled: !!calSheet.ctl && !calSheet.ctl.calibrating
                opacity: enabled ? 1 : 0.5
                onActivated: { calSheet.ctl.transmitterMode = index + 1; currentIndex = Qt.binding(function() { return calSheet.ctl ? calSheet.ctl.transmitterMode - 1 : 1 }) }
            }
        }
        Row {
            spacing: SimpleTheme.px(60)
            anchors.horizontalCenter: parent.horizontalCenter
            Repeater {
                model: 2
                Column {
                    spacing: SimpleTheme.px(8)
                    Rectangle {
                        readonly property var pos: calSheet.ctl ? calSheet.ctl.stickPositions : []
                        width: SimpleTheme.px(220); height: width; radius: SimpleTheme.px(16); color: SimpleTheme.bgBase
                        Rectangle { width: parent.width; height: SimpleTheme.px(2); y: parent.height / 2; color: SimpleTheme.line }
                        Rectangle { width: SimpleTheme.px(2); height: parent.height; x: parent.width / 2; color: SimpleTheme.line }
                        // stickPositions are fractions of the classic picture that draws both sticks in one
                        // 2:1 image (centres x 0.25 / 0.75, y 0.5; a full move is about ±0.096 in x and
                        // ±0.19 in y). Each stick has its own square here: centre it and scale the move
                        // by 2 so a full deflection reaches ~0.38 of the box (bug #40942).
                        Rectangle {
                            visible: parent.pos.length === 4
                            readonly property real _cx: index === 0 ? 0.25 : 0.75
                            readonly property real _fx: visible ? 0.5 + (parent.pos[index * 2] - _cx) * 4 : 0.5
                            readonly property real _fy: visible ? 0.5 + (parent.pos[index * 2 + 1] - 0.5) * 2 : 0.5
                            width: SimpleTheme.px(40); height: width; radius: width / 2; color: SimpleTheme.ok
                            x: parent.width * _fx - width / 2
                            y: parent.height * _fy - height / 2
                        }
                    }
                    SText { anchors.horizontalCenter: parent.horizontalCenter; text: index === 0 ? qsTr("Left stick") : qsTr("Right stick"); size: 20; color: SimpleTheme.textSecondary }
                }
            }
        }
        SText {
            width: parent.width; wrapMode: Text.WordWrap; size: 26; medium: true; horizontalAlignment: Text.AlignHCenter
            text: calSheet.ctl && calSheet.ctl.statusText !== "" ? calSheet.ctl.statusText : qsTr("Press Start.")
        }
        Item {
            width: parent.width; height: SimpleTheme.px(72)
            SButton { designHeight: 72; textSize: 24; text: calSheet.ctl && calSheet.ctl.calibrating ? qsTr("Cancel") : qsTr("Close")
                      onClicked: { if (calSheet.ctl && calSheet.ctl.calibrating) { calSheet._cancelled = true; calSheet.ctl.cancelButtonClicked() } else calSheet.close() } }
            Row {
                anchors.right: parent.right
                spacing: SimpleTheme.px(14)
                SButton { visible: !!calSheet.ctl && calSheet.ctl.calibrating; designHeight: 72; textSize: 24; text: qsTr("Skip")
                          enabled_: !!calSheet.ctl && calSheet.ctl.skipEnabled; onClicked: if (enabled_) calSheet.ctl.skipButtonClicked() }
                SButton { designHeight: 72; textSize: 24; kind: "primary"
                          text: calSheet.ctl && calSheet.ctl.calibrating ? qsTr("Next") : qsTr("Start")
                          enabled_: !!calSheet.ctl && (!calSheet.ctl.calibrating || calSheet.ctl.nextEnabled)
                          onClicked: if (enabled_) calSheet.ctl.nextButtonClicked() }
            }
        }
    }
}
