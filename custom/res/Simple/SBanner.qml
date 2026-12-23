/****************************************************************************
 * AQGC Simple UI — fly-screen alert row (Figma v1.2 rule §8-A, Tuleap task 44648)
 *
 * Compact row, 72 high: status icon 34 + title on one line (26 Bold, elided, never wrapped) + ⌄ when there is a detail
 * + at most one button (52 high) or the hold button. The detail is hidden: a tap on the row shows it (22, up to two
 * lines); it hides again after 10 s or on a second tap. A decision alert (more than one choice: the drone waits for the
 * pilot, S36 obstacle stop) shows its choices from the start on a row under the title.
 * Colours as v1.2 §8: dark panel + status tint + 2 px status border, white text, only the icon in the status colour.
 ****************************************************************************/
import QtQuick 2.12
import "."

Rectangle {
    id: bn
    property string level:      "warn"   // warn | danger | info | ok (check result)
    property string icon:       "warn"
    property string title:      ""
    property string detail:     ""
    property string actionText: ""
    property var    actions:    []      // several choices (S36 obstacle: Go around · Return home · Hold here); mainIndex = the main one
    property int    mainIndex:  0       // which of `actions` is the main button (filled); the others are outlined
    property string holdText:   ""      // hold-to-run action (S102: hold to stop the LiDAR)
    property bool   tinted:     true    // false: dark panel without the status tint (Figma v1.2 S34 pause row)
    property bool   runAction:  false   // the action is the screen's run button: filled green (Figma S34 "Resume mission")
    signal action()
    signal held()
    signal actionAt(int index)
    // Fly-screen banners set `show` (their own state), not `visible`: `visible` reads false while the fly overlay is hidden
    // (full-screen video), `show` does not, so a banner that appears can end full screen (round 10 backlog item 6)
    property bool   show:       true
    // the alert stack (SimpleFlyOverlay) places at most two rows; the others stay `show` but get inStack false and are
    // listed in the "+N alerts" chip and the messages panel
    property bool   inStack:    true
    visible: show && inStack
    signal appeared()              // shown, or turned to danger while shown (battery 30 -> 20 %, link weak -> very weak)
    property double shownAt:    0  // when it appeared: the stack orders rows of one level oldest first
    onShowChanged: { if (show) { shownAt = Date.now(); expanded = false; expired = false; appeared() } }
    onLevelChanged: { if (level !== "info") expired = false; if (show && level === "danger") appeared() }
    // an info row leaves the stack after 8 s (it stays listed in the messages panel while `show`)
    property bool   expired:    false
    // what the alert is about (e.g. which zone), not its changing numbers: a new key brings a closed or expired row
    // back while `show` stays true (code review high of PR #394)
    property string key:        ""
    onKeyChanged: if (show) { expired = false; expanded = false }
    // counted only while the row is on screen; a row with buttons waits for the pilot and never expires
    Timer { interval: 8000; running: bn.show && bn.inStack && bn.level === "info" && !bn.expired && !bn.expanded && !bn.hasControls
            onTriggered: bn.expired = true }
    Component.onCompleted: if (show) shownAt = Date.now()

    // ---- detail shown on tap; hidden again after 10 s
    property bool   expanded:   false
    readonly property bool decision: actions.length > 1
    readonly property bool _hasDetail: detail !== ""
    readonly property bool _detailShown: _hasDetail && expanded
    onExpandedChanged: if (expanded) collapseTimer.restart(); else collapseTimer.stop()
    on_HasDetailChanged: if (!_hasDetail) expanded = false
    Timer { id: collapseTimer; interval: 10000; onTriggered: bn.expanded = false }

    // the stack gives the width (bannerWidth = min(760, free room)); alone: 760
    width: parent && parent.bannerWidth > 0 ? parent.bannerWidth : SimpleTheme.px(760)

    readonly property string _oneText: actionText !== "" ? actionText : actions.length === 1 ? actions[0] : ""
    // the controls stay on the title line when they leave at least 240 px for the title, else they go on a row under it
    readonly property real _fixedW: SimpleTheme.px(20 + 34 + 14 + 16) + (_hasDetail ? SimpleTheme.px(40) : 0)
    readonly property bool _hasCtl: decision || _oneText !== "" || holdText !== ""
    // a row with buttons (choices, an action, hold) is always kept in the stack (SimpleFlyRules.stackPick)
    readonly property bool hasControls: _hasCtl
    // Figma v1.2 §8-A 6 (task 44648): the pilot may close a warn row; it then waits in the messages panel ("Active
    // alerts", as an expired info row) until the condition clears and comes back (show / level change resets it).
    // Danger rows and rows with buttons (a decision the drone waits for) have no close.
    readonly property bool closable: level === "warn" && !_hasCtl
    // right end of the title line for the title and the chevron (left of the close button)
    readonly property real _lineRight: closable ? closeBtn.x : width - SimpleTheme.px(16)
    readonly property bool _ctlInline: _hasCtl && !decision && width - _fixedW - ctl.implicitWidth - SimpleTheme.px(10) >= SimpleTheme.px(240)
    readonly property bool _ctlBelow: _hasCtl && !_ctlInline

    readonly property real _rowH: SimpleTheme.px(72)
    readonly property real _detailH: _detailShown ? detailText.height + SimpleTheme.px(12) : 0
    height: _rowH + _detailH + (_ctlBelow ? ctl.height + SimpleTheme.px(14) : 0)
    radius: SimpleTheme.px(14)
    readonly property color _c: level === "danger" ? SimpleTheme.danger : level === "warn" ? SimpleTheme.warn
                              : level === "ok" ? SimpleTheme.ok : SimpleTheme.info
    color:  SimpleTheme.surfaceGlass
    border.width: SimpleTheme.px(2); border.color: _c
    readonly property color _fg: SimpleTheme.textPrimary

    Rectangle { visible: bn.tinted; anchors.fill: parent; radius: parent.radius; color: SimpleTheme.tint(bn._c) }
    // a tap on the row shows / hides the detail (the buttons take their own taps)
    MouseArea {
        objectName: "bannerRowArea"
        anchors.fill: parent
        onClicked: if (bn._hasDetail) bn.expanded = !bn.expanded
    }

    SIcon {
        id: ic
        x: SimpleTheme.px(20)
        y: (bn._rowH - height) / 2
        name: bn.icon; size: 34; color: bn._c
    }
    SText {
        id: titleText
        objectName: "bannerTitle"
        x: ic.x + ic.width + SimpleTheme.px(14)
        width: Math.max(0, (chev.visible ? chev.x - SimpleTheme.px(6) : bn._ctlInline ? ctl.x - SimpleTheme.px(12) : bn._lineRight) - x)
        y: (bn._rowH - height) / 2
        text: bn.title; size: 26; bold: true; color: bn._fg
        elide: Text.ElideRight; maximumLineCount: 1; wrapMode: Text.NoWrap
    }
    SIcon {
        id: chev
        objectName: "bannerChevron"
        visible: bn._hasDetail
        x: (bn._ctlInline ? ctl.x - SimpleTheme.px(12) : bn._lineRight) - width
        y: (bn._rowH - height) / 2
        name: "chevron"; size: 28; color: SimpleTheme.textSecondary
        rotation: bn._detailShown ? -90 : 90
    }
    SText {
        id: detailText
        objectName: "bannerDetail"
        visible: bn._detailShown
        x: titleText.x; y: bn._rowH - SimpleTheme.px(6)
        width: bn.width - x - SimpleTheme.px(20)
        text: bn.detail; size: 22; color: bn._fg
        wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
    }

    Item {
        id: closeBtn
        objectName: "bannerClose"
        visible: bn.closable
        width: SimpleTheme.px(64); height: bn._rowH
        x: bn.width - width
        SIcon { anchors.centerIn: parent; name: "close"; size: 28; color: SimpleTheme.textSecondary }
        MouseArea { anchors.fill: parent; enabled: bn.closable; onClicked: bn.expired = true }
    }

    // ---- controls: on the title line, or on a row under the title / detail (decision, not enough room)
    Row {
        id: ctl
        objectName: "bannerControls"
        visible: bn._hasCtl
        x: bn._ctlInline ? bn.width - width - SimpleTheme.px(10) : titleText.x
        y: bn._ctlInline ? (bn._rowH - SimpleTheme.px(52)) / 2 : bn._rowH + bn._detailH
        spacing: SimpleTheme.px(12)
        readonly property real _maxW: bn.width - titleText.x - SimpleTheme.px(20)
        SHoldButton {
            id: hold
            objectName: "bannerHold"
            visible: bn.holdText !== ""
            width: Math.min(implicitWidth, ctl._maxW)
            designHeight: 52
            fillColor: SimpleTheme.bgBase
            text: bn.holdText
            onActivated: bn.held()
        }
        SButton {
            id: one
            objectName: "bannerButton"
            visible: bn._oneText !== "" && !bn.decision
            width: Math.min(implicitWidth, ctl._maxW - (hold.visible ? hold.width + ctl.spacing : 0))
            fitMin: 0.8
            designHeight: 52; textSize: 24
            // danger: light red + red border + red text; warn: filled orange with dark text; info / ok: secondary
            fillColor: bn.runAction ? SimpleTheme.brandGreen
                     : bn.level === "danger" ? SimpleTheme.tint(SimpleTheme.danger) : bn.level === "warn" ? SimpleTheme.warn : SimpleTheme.surfaceControl
            textColor: bn.runAction ? SimpleTheme.textOnAccent
                     : bn.level === "danger" ? SimpleTheme.textDanger : bn.level === "warn" ? SimpleTheme.textOnAccent : SimpleTheme.textPrimary
            border.width: bn.level === "danger" && !bn.runAction ? SimpleTheme.px(2) : 0; border.color: SimpleTheme.danger
            text: bn._oneText
            onClicked: { if (bn.actionText !== "") bn.action(); else bn.actionAt(0) }
        }
        Repeater {
            id: multiRep
            model: bn.decision ? bn.actions : []
            SButton {
                // the choices share the row when they do not fit next to each other (narrow stack)
                readonly property real _share: Math.floor((ctl._maxW - (hold.visible ? hold.width + ctl.spacing : 0)
                                                           - Math.max(0, multiRep.count - 1) * ctl.spacing) / Math.max(1, multiRep.count))
                width: Math.min(implicitWidth, _share)
                fitMin: 0.8
                designHeight: 52; textSize: 24
                // main choice = filled status colour (dark text), the others = status border + white text
                readonly property bool _main: index === bn.mainIndex
                fillColor: _main ? (bn.level === "danger" ? SimpleTheme.tint(SimpleTheme.danger) : bn._c) : "transparent"
                textColor: _main ? (bn.level === "danger" ? SimpleTheme.textDanger : SimpleTheme.textOnAccent) : SimpleTheme.textPrimary
                border.width: !_main || bn.level === "danger" ? SimpleTheme.px(2) : 0; border.color: bn._c
                text: modelData
                onClicked: bn.actionAt(index)
            }
        }
    }
}
