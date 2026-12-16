/****************************************************************************
 * AQGC Simple UI — S91 Mission complete / S92 Mission not finished (Figma 165:43128, 165:44101, 2026-11-18).
 * Replaces the classic "Flight Plan complete" popup (FlyViewMissionCompleteDialog, hidden in Simple mode) with the
 * same trigger: the drone flew in mission mode while armed and is now disarmed. A moment after the disarm the classic
 * GuidedActionsController.showResumeMission tells whether the mission ended early (S92) or not (S91).
 * Values are taken at the disarm: flight time, flight distance, photos (missionImageCount, else camera trigger
 * points), battery % at arm → disarm, the drone's last warning (why it came back), "flight log saved" (telemetrySave).
 * Done keeps the mission on the drone; Remove = missionController.removeAllFromVehicle() only: the fence (My zones
 * "do not enter" polygons) and rally points stay on the drone (code review round 4 #3); Continue from waypoint N =
 * actionResumeMission (rebuilds the mission from the last waypoint flown and uploads it). Arming again closes it.
 * Disarmed in the air (emergency stop, crash: still flying at the disarm, or 2 m lower 1.5 s after it; a landing on
 * a roof above home does not drop) is never "complete": S92 with a warning; Continue is offered only when the
 * classic resume rule allows it (SITL check 2026-12-04).
 ****************************************************************************/
import QtQuick 2.12
import QGroundControl 1.0
import "."

Rectangle {
    id: mr
    property var vs                                   // SimpleVehicleState
    property var guided: globals.guidedControllerFlyView
    property var plan:   globals.planMasterControllerFlyView
    signal toast(string text)

    // tracking (same rule as the classic dialog)
    property bool  _wasArmed: false
    property bool  _wasInMission: false
    property real  _battAtArm: NaN
    // result
    property bool   shown: false
    property bool   finished: true
    property int    resumeIndex: 0
    property int    itemCount: 0
    property string flightTime: ""
    property string distance: ""
    property int    photos: -1
    property real   battStart: NaN
    property real   battEnd: NaN
    property string reason: ""
    property bool   resumed: false                    // the drone confirmed the shortened mission (resumeMissionReady)
    // Continue builds and uploads the shortened mission: "Ready" only after the drone took it, failures are shown and
    // Continue stays for a retry (code review 2026-12-04: Ready was shown before the upload, failures went to a hidden dialog)
    property bool   resuming: false
    property bool   resumeFailed: false
    // user 2026-12-09: no Continue while the drone is on the tether / the station does not answer (vs.tetherMissionBlock)
    readonly property string _tetherBlock: vs && vs.tetherMissionBlock ? vs.tetherMissionBlock : ""
    Connections {
        target: mr.plan ? mr.plan.missionController : null
        enabled: mr.resuming
        function onResumeMissionReady() { resumeTimeout.stop(); mr.resuming = false; mr.resumed = true }
        function onResumeMissionUploadFail() { resumeTimeout.stop(); mr.resuming = false; mr.resumeFailed = true }
    }
    // generateResumeMission returns without a signal during a transfer or with a jump in the mission
    Timer { id: resumeTimeout; interval: 20000; onTriggered: if (mr.resuming) { mr.resuming = false; mr.resumeFailed = true } }
    // Remove: "removed" only when the drone confirms the delete (code review 10 #35: the toast came at once, and a delete
    // refused while the plan was syncing was dropped without a word; Start mission then flew the old route)
    property bool   removing: false
    signal toastLevel(string text, string level)
    Timer { id: removeTimeout; interval: 20000
            onTriggered: if (mr.removing) { mr.removing = false; mr.toastLevel(qsTr("The drone did not confirm the delete. The mission may still be on it — check the connection and remove it again."), "danger") } }
    Connections {
        target: mr.plan ? mr.plan.missionController : null
        function onRemoveAllFromVehicleFinished(error) {
            if (!mr.removing) return
            mr.removing = false
            removeTimeout.stop()
            if (error) mr.toastLevel(qsTr("The drone did not delete the mission. It is still on the drone — remove it again."), "danger")
            else { mr.shown = false; mr.toast(qsTr("Mission removed from the drone")) }
        }
    }
    property bool   canResume: false                  // classic showResumeMission at the decision
    // checked again now: a battery swap / reboot can clear the drone's mission (MIS_OPTIONS 1) or a re-read can move the
    // resume point after the decision, so Continue needs the live showResumeMission at the same waypoint (round 5 #13)
    readonly property bool resumeNow: !!guided && guided.showResumeMission && guided._resumeMissionIndex === resumeIndex
    readonly property bool _reading: !!guided && guided._missionSyncInProgress
    property bool   stoppedInAir: false               // disarmed in the air (emergency stop, crash)
    property real   _altAtDisarm: NaN
    readonly property bool logSaved: !!QGroundControl.settingsManager.appSettings.telemetrySave.rawValue
    readonly property string planName: {
        var f = plan ? String(plan.currentPlanFile) : ""
        if (f === "") return qsTr("Mission")
        f = f.split("/").pop().split("\\").pop()
        return f.replace(/\.plan$/i, "")
    }

    readonly property bool _armed: !!vs && vs.armed
    readonly property bool _inMission: !!vs && vs.present && vs.vehicle.flightMode === vs.vehicle.missionFlightMode
    on_ArmedChanged: {
        if (_armed) {
            decide.stop()                              // armed again within 1.5 s: no card for the last disarm
            _wasArmed = true; _wasInMission = _inMission; _battAtArm = vs.batteryPct
            shown = false; resumed = false; resuming = false; resumeFailed = false
        } else if (_wasArmed) {
            if (_wasInMission && plan && plan.missionController.containsItems) {
                var ft = String(vs.vehicle.getFact("flightTime").valueString)
                flightTime = /^00:\d\d:\d\d$/.test(ft) ? ft.substring(3) : ft          // mm:ss under an hour (Figma)
                distance = vs.vehicle.flightDistance.valueString + " " + vs.vehicle.flightDistance.units
                photos = vs.vehicle.missionImageCount >= 0 ? vs.vehicle.missionImageCount : vs.vehicle.cameraTriggerPoints.count
                battStart = _battAtArm; battEnd = vs.batteryPct
                reason = vs.recentReason
                // flying is taken at the disarm itself; the fall is checked when the card is decided (1.5 s later)
                stoppedInAir = vs.flying
                _altAtDisarm = Number(vs.vehicle.altitudeRelative.rawValue)
                decide.restart()                       // showResumeMission settles a moment after the disarm
            }
            _wasArmed = false; _wasInMission = false
        }
    }
    on_InMissionChanged: if (_inMission && _armed) _wasInMission = true
    Timer {
        id: decide
        interval: 1500
        onTriggered: {
            var alt = mr.vs && mr.vs.present ? Number(mr.vs.vehicle.altitudeRelative.rawValue) : NaN
            if (!isNaN(alt) && !isNaN(mr._altAtDisarm) && alt < mr._altAtDisarm - 2) mr.stoppedInAir = true
            if (mr.stoppedInAir) mr.reason = qsTr("The motors stopped in the air (emergency stop or crash). Check the drone before the next flight.")
            mr.canResume = !!(mr.guided && mr.guided.showResumeMission)
            mr.finished = !mr.canResume && !mr.stoppedInAir
            mr.resumeIndex = mr.guided ? mr.guided._resumeMissionIndex : 0
            mr.itemCount = mr.plan ? mr.plan.missionController.missionItemCount : 0
            mr.shown = true
        }
    }
    Connections {
        target: mr.vs ? mr.vs.vehicle : null
        ignoreUnknownSignals: true
        function onMissionImageCountChanged(n) { if (mr.shown && n >= 0) mr.photos = n }   // counted a moment after the end
    }

    visible: shown
    // narrower when the banner column is narrowed by a right panel (code review 2026-11-21, bug #28587)
    width: parent && parent.bannerWidth > 0 ? Math.min(SimpleTheme.px(1000), parent.bannerWidth) : SimpleTheme.px(1000)
    // narrow (next to a panel on a 4:3 screen): the four values go 2 × 2 and the buttons one under the other
    readonly property bool _narrow: width < SimpleTheme.px(760)
    height: col.height + SimpleTheme.px(48)
    radius: SimpleTheme.px(16)
    color: SimpleTheme.withAlpha(SimpleTheme.surfaceGlass, 0.95)
    border.width: SimpleTheme.px(2); border.color: SimpleTheme.line
    MouseArea { anchors.fill: parent }

    Column {
        id: col
        x: SimpleTheme.px(28); y: SimpleTheme.px(24); width: parent.width - SimpleTheme.px(56)
        spacing: SimpleTheme.px(16)
        Item {
            width: parent.width; height: SimpleTheme.px(60)
            Rectangle {
                id: dot
                width: SimpleTheme.px(52); height: width; radius: width / 2; anchors.verticalCenter: parent.verticalCenter
                color: SimpleTheme.withAlpha(mr.finished ? SimpleTheme.ok : SimpleTheme.warn, 0.22)
                SIcon { anchors.centerIn: parent; name: mr.finished ? "check" : "warn"; size: 32; color: mr.finished ? SimpleTheme.ok : SimpleTheme.warn }
            }
            Column {
                anchors.left: dot.right; anchors.leftMargin: SimpleTheme.px(16); anchors.right: pct.left; anchors.rightMargin: SimpleTheme.px(16)
                anchors.verticalCenter: parent.verticalCenter
                SText { text: mr.finished ? qsTr("Mission complete") : qsTr("Mission not finished"); size: 32; bold: true }
                SText { width: parent.width; size: 22; color: SimpleTheme.textSecondary; elide: Text.ElideRight
                        text: mr.finished || mr.resumeIndex <= 0 ? mr.planName
                            : qsTr("%1 · stopped after waypoint %2").arg(mr.planName).arg(mr.resumeIndex) }
            }
            SText { id: pct; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; size: 30; bold: true
                    color: mr.finished ? SimpleTheme.ok : SimpleTheme.warn
                    text: mr.finished ? "100 %" : (mr.itemCount > 1 && mr.resumeIndex > 0 ? Math.round(100 * mr.resumeIndex / (mr.itemCount - 1)) + " %" : "") }
        }
        SNotice { visible: !mr.finished && mr.reason !== ""; level: "warn"; text: mr.reason }
        Flow {
            width: parent.width
            spacing: SimpleTheme.px(12)
            Repeater {
                model: [
                    { l: qsTr("FLIGHT TIME"), v: mr.flightTime, u: "" },
                    { l: qsTr("DISTANCE"),    v: mr.distance,   u: "" },
                    { l: qsTr("PHOTOS"),      v: mr.photos >= 0 ? String(mr.photos) : "—", u: "" },
                    { l: qsTr("BATTERY"),     v: isNaN(mr.battStart) || isNaN(mr.battEnd) ? "—" : Math.round(mr.battStart) + " → " + Math.round(mr.battEnd), u: isNaN(mr.battEnd) ? "" : "%" }
                ]
                Rectangle {
                    // floor: a Flow wraps when the widths add up to a hair more than its own width
                    width: Math.floor(mr._narrow ? (col.width - SimpleTheme.px(12)) / 2 : (col.width - 3 * SimpleTheme.px(12)) / 4)
                    height: SimpleTheme.px(90); radius: SimpleTheme.px(16)
                    color: SimpleTheme.surfaceRaised
                    Column {
                        x: SimpleTheme.px(18); anchors.verticalCenter: parent.verticalCenter
                        SText { text: modelData.l; size: 18; medium: true; color: SimpleTheme.textSecondary }
                        Row {
                            spacing: SimpleTheme.px(6)
                            SText { text: modelData.v; size: 34; bold: true }
                            SText { text: modelData.u; size: 20; color: SimpleTheme.textSecondary; y: SimpleTheme.px(14) }
                        }
                    }
                }
            }
        }
        SText {
            objectName: "missionNote"
            width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textSecondary
            text: (mr.logSaved ? qsTr("Flight log saved.") + " " : "")
                + (mr.resumed ? qsTr("Ready: the next flight starts at waypoint %1.").arg(mr.resumeIndex)
                   : mr.resuming ? qsTr("Sending the rest of the mission to the drone…")
                   : mr.resumeFailed ? qsTr("The drone did not take the rest of the mission. Check the connection and tap Continue again.")
                   : mr.finished || !mr.canResume ? qsTr("The mission stays on the drone: Start mission flies it again.")
                   : mr._tetherBlock !== "" ? mr._tetherBlock
                   : mr._reading ? qsTr("Reading the drone's mission…")
                   : !mr.resumeNow && !!mr.vs && mr.vs.connected
                     ? qsTr("The drone's mission changed after the stop (battery change or restart). Open the mission again to fly it.")
                   : qsTr("Next flight can continue from waypoint %1 (photos already taken are kept).").arg(mr.resumeIndex))
        }
        // three buttons share the card: long labels (Continue from waypoint N, translations) shrink to 80 % before
        // they are cut (bug #41527)
        Flow {
            width: parent.width
            spacing: SimpleTheme.px(12)
            readonly property real _w: Math.floor(mr._narrow ? col.width
                                     : mr.finished || mr.resumed || !mr.canResume ? (col.width - SimpleTheme.px(12)) / 2 : (col.width - 2 * SimpleTheme.px(12)) / 3)
            SButton {
                objectName: "missionRemove"
                visible: mr.vs && mr.vs.connected
                width: parent._w; designHeight: 72; textSize: 24; fitMin: 0.8; kind: "danger"; icon: "trash"
                text: mr.removing ? qsTr("Removing…") : mr.finished ? qsTr("Remove mission from drone") : qsTr("Remove from drone")
                enabled_: !mr.removing
                onClicked: {
                    if (mr.removing) return
                    var mc = mr.plan.missionController
                    // the core refuses a delete while the mission is being sent or read: say so (code review 10 #35)
                    if (mc.syncInProgress) { mr.toastLevel(qsTr("The drone is still sending or reading its mission. Remove it again in a moment."), "warn"); return }
                    // the mission only: PlanMasterController.removeAllFromVehicle() would also clear the fence
                    // (no-entry zones) and the rally points the drone returns to
                    mr.removing = true
                    removeTimeout.restart()
                    mc.removeAllFromVehicle()
                }
            }
            SButton {
                objectName: "missionKeep"
                visible: !mr.finished && !mr.resumed && mr.canResume
                width: parent._w; designHeight: 72; textSize: 24; fitMin: 0.8
                text: qsTr("Keep as is"); onClicked: mr.shown = false
            }
            SButton {
                objectName: "missionDone"
                width: parent._w; designHeight: 72; textSize: 24; fitMin: 0.8; kind: "outline"   // Figma S91 / S92: outlined (bug #41564)
                readonly property bool _close: mr.finished || mr.resumed || !mr.canResume
                icon: _close ? "" : "plan"
                text: _close ? qsTr("Done") : qsTr("Continue from waypoint %1").arg(mr.resumeIndex)
                // not while sending, not without a link, not when the drone's mission changed since the decision
                enabled_: _close || (!mr.resuming && !!mr.vs && mr.vs.connected && mr.resumeNow && !mr._tetherBlock)
                onClicked: {
                    if (_close) { mr.shown = false; return }
                    if (!mr.resumeNow || mr._tetherBlock) return
                    mr.resumeFailed = false
                    mr.resuming = true
                    resumeTimeout.restart()
                    mr.guided.executeAction(mr.guided.actionResumeMission, null, null)
                }
            }
        }
    }
}
