/****************************************************************************
 * AQGC Simple UI — S02 pre-flight check (plain-language items, FC text in one grey line)
 * v1.2: 640 px panel next to the camera panel; the subtitle says what blocks take-off; a blocking item is tint + red
 * border with a Fix button, a caution item tint + orange border. Take off is the rail button (or the button below when
 * everything is ready).
 ****************************************************************************/
import QtQuick 2.12
import QGroundControl 1.0
import "."

SPanel {
    id: sheet
    property var vs
    signal takeoffRequested()

    width:  SimpleTheme.px(640)
    // grows with wrapped item details; SPanel body margins: top 130, bottom 24. Kept above the video PiP: longer lists
    // scroll (bug #41539)
    property real maxHeight: SimpleTheme.px(1080)
    height: Math.min(maxHeight, listCol.implicitHeight + SimpleTheme.px(154))
    title: qsTr("Pre-flight check")
    subtitle: vs.readyToTakeOff ? "" : qsTr("Fix the red items to take off")
    subtitleColor: SimpleTheme.warn

    // ST-07 (payload test 2026-11-20 #54): the FC PreArm text in plain words, under the item it is about (GPS texts under
    // GPS, not under Sensors). Unknown texts are shown without the "PreArm: " prefix.
    readonly property string _pa: vs.vehicle && vs.vehicle.prearmError ? String(vs.vehicle.prearmError).replace(/^PreArm:\s*/, "") : ""
    readonly property bool   _paGps: /GPS|GNSS|HDOP|Need Position|position estimate|waiting for home|EKF.*(origin|position)/i.test(_pa)
    function plainPrearm(t) {
        if (/Bad fix|GPS.*(no fix|not fixed)|waiting for 3D fix/i.test(t)) return qsTr("GPS has no good position yet. Wait in the open, away from buildings.")
        if (/HDOP|horiz.*(pos|accuracy)|GPS.*accuracy/i.test(t))           return qsTr("GPS position is not accurate enough yet. Wait a little.")
        if (/Need Position|position estimate|waiting for home|EKF/i.test(t)) return qsTr("The drone is still working out its position. Wait for GPS.")
        if (/Compass.*(calib|offsets)|mag.*calib/i.test(t))                 return qsTr("The compass needs calibrating (Vehicle setup › Sensors).")
        if (/Compass|mag field|magnet/i.test(t))                            return qsTr("The compass reading is off. Move away from metal or calibrate it.")
        if (/Accel.*calib|3D Accel/i.test(t))                               return qsTr("The accelerometer needs calibrating (Vehicle setup › Sensors).")
        if (/Accel|Gyro|INS|IMU/i.test(t))                                  return qsTr("Motion sensor (IMU) problem. Keep the drone still or restart it.")
        if (/Baro/i.test(t))                                                return qsTr("Barometer problem. Restart the drone.")
        if (/RC |Radio|Throttle/i.test(t))                                  return qsTr("The controller is not ready. Check the controller and its calibration.")
        if (/Batt/i.test(t))                                                return qsTr("The drone's battery check failed.")
        if (/Fence/i.test(t))                                               return qsTr("Geofence problem. Check Settings › Safety.")
        if (/Logging|SD card/i.test(t))                                 return qsTr("Flight log problem (SD card in the drone).")
        return t
    }

    readonly property var _items: [
        { ok: vs.connected, warn: false, title: qsTr("Drone connected"), detail: vs.connected ? qsTr("Radio link is working") : qsTr("Turn on the drone and the controller") },
        { ok: vs.gpsLock >= 3 && !(_paGps && !vs.sensorsOk), warn: vs.gpsLock >= 3 && vs.gpsQuality === qsTr("Weak"), title: qsTr("GPS"),
          detail: _paGps && !vs.sensorsOk ? plainPrearm(_pa)
                : vs.gpsLock >= 3 ? qsTr("%1 satellites · %2").arg(vs.gpsCount).arg(vs.gpsQuality) : qsTr("Waiting for GPS — move away from buildings and metal") },
        // no level from the drone is not a passed check (class 15, code review 7 cut V19-b): orange, check it yourself
        { ok: isNaN(vs.batteryPct) || vs.batteryPct > 30, warn: isNaN(vs.batteryPct) || vs.batteryPct <= 50, title: qsTr("Battery"),
          detail: isNaN(vs.batteryPct) ? qsTr("The drone does not report the battery level — check the battery yourself before take-off")
                // above the limit: the level (and the flight time the drone reports), as Figma S02; the limit only when it blocks (bug #41543)
                : vs.batteryPct <= 30 ? qsTr("%1 % — at least 30 % needed to take off").arg(Math.round(vs.batteryPct))
                : !isNaN(vs.batteryMinutes) ? qsTr("%1 % · enough for about %2 min").arg(Math.round(vs.batteryPct)).arg(vs.batteryMinutes)
                : qsTr("%1 %").arg(Math.round(vs.batteryPct)) },
        { ok: vs.sensorsOk || _paGps, warn: false, title: qsTr("Sensors (compass, IMU)"),
          detail: vs.sensorsOk || _paGps ? qsTr("All sensors healthy") : (_pa !== "" ? plainPrearm(_pa) : qsTr("A sensor needs attention")), fix: !vs.sensorsOk && !_paGps },
        { ok: vs.homeSet, warn: false, title: qsTr("Home point"), detail: vs.homeSet ? qsTr("Set at the take-off position") : qsTr("Set automatically once GPS is good") },
        { ok: !vs.ridAvailable || vs.ridGood, warn: !vs.ridAvailable, title: qsTr("Remote ID"),
          detail: !vs.ridAvailable ? qsTr("Not enabled on this tablet") : vs.ridGood ? qsTr("Broadcasting")
                : !vs.rid.commsGood ? qsTr("No Remote ID module found on the drone. If it is not required here, turn it off in Settings › Remote ID.")
                : (vs.rid.armStatusError !== "" ? vs.rid.armStatusError : qsTr("The Remote ID module is not ready")) },
        { ok: !vs.zoneBlocked, warn: vs.zoneCaution || (vs.zoneUnknown && (!vs.zoneHere || vs.zoneHere.zoneClass === 0)), title: qsTr("Flight zones"),
          detail: (!vs.zoneHere || vs.zoneHere.zoneClass === 0) && vs.zoneUnknown ? qsTr("No zone data loaded here — check the zones yourself")
                : !vs.zoneHere || vs.zoneHere.zoneClass === 0 ? qsTr("No restricted zone here")
                : vs.zoneBlocked ? qsTr("The drone is in a no-fly zone (%1). Move to another place to take off.").arg(vs.zoneHere.zoneName)
                : qsTr("The drone is in a zone that needs care (%1). Check that you may fly here.").arg(vs.zoneHere.zoneName) }
    ].concat(vs.tethered ? [
        { ok: vs.tetherPowerOk, warn: false, title: qsTr("Tether power"),
          detail: vs.tetherPowerOk ? qsTr("Ground unit on · %1 W").arg(Math.round(vs.tetherStation.powerWatts))
                : vs._tetherNoWatts ? qsTr("Power is on, but the station delivers 0 W — check its interlock, emergency stop and cable")
                : qsTr("%1 — turn the tether power on in the Payloads panel").arg(vs.tetherText) } ] : [])

    Flickable {
        anchors.fill: parent
        contentHeight: listCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
    Column {
        id: listCol
        width: parent.width
        spacing: SimpleTheme.px(8)
        Repeater {
            model: sheet._items
            Rectangle {
                width: parent.width
                height: Math.max(SimpleTheme.px(78), itemText.implicitHeight + SimpleTheme.px(20))   // long details wrap
                radius: SimpleTheme.px(8)
                color: modelData.ok ? (modelData.warn ? SimpleTheme.tint(SimpleTheme.warn) : SimpleTheme.surfaceRaised) : SimpleTheme.tint(SimpleTheme.danger)
                border.width: modelData.ok && !modelData.warn ? 0 : SimpleTheme.px(2)
                border.color: modelData.ok ? SimpleTheme.warn : SimpleTheme.danger
                SIcon {
                    id: ic
                    anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(18); anchors.verticalCenter: parent.verticalCenter
                    name: modelData.ok && !modelData.warn ? "check" : "warn"; size: 40
                    color: modelData.ok ? (modelData.warn ? SimpleTheme.warn : SimpleTheme.ok) : SimpleTheme.textDanger
                }
                Column {
                    id: itemText
                    anchors.left: ic.right; anchors.leftMargin: SimpleTheme.px(16)
                    anchors.right: fixBtn.visible ? fixBtn.left : parent.right; anchors.rightMargin: SimpleTheme.px(16)
                    anchors.verticalCenter: parent.verticalCenter
                    SText { width: parent.width; text: modelData.title; size: 26; medium: true }
                    SText { width: parent.width; text: modelData.detail; size: 20; color: SimpleTheme.textSecondary; wrapMode: Text.WordWrap }
                }
                SButton {
                    id: fixBtn
                    visible: !!modelData.fix
                    anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(12); anchors.verticalCenter: parent.verticalCenter
                    designHeight: 64; textSize: 24
                    kind: "danger"
                    text: qsTr("Fix")
                    onClicked: simpleRoot.requestAdvanced("setup")
                }
            }
        }
        Item { visible: vs.readyToTakeOff; width: 1; height: SimpleTheme.px(8) }
        SButton {
            visible: vs.readyToTakeOff
            width: parent.width
            kind: "primary"
            icon: "takeoff"
            enabled_: vs.readyToTakeOff
            text: vs.readyToTakeOff ? qsTr("Take off") : qsTr("Fix the red items to take off")
            onClicked: sheet.takeoffRequested()
        }
    }
    }
}
