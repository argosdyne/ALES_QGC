/****************************************************************************
 * AQGC Simple UI — top alert banner: title + one-line reason + one action (layer rules 1/3)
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
    property string holdText:   ""      // hold-to-run action left of the button (S102: hold to stop the LiDAR)
    property bool   tinted:     true    // false: dark panel without the status tint (Figma v1.2 S34 pause banner)
    property bool   runAction:  false   // the action is the screen's run button: filled green (Figma S34 "Resume mission")
    signal action()
    signal held()
    signal actionAt(int index)
    // Fly-screen banners set `show` (their own state), not `visible`: `visible` reads false while the fly overlay is hidden
    // (full-screen video), `show` does not, so a banner that appears can end full screen (round 10 backlog item 6)
    property bool   show:       true
    visible: show
    signal appeared()              // shown, or turned to danger while shown (battery 30 -> 20 %, link weak -> very weak)
    onShowChanged: if (show) appeared()
    onLevelChanged: if (show && level === "danger") appeared()

    // the banner column can narrow the banners (bannerWidth) when a panel is open on the right (Tuleap bug #28587)
    // When the buttons leave less than 360 px for the text (narrow banner next to a panel, 4:3 screen), the buttons move
    // to a row under the text; if the hold button and the other buttons do not fit on one row either, the hold button
    // gets a row of its own (code reviews 2026-11-21). So the banner keeps the column width (bannerWidth).
    readonly property real _baseW: parent && parent.bannerWidth > 0 ? parent.bannerWidth : SimpleTheme.px(1395)
    readonly property real _holdW: hold.visible ? hold.implicitWidth : 0
    // natural width of the action buttons (itemAt() has no notify signal: recomputed when items come, go or resize)
    property real _multiNat: 0
    function _recalcMulti() {
        var w = 0
        for (var i = 0; i < multiRep.count; i++) { var it = multiRep.itemAt(i); if (it) w += it.implicitWidth }
        _multiNat = w + Math.max(0, multiRep.count - 1) * SimpleTheme.px(16)
    }
    readonly property real _rowW:  (btn.visible ? btn.implicitWidth : 0) + (multi.visible ? _multiNat : 0)
    readonly property real _btnsW: _holdW + (_holdW > 0 && _rowW > 0 ? SimpleTheme.px(16) : 0) + _rowW
    // the room the column leaves for the text: stacking is decided from the column width, not from the banner's own
    // width (that one depends on _stack: a binding loop for short banners with a button)
    readonly property real _textW: _baseW - SimpleTheme.px(26 + 56 + 22 + 22 + 20) - _btnsW
    // v1.2 S05 / S34: a short banner at the top centre, as wide as its text and buttons (at least 560, the detail wraps
    // from 760 px), not the whole column: the wide banners covered the map buttons and the scale bar (bug #41538).
    // A detail longer than two 760 px lines widens the banner so its two lines still hold it (no cut warning text).
    SText { id: mTitle; visible: false; text: bn.title; size: 32; bold: true }
    SText { id: mDetail; visible: false; text: bn.detail; size: 24 }
    readonly property real _detailW: bn.detail === "" ? 0
                                     : Math.min(mDetail.implicitWidth, Math.max(SimpleTheme.px(760), Math.ceil(mDetail.implicitWidth / 2) + SimpleTheme.px(48)))
    readonly property real _natW: SimpleTheme.px(26 + 56 + 22 + 22) + (_btnsW > 0 ? _btnsW + SimpleTheme.px(20) : 0)
                                  + Math.max(mTitle.implicitWidth, _detailW)
    readonly property bool _stack: _btnsW > 0 && _textW < SimpleTheme.px(360)
    readonly property bool _stack2: _stack && _holdW > 0 && _rowW > 0 && _btnsW + SimpleTheme.px(40) > _baseW
    readonly property int  _rows: _stack2 ? 2 : _stack ? 1 : 0
    // the action buttons share the row when they are wider than the banner (e.g. 3 actions next to a panel)
    readonly property bool _squeeze: _stack && multi.visible && _rowW + SimpleTheme.px(40) > _baseW
    readonly property real _squeezeW: Math.floor((_baseW - SimpleTheme.px(40) - Math.max(0, multiRep.count - 1) * SimpleTheme.px(16))
                                                 / Math.max(1, multiRep.count))
    // the hold button is limited to _baseW (below), so it never widens the banner past the column
    width:  _stack ? _baseW : Math.min(_baseW, Math.max(SimpleTheme.px(560), Math.ceil(_natW)))
    height: _stack ? txt.height + SimpleTheme.px(32 + 92 * _rows)
                   : Math.max(SimpleTheme.px(120), txt.height + SimpleTheme.px(32))     // a long detail wraps to 2 lines
    radius: SimpleTheme.px(16)
    // v1.2 (Design System §8 alerts): dark panel + status tint + 2 px status border, white text, only the icon in the
    // status colour. No banner filled with one colour.
    readonly property color _c: level === "danger" ? SimpleTheme.danger : level === "warn" ? SimpleTheme.warn
                              : level === "ok" ? SimpleTheme.ok : SimpleTheme.info
    color:  SimpleTheme.surfaceGlass
    border.width: SimpleTheme.px(2); border.color: _c
    readonly property color _fg: SimpleTheme.textPrimary

    Rectangle { visible: bn.tinted; anchors.fill: parent; radius: parent.radius; color: SimpleTheme.tint(bn._c) }
    MouseArea { anchors.fill: parent }
    SIcon {
        id: ic
        anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(26)
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -SimpleTheme.px(92) * bn._rows / 2
        name: bn.icon; size: 56; color: bn._c
    }
    Column {
        id: txt
        anchors.left: ic.right; anchors.leftMargin: SimpleTheme.px(22)
        anchors.right: bn._stack ? parent.right : hold.visible ? hold.left : btn.visible ? btn.left : multi.visible ? multi.left : parent.right
        anchors.rightMargin: SimpleTheme.px(22)
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -SimpleTheme.px(92) * bn._rows / 2
        SText { width: parent.width; text: bn.title; size: 32; bold: true; color: bn._fg }
        SText { width: parent.width; text: bn.detail; size: 24; color: bn._fg; visible: text !== ""
                wrapMode: Text.WordWrap; maximumLineCount: 2 }
    }
    SHoldButton {
        id: hold
        visible: bn.holdText !== ""
        anchors.right: bn._stack2 ? parent.right : btn.visible ? btn.left : multi.visible ? multi.left : parent.right
        anchors.rightMargin: SimpleTheme.px(!bn._stack2 && (btn.visible || multi.visible) ? 16 : 20)
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: bn._stack ? (parent.height - SimpleTheme.px(80)) / 2 - SimpleTheme.px(16) - (bn._stack2 ? SimpleTheme.px(92) : 0) : 0
        width: Math.min(implicitWidth, bn._baseW - SimpleTheme.px(40))
        designHeight: 80
        fillColor: SimpleTheme.bgBase
        text: bn.holdText
        onActivated: bn.held()
    }
    SButton {
        id: btn
        visible: bn.actionText !== ""
        anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(20)
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: bn._stack ? (parent.height - SimpleTheme.px(80)) / 2 - SimpleTheme.px(16) : 0
        designHeight: 80
        // danger: light red + red border + red text; warn: the main button filled orange with dark text; info / ok: secondary
        fillColor: bn.runAction ? SimpleTheme.brandGreen
                 : bn.level === "danger" ? SimpleTheme.tint(SimpleTheme.danger) : bn.level === "warn" ? SimpleTheme.warn : SimpleTheme.surfaceControl
        textColor: bn.runAction ? SimpleTheme.textOnAccent
                 : bn.level === "danger" ? SimpleTheme.textDanger : bn.level === "warn" ? SimpleTheme.textOnAccent : SimpleTheme.textPrimary
        border.width: bn.level === "danger" ? SimpleTheme.px(2) : 0; border.color: SimpleTheme.danger
        text: bn.actionText
        textSize: 26
        onClicked: bn.action()
    }
    Row {
        id: multi
        visible: bn.actions.length > 0
        anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(20)
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: bn._stack ? (parent.height - SimpleTheme.px(80)) / 2 - SimpleTheme.px(16) : 0
        spacing: SimpleTheme.px(16)
        Repeater {
            id: multiRep
            model: bn.actions
            onItemAdded: bn._recalcMulti()
            onItemRemoved: Qt.callLater(bn._recalcMulti)
            SButton {
                width: bn._squeeze ? bn._squeezeW : implicitWidth
                onImplicitWidthChanged: bn._recalcMulti()
                designHeight: 80; textSize: 26
                // first choice = main button (filled status colour, dark text), the others = status border + white text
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
