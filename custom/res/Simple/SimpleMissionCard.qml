/****************************************************************************
 * AQGC Simple UI — S19 mission progress card (Figma v1.2 386:56756)
 * Shown under the status strip while a mission flies (Auto, not paused): plan name, waypoint i/n, progress bar and an
 * estimate of the time left from the plan time. Pause mission = the rail Pause; Skip opens S122 for the next item.
 * "Change altitude" is not offered (user 2026-11-16: S38 only where the classic showChangeAlt allows it).
 ****************************************************************************/
import QtQuick 2.12
import "."

Rectangle {
    id: card
    property var vs
    property var plan: globals.planMasterControllerFlyView
    signal pauseRequested()
    signal skipRequested(int seq)

    readonly property var  _mc:      plan ? plan.missionController : null
    readonly property int  current:  _mc ? _mc.currentMissionIndex : -1
    readonly property int  total:    _mc ? Math.max(0, _mc.missionItemCount - 1) : 0     // items without home (seq 0)
    readonly property real fraction: total > 0 && current > 0 ? Math.min(1, Math.max(0, (current - 1) / total)) : 0
    // Skip goes to the next map waypoint (an item with its own position), never to the next raw mission item: right
    // after a waypoint that is usually its own photo / gripper / speed command, which the drone would run where it is
    // (code review 7 #1). -1 = no waypoint left.
    readonly property int nextWaypoint: {
        var vi = _mc ? _mc.visualItems : null
        if (!vi || current < 1) return -1
        for (var i = 0; i < vi.count; i++) {
            var it = vi.get(i)
            if (it && it.specifiesCoordinate && !it.isStandaloneCoordinate && it.sequenceNumber > current) return it.sequenceNumber
        }
        return -1
    }
    readonly property string planName: {
        var f = plan ? String(plan.currentPlanFile) : ""
        if (f === "") return qsTr("Mission")
        f = f.split("/").pop().split("\\").pop()
        return f.replace(/\.plan$/i, "")
    }
    // the plan time scaled by the items still ahead (a rough estimate, hence ≈)
    readonly property int minutesLeft: {
        var t = _mc ? Number(_mc.missionTime) : 0
        if (!(t > 0) || total <= 0) return -1
        return Math.max(1, Math.ceil(t * (1 - fraction) / 60))
    }

    visible: !!vs && vs.missionActive && total > 0
    width: parent && parent.bannerWidth > 0 ? Math.min(SimpleTheme.px(880), parent.bannerWidth) : SimpleTheme.px(880)
    height: col.height + SimpleTheme.px(44)
    radius: SimpleTheme.px(12)
    color: SimpleTheme.withAlpha(SimpleTheme.surfaceGlass, 0.95)
    border.width: 1; border.color: SimpleTheme.lineSoft
    MouseArea { anchors.fill: parent }

    Column {
        id: col
        x: SimpleTheme.px(28); y: SimpleTheme.px(20); width: parent.width - SimpleTheme.px(56)
        spacing: SimpleTheme.px(12)
        Item {
            width: parent.width; height: SimpleTheme.px(40)
            SIcon { id: ic; name: "plan"; size: 40; color: SimpleTheme.info; anchors.verticalCenter: parent.verticalCenter }
            SText {
                objectName: "missionCardTitle"
                anchors.left: ic.right; anchors.leftMargin: SimpleTheme.px(14); anchors.right: pct.left; anchors.rightMargin: SimpleTheme.px(12)
                anchors.verticalCenter: parent.verticalCenter
                size: 30; bold: true; elide: Text.ElideRight
                text: qsTr("%1 · Waypoint %2/%3").arg(card.planName).arg(Math.max(0, card.current)).arg(card.total)
            }
            SText {
                id: pct
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                size: 28; bold: true; color: SimpleTheme.info
                text: Math.round(card.fraction * 100) + " %"
            }
        }
        Rectangle {
            width: parent.width; height: SimpleTheme.px(14); radius: height / 2
            color: SimpleTheme.surfaceControl
            Rectangle { width: parent.width * card.fraction; height: parent.height; radius: parent.radius; color: SimpleTheme.info }
        }
        SText {
            visible: card.minutesLeft > 0
            width: parent.width; size: 24; color: SimpleTheme.textSecondary; elide: Text.ElideRight
            text: qsTr("≈ %n min left", "", card.minutesLeft)
        }
        Row {
            spacing: SimpleTheme.px(14)
            SButton {
                objectName: "missionCardPause"
                designHeight: 80; text: qsTr("Pause mission")
                onClicked: card.pauseRequested()
            }
            SButton {
                objectName: "missionCardSkip"
                designHeight: 80; kind: "ghost"; text: qsTr("Skip")
                enabled_: card.nextWaypoint > 0
                onClicked: if (card.nextWaypoint > 0) card.skipRequested(card.nextWaypoint)
            }
        }
    }
}
