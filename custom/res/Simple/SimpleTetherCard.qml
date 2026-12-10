/****************************************************************************
 * AQGC Simple UI — S11 tether card (tether profile, top right left of the camera rail).
 * Values from the SAFE-T station (ElistairStationManager) and the drone battery (backup battery):
 *   Cable out    cableLength; the station protocol has no maximum length, so the reference is the station's
 *                length alarm (stationSettings.lengthAlarm, read on every connect until the station gives it;
 *                until then the value SimpleVehicleState kept for this station address)
 *   Tension      SAFE-T alarm state (no tension value is reported)
 *   Ground power powerOn / noPower;  Power powerWatts;  Spool temperature spoolTemperature
 ****************************************************************************/
import QtQuick 2.12
import QGroundControl 1.0
import "."

Rectangle {
    id: tc
    property var vs: null
    readonly property var  _st:   vs ? vs.tetherStation : null
    readonly property bool _mon:  !!_st && _st.hasMonitoring
    // hasMonitoring stays true once a frame came, until a disconnect / stop (also through noReply and link lost);
    // connected = monitoring + frame version confirmed + answering. powerOn alone is the app's own last command.
    // So the card shows station values only while the station answers (_confirmed), the same rule as the take-off
    // check (SimpleVehicleState tetherPowerOk) and the Payloads panel; high re-run H10, reviews 2026-12-09 (9)–(11)
    readonly property bool _confirmed: _mon && _st.connected
    readonly property bool stationAnswering: _confirmed
    // why not confirmed, in the Payloads panel's words (tetherStatus)
    readonly property string _unconfirmedText: _st && (_st.connected || _st.noReply) ? qsTr("No reply") : qsTr("Not connected")
    // live value, else the one SimpleVehicleState kept for this station (not readable in flight; review 2026-12-09 (13))
    // 0 or no value = unknown (review 2026-12-10 (14))
    // once the station answered a settings read in this connection its value counts: 0 = no alarm set = unknown, never
    // the value kept for this address (review 2026-12-10 (15) I1)
    readonly property bool _liveRead: !!_st && !!_st.stationSettings && _st.stationSettings.lengthAlarm !== undefined
    readonly property real _liveAlarm: _liveRead && Number(_st.stationSettings.lengthAlarm) > 0 ? Number(_st.stationSettings.lengthAlarm) : NaN
    readonly property real lengthAlarm: _liveRead ? _liveAlarm : vs && vs.tetherLengthAlarm > 0 ? Number(vs.tetherLengthAlarm) : NaN
    // the cable lock (Height +) and the "Cable near its limit" banner keep the LAST KNOWN cable length: a station that
    // stops answering must not unlock a climb at the limit (review 2026-12-09 (11), important)
    readonly property real cableRatio: _mon && isFinite(lengthAlarm) && lengthAlarm > 0 ? _st.cableLength / lengthAlarm : NaN

    // ask the station for its settings (length alarm) whenever it is connected without one: a reconnect or a changed
    // address clears them, and the cable lock needs the length alarm (review 2026-12-09 (12)); retried every 10 s
    // only when the station allows a read (ElistairStationManager _settingsInterlockReason): on the ground, motors off,
    // up to 200 W, Extended V1 frames; never for a card of another profile (review 2026-12-09 (13))
    readonly property bool _canRead: !!_st && !!vs && vs.tethered && !vs.armed && !vs.flying && _st.connected && !_st.settingsBusy
                                     && !_st.noPower && !_st.linkLost
                                     && !(_st.powerWatts > 200) && _st.activeFrameVersion === "Extended V1"
    // asks until the station itself gives the value: a kept one may be another station's at the same address or an
    // old one (review 2026-12-10 (14) #1)
    // and only until it answered once: an alarm of 0 is an answer too (no read every 10 s; review (15) I2)
    function _ask() { if (_canRead && !_liveRead) _st.readSettings() }
    Component.onCompleted: _ask()
    Connections { target: tc._st; function onConnectedChanged() { tc._ask() } }
    Timer { interval: 10000; repeat: true; running: tc._canRead && !tc._liveRead; onTriggered: tc._ask() }

    // power on but nothing delivered (an open interlock or e-stop delivers 0 W)
    // Height + in the tether panel: off at the cable limit and while the station does not answer (user 2026-12-09:
    // the cable state is unknown then; Height - and landing stay)
    readonly property bool heightUpBlocked: !_confirmed || (isFinite(cableRatio) && cableRatio >= 0.9)
    // why: the S38 altitude sheet and Go here refuse a climb with this text too (review 2026-12-09 (12))
    readonly property string heightUpBlockKind: !_confirmed ? "silent" : heightUpBlocked ? "cable" : ""
    readonly property string heightUpReason: heightUpBlockKind === "silent" ? qsTr("Climbing is off: the tether station does not answer.")
                                           : heightUpBlockKind === "cable" ? qsTr("Climbing is off: the tether cable is near its limit.") : ""
    readonly property bool _noWatts: _confirmed && !_st.noPower && _st.powerOn && !(_st.powerWatts > 0)
    function row(label, value, level) { return { l: label, v: value, c: level } }
    readonly property var rows: !_st ? [] : [
        row(qsTr("Cable out"), !_confirmed ? "—" : Number(_st.cableLength).toFixed(0) + " m / " + (isFinite(lengthAlarm) ? qsTr("alarm %1 m").arg(Math.round(lengthAlarm)) : qsTr("limit unknown")),
            !_confirmed ? "" : !isFinite(lengthAlarm) || (isFinite(cableRatio) && cableRatio >= 0.9) ? "warn" : ""),   // unknown limit = no cable lock: caution
        row(qsTr("Tension"), _mon && _st.alarmActive ? qsTr("Alarm") : !_confirmed ? "—" : qsTr("Normal"),        // a known alarm is never hidden
            _mon && _st.alarmActive ? "danger" : !_confirmed ? "" : "ok"),
        row(qsTr("Ground power"), _st.noPower ? qsTr("Lost") : !_st.powerOn ? qsTr("Off") : !_confirmed ? _unconfirmedText : _noWatts ? qsTr("On · 0 W delivered") : qsTr("On"),
            _st.noPower || _noWatts ? "danger" : _st.powerOn && _confirmed ? "ok" : "warn"),
        row(qsTr("Backup battery"), isNaN(vs.batteryPct) ? "—" : Math.round(vs.batteryPct) + " %" + (/[1-9]/.test(vs.batteryTime) ? " · ≈ " + vs.batteryTime : ""),
            !isNaN(vs.batteryPct) && vs.batteryPct <= 15 ? "danger" : !isNaN(vs.batteryPct) && vs.batteryPct <= 30 ? "warn" : "ok"),
        row(qsTr("Power"), !_confirmed ? "—" : Math.round(_st.powerWatts).toString() + " W", ""),
        row(qsTr("Spool temperature"), !_confirmed ? "—" : Math.round(_st.spoolTemperature) + " °C", "")
    ]
    // a known danger (alarm, no ground power) says "Check" before "No reply" / "No data"
    readonly property string chipText: !_st ? "" : _st.linkLost ? qsTr("Station lost") : statusLevel === "danger" ? qsTr("Check")
                                     : !_mon ? qsTr("No data") : !_confirmed ? qsTr("No reply")
                                     : statusLevel === "warn" ? qsTr("Caution") : qsTr("Normal")
    readonly property string statusLevel: !_st ? "off" : _st.noPower || (_mon && _st.alarmActive) || _st.linkLost || _noWatts ? "danger"
                                        : isFinite(cableRatio) && cableRatio >= 0.9 ? "warn" : _confirmed ? "ok" : _mon ? "warn" : "off"

    width:  SimpleTheme.px(560)
    height: col.height + SimpleTheme.px(40)
    radius: SimpleTheme.px(16)
    color:  SimpleTheme.withAlpha(SimpleTheme.surfaceGlass, 0.95)
    border.width: tc.statusLevel === "danger" ? SimpleTheme.px(3) : SimpleTheme.px(1)
    border.color: tc.statusLevel === "danger" ? SimpleTheme.danger : SimpleTheme.line
    MouseArea { anchors.fill: parent }

    Column {
        id: col
        x: SimpleTheme.px(24); y: SimpleTheme.px(20)
        width: parent.width - SimpleTheme.px(48)
        spacing: SimpleTheme.px(8)
        Item {
            width: parent.width; height: SimpleTheme.px(64)
            Rectangle {
                id: ib; width: SimpleTheme.px(60); height: width; radius: SimpleTheme.px(12); color: SimpleTheme.surfaceControl
                anchors.verticalCenter: parent.verticalCenter
                SIcon { anchors.centerIn: parent; name: "tether"; size: 36 }
            }
            SText { anchors.left: ib.right; anchors.leftMargin: SimpleTheme.px(16); anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Tether"); size: 30; bold: true }
            Rectangle {
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                height: SimpleTheme.px(44); radius: SimpleTheme.px(12); width: st.implicitWidth + SimpleTheme.px(28)
                color: tc.statusLevel === "ok" ? SimpleTheme.ok : tc.statusLevel === "warn" ? SimpleTheme.warn
                     : tc.statusLevel === "danger" ? SimpleTheme.danger : SimpleTheme.surfaceControl
                SText { id: st; anchors.centerIn: parent; size: 22; medium: true
                        color: tc.statusLevel === "ok" || tc.statusLevel === "warn" ? SimpleTheme.bgBase : SimpleTheme.textPrimary
                        text: tc.chipText }
            }
        }
        Repeater {
            model: tc.rows
            Item {
                width: col.width; height: SimpleTheme.px(42)
                SText { anchors.verticalCenter: parent.verticalCenter; text: modelData.l; size: 24; color: SimpleTheme.textSecondary }
                SText {
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    text: modelData.v; size: 26; medium: true
                    color: modelData.c === "danger" ? SimpleTheme.textDanger : modelData.c === "warn" ? SimpleTheme.warn
                         : modelData.c === "ok" ? SimpleTheme.ok : SimpleTheme.textPrimary
                }
            }
        }
    }
}
