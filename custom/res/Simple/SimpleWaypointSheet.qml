/****************************************************************************
 * AQGC Simple UI — S122 fly from a waypoint (classic: tap a mission item → "Set waypoint")
 * Opened by a tap on a numbered mission item on the fly map, or by Skip on the S19 mission card. Only while a mission
 * flies or is paused in flight: on the ground an ArduCopter mission must start with its take-off.
 * Slide to confirm sends MISSION_SET_CURRENT through GuidedActionsController.actionSetWaypoint.
 ****************************************************************************/
import QtQuick 2.12
import "."

SPanel {
    id: sheet
    property int  seq:       -1        // the chosen mission item
    property int  current:   -1        // the item the drone flies to now
    property bool inMission: false     // false: paused in a mission (Resume continues from seq)
    signal confirmed(int seq)

    readonly property bool _same:   inMission && seq === current
    readonly property bool _ahead:  seq > current
    readonly property string _skipped: {
        if (!_ahead || current < 1) return ""
        var a = current, b = seq - 1
        if (b < a) return ""
        return a === b ? qsTr("Waypoint %1 is skipped (no photos there).").arg(a)
                       : qsTr("Waypoints %1 – %2 are skipped (no photos there).").arg(a).arg(b)
    }

    width:  SimpleTheme.px(980)
    height: col.implicitHeight + SimpleTheme.px(136)
    title:  qsTr("Fly from waypoint %1").arg(seq)
    titleIcon: "pin"
    onVisibleChanged: if (visible) slider.reset()
    onSeqChanged: slider.reset()

    Column {
        id: col
        anchors.left: parent.left; anchors.right: parent.right
        spacing: SimpleTheme.px(20)
        Row {
            width: parent.width
            spacing: SimpleTheme.px(12)
            SIcon { name: "info"; size: 28; color: SimpleTheme.textSecondary }
            SText {
                objectName: "wpText"
                width: parent.width - SimpleTheme.px(40)
                wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textSecondary
                text: sheet._same ? qsTr("The drone is already flying to waypoint %1.").arg(sheet.seq)
                    : !sheet.inMission ? qsTr("Resume mission continues from waypoint %1.").arg(sheet.seq)
                    : sheet._ahead ? [qsTr("The drone flies to waypoint %1 now and continues the mission.").arg(sheet.seq), sheet._skipped]
                                     .filter(function(t) { return t !== "" }).join(" ")
                    : qsTr("The drone flies back to waypoint %1 now and flies the mission again from there.").arg(sheet.seq)
            }
        }
        SSlideConfirm {
            id: slider
            objectName: "wpSlide"
            width: parent.width
            enabled: !sheet._same && sheet.seq >= 1
            text: sheet.inMission ? qsTr("Slide to fly to waypoint %1").arg(sheet.seq) : qsTr("Slide to continue from waypoint %1").arg(sheet.seq)
            onConfirmed: sheet.confirmed(sheet.seq)
        }
    }
}
