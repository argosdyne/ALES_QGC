/****************************************************************************
 * AQGC Simple UI — S29 message history (vehicle messages), Figma v1.2 (bug #41546)
 *
 * Cards, newest first: severity icon, plain title, time, and the flight controller's own text as a grey
 * "FC: …" line when the title is a plain sentence (UX note S29: CS can pass that line on as it is).
 * Filters All / Warnings / Info, "Clear all" in the title row. Advanced mode adds "Raw log" = the old text view.
 *
 * The data is Vehicle.formattedMessages: one "<font style="<#E|#I|#N>">[hh:mm:ss.zzz( COMP:n)] Sev: text</font><br/>"
 * per message (UASMessageHandler). <#E> = error or worse, <#I> = warning / notice, <#N> = info / debug.
 * Opening the panel marks the messages as read (bell count back to 0); new messages are added while it is open.
 ****************************************************************************/
import QtQuick 2.12
import QtQuick.Controls 2.4
import QGroundControl 1.0
import "."

SPanel {
    id: panel
    property var vehicle: null
    // alerts still active but not in the fly-screen stack (hidden by the 2-row limit, or info rows after 8 s; task 44648):
    // [{ level, title, detail }], shown above the message cards
    property var activeAlerts: []
    width:  SimpleTheme.px(680)                 // Figma S29 drawer
    height: SimpleTheme.px(780)
    title:  qsTr("Messages")

    readonly property bool _advanced: QGroundControl.corePlugin.advancedMode
    property int filter: 0                      // 0 all, 1 warnings (error + warning), 2 info, 3 raw log (Advanced)
    on_AdvancedChanged: if (!_advanced && filter === 3) filter = 0
    property int _shownCount: 0                 // cards in the current filter (for "No messages")

    ListModel { id: allModel }                  // newest first: { sev: "danger"|"warn"|"info"|"ok", title, fc, time }

    // ---------------------------------------------------------------- parsing
    function _unescape(t) {
        return t.replace(/<br\s*\/?>/g, " ").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"")
                .replace(/&#39;/g, "'").replace(/&nbsp;/g, " ").replace(/&amp;/g, "&")
    }
    function _sevLabels() {
        // UASMessageHandler puts a (translated) severity word in front of the text. The context is a variable so
        // lupdate does not copy the core strings into the Simple .ts files (their translations live in the core .ts).
        var ctx = "UASMessageHandler"
        var en = [" EMERGENCY:", " ALERT:", " Critical:", " Error:", " Warning:", " Notice:", " Info:", " Debug:"]
        var out = []
        for (var i = 0; i < en.length; i++) out.push(qsTranslate(ctx, en[i]))
        return out.concat(en)
    }
    // Plain title for the flight controller texts the app knows; "" = the text itself is the title.
    // The kinds and words follow SimpleVehicleState._causeOf (banners use the same titles).
    function plainTitle(t) {
        if (/^PreArm:/i.test(t))                                   return qsTr("Pre-flight check failed")
        if (/ArduCopter V\d|ArduPlane V\d|\bZ\d{2}\.\d{2}\.\d{2}\w* \(/.test(t)) return qsTr("Connected to the drone")
        if (/\bclear(ed)?\b|\brestored\b|\brecovered\b|\bresolved\b|\bOK\b|complete|EKF primary changed|is using GPS/i.test(t)) return ""
        if (/crash/i.test(t))                                      return qsTranslate("SimpleVehicleState", "Crash detected")
        if (/GPS|Need Position|Glitch|position (lost|estimate)|bad position/i.test(t)) return qsTranslate("SimpleVehicleState", "GPS or position lost")
        if (/EKF|variance/i.test(t))                               return qsTranslate("SimpleVehicleState", "GPS or position lost")
        if (/compass|mag\b|magnet/i.test(t))                       return qsTranslate("SimpleVehicleState", "Compass problem")
        if (/batt|voltage|capacity/i.test(t))                      return qsTranslate("SimpleVehicleState", "Battery low")
        if (/radio|throttle failsafe|manual control/i.test(t) || /\bRC\d*\b/.test(t)) return qsTranslate("SimpleVehicleState", "Controller signal lost")
        if (/GCS|telemetry/i.test(t))                              return qsTranslate("SimpleVehicleState", "App link lost")
        if (/fence/i.test(t))                                      return qsTranslate("SimpleVehicleState", "Geofence reached")
        if (/terrain|rangefinder/i.test(t))                        return qsTranslate("SimpleVehicleState", "Terrain data problem")
        if (/vibration/i.test(t))                                  return qsTranslate("SimpleVehicleState", "Strong vibration")
        if (/wind/i.test(t))                                       return qsTranslate("SimpleVehicleState", "Strong wind")
        return ""
    }
    function _parse(html) {
        var out = []
        var re = /<font style="<#([EIN])>">\[([^\]]*)\]([\s\S]*?)<\/font>/g
        var labels = _sevLabels()
        var m
        while ((m = re.exec(html)) !== null) {
            var body = m[3]
            for (var i = 0; i < labels.length; i++) {
                if (body.indexOf(labels[i]) === 0) { body = body.substring(labels[i].length); break }
            }
            var text = _unescape(body).trim()
            if (text === "") continue
            var sev = m[1] === "E" ? "danger" : m[1] === "I" ? "warn" : "info"
            var pt = plainTitle(text)
            if (sev === "info" && pt === "" && /\b(ready to fly|calibration (complete|successful))\b/i.test(text)) sev = "ok"
            out.push({ sev: sev, title: pt !== "" ? pt : text, fc: pt !== "" ? text : "", time: m[2].substring(0, 5) })
        }
        return out
    }
    function _inFilter(sev) {
        return filter === 0 || (filter === 1 && (sev === "danger" || sev === "warn")) || (filter === 2 && (sev === "info" || sev === "ok"))
    }
    function _count() {
        var n = 0
        for (var i = 0; i < allModel.count; i++) if (_inFilter(allModel.get(i).sev)) n++
        _shownCount = n
    }
    onFilterChanged: { if (filter === 3 && !_advanced) filter = 0; _count(); list.positionViewAtBeginning() }
    function _add(items) {
        for (var i = 0; i < items.length; i++) allModel.insert(0, items[i])
        _count()
    }

    // ---------------------------------------------------------------- raw log (Advanced)
    function formatMessage(m) {
        var f = "; font-size: " + SimpleTheme.fs(22) + "px;"
        m = m.replace(/<#E>/g, "color: " + SimpleTheme.textDanger + f)
        m = m.replace(/<#I>/g, "color: " + SimpleTheme.warn + f)
        m = m.replace(/<#N>/g, "color: " + SimpleTheme.textPrimary + f)
        return m
    }

    function reload() {
        allModel.clear()
        var html = vehicle ? String(vehicle.formattedMessages) : ""
        _add(_parse(html))
        rawTxt.text = formatMessage(html)
        _pending = []
        if (vehicle) vehicle.resetAllMessages()
        list.positionViewAtBeginning()
        rawScroll.restart()
    }
    onVisibleChanged: if (visible) reload()
    onVehicleChanged: if (visible) reload()

    property var _pending: []
    Connections {
        target: panel.visible ? panel.vehicle : null
        function onNewFormattedMessage(formattedMessage) {
            panel._pending.push(formattedMessage)
            appendTimer.restart()
        }
    }
    Timer {
        id: appendTimer; interval: 250
        onTriggered: {
            if (panel._pending.length === 0) return
            var html = panel._pending.join("")
            panel._pending = []
            panel._add(panel._parse(html))
            rawTxt.append(panel.formatMessage(html))
            if (panel.vehicle) panel.vehicle.resetAllMessages()
            rawScroll.restart()
        }
    }

    // ---------------------------------------------------------------- title row: Clear all (left of the close button)
    SText {
        parent: panel
        anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(20 + 56 + 20)
        anchors.top: parent.top; anchors.topMargin: SimpleTheme.px(20)
        height: SimpleTheme.px(56)
        verticalAlignment: Text.AlignVCenter
        visible: allModel.count > 0 || rawTxt.length > 0
        text: qsTr("Clear all"); size: 24; color: SimpleTheme.textLink
        MouseArea {
            anchors.fill: parent; anchors.margins: -SimpleTheme.px(10)
            onClicked: {
                if (panel.vehicle) panel.vehicle.clearMessages()
                allModel.clear(); rawTxt.text = ""; panel._pending = []; panel._count()
            }
        }
    }

    // ---------------------------------------------------------------- filter chips (selected = accentTint + 2 px green border)
    Row {
        y: -SimpleTheme.px(20)
        spacing: SimpleTheme.px(10)
        Repeater {
            model: panel._advanced ? [qsTr("All"), qsTr("Warnings"), qsTr("Info"), qsTr("Raw log")]
                                   : [qsTr("All"), qsTr("Warnings"), qsTr("Info")]
            Rectangle {
                readonly property bool _sel: panel.filter === index
                width: tabText.implicitWidth + SimpleTheme.px(36)
                height: SimpleTheme.px(52)
                radius: SimpleTheme.px(10)
                color: _sel ? SimpleTheme.accentTint : SimpleTheme.surfaceControl
                border.width: _sel ? SimpleTheme.px(2) : 0
                border.color: SimpleTheme.brandGreen
                SText { id: tabText; anchors.centerIn: parent; text: modelData; size: 24; bold: parent._sel }
                MouseArea { anchors.fill: parent; onClicked: panel.filter = index }
            }
        }
    }

    // ---------------------------------------------------------------- active alerts (not in the fly-screen stack)
    Column {
        id: activeCol
        objectName: "activeAlerts"
        y: SimpleTheme.px(48)
        width: parent.width
        visible: panel.filter !== 3 && panel.activeAlerts.length > 0
        spacing: SimpleTheme.px(8)
        SText { text: qsTr("Active alerts"); size: 22; bold: true; color: SimpleTheme.textSecondary }
        Repeater {
            model: activeCol.visible ? panel.activeAlerts : []
            Rectangle {
                width: activeCol.width
                height: aCol.height + SimpleTheme.px(24)
                radius: SimpleTheme.px(12)
                readonly property color _c: modelData.level === "danger" ? SimpleTheme.danger : modelData.level === "warn" ? SimpleTheme.warn
                                          : modelData.level === "ok" ? SimpleTheme.ok : SimpleTheme.info
                color: SimpleTheme.tint(_c)
                border.width: SimpleTheme.px(2); border.color: _c
                SIcon { x: SimpleTheme.px(16); y: SimpleTheme.px(14); size: 30; name: modelData.level === "info" ? "info" : "warn"; color: parent._c }
                Column {
                    id: aCol
                    x: SimpleTheme.px(60); y: SimpleTheme.px(12)
                    width: parent.width - x - SimpleTheme.px(16)
                    SText { width: parent.width; text: modelData.title; size: 24; bold: true; wrapMode: Text.Wrap }
                    SText { width: parent.width; visible: text !== ""; text: modelData.detail; size: 22; color: SimpleTheme.textSecondary; wrapMode: Text.Wrap }
                }
            }
        }
    }

    // ---------------------------------------------------------------- cards
    ListView {
        id: list
        anchors.fill: parent
        anchors.topMargin: SimpleTheme.px(48) + (activeCol.visible ? activeCol.height + SimpleTheme.px(16) : 0)
        visible: panel.filter !== 3
        clip: true
        model: allModel
        ScrollBar.vertical: ScrollBar {}
        delegate: Item {
            readonly property bool _shown: panel._inFilter(model.sev)
            width: list.width
            height: _shown ? card.height + SimpleTheme.px(12) : 0     // hidden rows take no room
            visible: _shown
            Rectangle {
                id: card
                width: parent.width
                height: col.height + SimpleTheme.px(32)
                radius: SimpleTheme.px(12)
                color: SimpleTheme.surfaceRaised
                border.width: model.sev === "danger" || model.sev === "warn" ? SimpleTheme.px(2) : 0
                border.color: model.sev === "danger" ? SimpleTheme.danger : SimpleTheme.warn
                SIcon {
                    x: SimpleTheme.px(20); y: SimpleTheme.px(18)
                    size: 36
                    name: model.sev === "ok" ? "check" : model.sev === "info" ? "info" : "warn"
                    color: model.sev === "danger" ? SimpleTheme.textDanger : model.sev === "warn" ? SimpleTheme.warn
                         : model.sev === "ok" ? SimpleTheme.ok : SimpleTheme.info
                }
                SText {
                    id: timeText
                    anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(20)
                    y: SimpleTheme.px(18)
                    text: model.time; size: 22; color: SimpleTheme.textSecondary
                }
                Column {
                    id: col
                    x: SimpleTheme.px(72); y: SimpleTheme.px(16)
                    width: parent.width - x - SimpleTheme.px(20)
                    spacing: SimpleTheme.px(4)
                    SText {
                        width: parent.width - timeText.width - SimpleTheme.px(12)
                        text: model.title; size: 26; bold: true; wrapMode: Text.Wrap
                    }
                    SText {
                        visible: model.fc !== ""
                        width: parent.width
                        text: "FC: " + model.fc; size: 22; color: SimpleTheme.textTertiary; wrapMode: Text.WrapAnywhere
                    }
                }
            }
        }
    }
    SText {
        anchors.centerIn: list
        visible: panel.filter !== 3 && panel._shownCount === 0 && !activeCol.visible
        text: qsTr("No messages"); size: 24; color: SimpleTheme.textSecondary
    }

    // ---------------------------------------------------------------- raw log (Advanced mode only)
    Timer { id: rawScroll; interval: 50; onTriggered: rawFlick.contentY = Math.max(0, rawFlick.contentHeight - rawFlick.height) }
    Flickable {
        id: rawFlick
        anchors.fill: list
        visible: panel.filter === 3
        onVisibleChanged: if (visible) rawScroll.restart()
        contentHeight: rawTxt.height
        clip: true
        ScrollBar.vertical: ScrollBar {}
        TextEdit {
            id: rawTxt
            width: rawFlick.width
            readOnly: true
            selectByMouse: false
            textFormat: TextEdit.RichText
            wrapMode: TextEdit.WordWrap
            color: SimpleTheme.textPrimary
            font.pixelSize: SimpleTheme.fs(22)
        }
    }
}
