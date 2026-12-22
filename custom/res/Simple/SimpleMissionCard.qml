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
    signal skipRequested(int seq)

    readonly property var  _mc:      plan ? plan.missionController : null
    readonly property int  current:  _mc ? _mc.currentMissionIndex : -1
    readonly property int  total:    _mc ? Math.max(0, _mc.missionItemCount - 1) : 0     // items without home (seq 0)
    // Items done + the share of the leg flown to the current item (user 2026-12-22: the % moved only at each waypoint).
    // The leg = previous map position → the current item's position; the drone reports the distance still to go
    // (distanceToNextWP, NAV_CONTROLLER_OUTPUT). Inside a scan (survey / corridor / structure) or for a command without
    // a position the leg share is 0, as before.
    readonly property real legShare: {
        var vi = _mc ? _mc.visualItems : null
        var veh = vs ? vs.vehicle : null
        if (!vi || !veh || !veh.distanceToNextWP || current < 1) return 0
        var togo = Number(veh.distanceToNextWP.rawValue)
        if (!isFinite(togo) || togo < 0) return 0
        var target = null, from = null
        for (var i = 0; i < vi.count; i++) {
            var it = vi.get(i)
            if (!it) continue
            if (it.sequenceNumber === current) {
                if (it.isSimpleItem && it.specifiesCoordinate && it.coordinate && it.coordinate.isValid) target = it.coordinate
                break
            }
            if (it.sequenceNumber > current) break
            if (it.specifiesCoordinate && !it.isStandaloneCoordinate) {
                var c = it.exitCoordinate && it.exitCoordinate.isValid ? it.exitCoordinate : it.coordinate
                if (c && c.isValid) from = c
            }
        }
        if (!target || !from) return 0
        var leg = from.distanceTo(target)
        if (!(leg > 1)) return 0
        return Math.min(1, Math.max(0, 1 - togo / leg))
    }
    readonly property real fraction: total > 0 && current > 0 ? Math.min(1, Math.max(0, (current - 1 + legShare) / total)) : 0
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

    property bool menuOpen: false
    onVisibleChanged: if (!visible) menuOpen = false
    Timer { id: menuTimer; interval: 8000; running: card.menuOpen; onTriggered: card.menuOpen = false }

    visible: !!vs && vs.missionActive && total > 0
    width: parent && parent.bannerWidth > 0 ? parent.bannerWidth : SimpleTheme.px(760)
    readonly property real _rowH: SimpleTheme.px(64)
    height: _rowH + (menuOpen ? menu.height + SimpleTheme.px(10) : 0)
    radius: SimpleTheme.px(14)
    color: SimpleTheme.withAlpha(SimpleTheme.surfaceGlass, 0.95)
    border.width: 1; border.color: SimpleTheme.lineSoft
    MouseArea { objectName: "missionCardArea"; anchors.fill: parent; onClicked: card.menuOpen = !card.menuOpen }

    Item {
        id: row
        x: SimpleTheme.px(18); width: parent.width - SimpleTheme.px(32); height: card._rowH
        SIcon { id: ic; name: "plan"; size: 30; color: SimpleTheme.info; anchors.verticalCenter: parent.verticalCenter }
        SText {
            objectName: "missionCardTitle"
            anchors.left: ic.right; anchors.leftMargin: SimpleTheme.px(12)
            anchors.right: bar.left; anchors.rightMargin: SimpleTheme.px(14)
            anchors.verticalCenter: parent.verticalCenter
            size: 26; bold: true; elide: Text.ElideRight; maximumLineCount: 1; wrapMode: Text.NoWrap
            text: qsTr("%1 · Waypoint %2/%3").arg(card.planName).arg(Math.max(0, card.current)).arg(card.total)
        }
        Rectangle {
            id: bar
            anchors.right: pct.left; anchors.rightMargin: SimpleTheme.px(10); anchors.verticalCenter: parent.verticalCenter
            width: SimpleTheme.px(120); height: SimpleTheme.px(8); radius: height / 2
            color: SimpleTheme.surfaceControl
            Rectangle { width: parent.width * card.fraction; height: parent.height; radius: parent.radius; color: SimpleTheme.info }
        }
        SText {
            id: pct
            anchors.right: mins.visible ? mins.left : chev.left; anchors.rightMargin: SimpleTheme.px(12)
            anchors.verticalCenter: parent.verticalCenter
            size: 24; bold: true; color: SimpleTheme.info
            text: Math.round(card.fraction * 100) + " %"
        }
        SText {
            id: mins
            objectName: "missionCardMinutes"
            visible: card.minutesLeft > 0
            anchors.right: chev.left; anchors.rightMargin: SimpleTheme.px(10); anchors.verticalCenter: parent.verticalCenter
            size: 24; color: SimpleTheme.textSecondary
            text: qsTr("≈ %n min", "", card.minutesLeft)
        }
        SIcon {
            id: chev
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            name: "chevron"; size: 26; color: SimpleTheme.textSecondary
            rotation: card.menuOpen ? -90 : 90
        }
    }
    // the strip's menu: Skip only (pausing is the rail Pause)
    Row {
        id: menu
        visible: card.menuOpen
        x: SimpleTheme.px(60); y: card._rowH
        spacing: SimpleTheme.px(12)
        SButton {
            objectName: "missionCardSkip"
            designHeight: 52; textSize: 24; kind: "ghost"; icon: "chevron"
            text: qsTr("Skip")
            enabled_: card.nextWaypoint > 0
            onClicked: { if (card.nextWaypoint > 0) { card.menuOpen = false; card.skipRequested(card.nextWaypoint) } }
        }
    }
}
