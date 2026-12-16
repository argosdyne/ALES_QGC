/****************************************************************************
 * AQGC Simple UI — S88 Analyze › MAVLink Inspector › Chart (Figma 160:43006, 2026-11-18), developer tools.
 * Up to two numeric fields of the selected message (ticked "Chart" in S63). Values are sampled every 100 ms from the
 * inspector field objects into a buffer as long as the time window (10 / 30 / 60 s) and drawn with a QML Canvas
 * (no QtCharts). Vertical scale is automatic. Pause stops drawing, sampling goes on. Closing clears the buffer.
 ****************************************************************************/
import QtQuick 2.12
import "."
import "SimpleMavlinkUnits.js" as Units

SSheet {
    id: ch
    title: qsTr("Chart")
    designWidth: 1400
    closeOnOutside: true

    property string messageName: ""
    property real   rateHz: 0
    property var    fields: []             // [{ name, obj }] — obj = inspector field (value as text)
    property int    windowS: 30
    property bool   paused: false
    property var    series: [[], []]        // [[{t, v}]]
    readonly property var colors: [SimpleTheme.ok, SimpleTheme.textLink]
    // header room left of the window selector, and the widest field name that keeps the chips inside it
    // (per chip: 32 padding + 16 dot + 24 close + 2 x 10 spacing; 12 between chips)
    readonly property real _availHdr: innerWidth - seg.width - SimpleTheme.px(24)
    readonly property real _nameMax: Math.max(SimpleTheme.px(60), (_availHdr - fields.length * SimpleTheme.px(92)
                                     - Math.max(0, fields.length - 1) * SimpleTheme.px(12)) / Math.max(1, fields.length))
    signal removeField(string name)

    subtitle: qsTr("%1 · from the drone, %2 values per second").arg(messageName).arg(rateHz.toFixed(0))
    onAboutToShow: { series = [[], []]; paused = false }
    onClosed: series = [[], []]
    onFieldsChanged: series = [[], []]

    function latest(i) { var s = series[i]; return s && s.length ? s[s.length - 1].v : NaN }
    function fmt(v) { return isNaN(v) ? "—" : (Math.abs(v) >= 1000 ? v.toFixed(0) : Math.abs(v) >= 10 ? v.toFixed(2) : v.toFixed(4)) }
    // unit of a field (MAVLink units, Figma S88 "+0.3 rad"); the axis shows a unit only when both fields share it (bug #41559)
    function unitAt(i) { return i < fields.length ? Units.unitOf(messageName, fields[i].name) : "" }
    readonly property string axisUnit: fields.length === 0 ? "" : fields.length === 1 || unitAt(0) === unitAt(1) ? unitAt(0) : ""
    function axisLabel(v) { var t = (v > 0 && canvas.vmin < 0 ? "+" : "") + fmt(v); return axisUnit === "" ? t : t + " " + axisUnit }

    Timer {
        interval: 100; repeat: true; running: ch.visible
        onTriggered: {
            var now = Date.now(), keep = now - ch.windowS * 1000, s = [[], []]
            for (var i = 0; i < 2; i++) {
                var old = ch.series[i] || []
                for (var k = 0; k < old.length; k++) if (old[k].t >= keep) s[i].push(old[k])
                if (i < ch.fields.length && ch.fields[i].obj) {
                    var v = parseFloat(ch.fields[i].obj.value)
                    if (!isNaN(v)) s[i].push({ t: now, v: v })
                }
            }
            ch.series = s
            if (!ch.paused) canvas.requestPaint()
        }
    }

    // fields + window
    Item {
        width: ch.innerWidth; height: SimpleTheme.px(56)
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: SimpleTheme.px(12)
            Row {
                id: chips
                spacing: SimpleTheme.px(12)
                Repeater {
                    model: ch.fields
                    Rectangle {
                        height: SimpleTheme.px(48); width: fr.width + SimpleTheme.px(32); radius: SimpleTheme.px(12); color: SimpleTheme.surfaceControl
                        Row {
                            id: fr
                            anchors.centerIn: parent; spacing: SimpleTheme.px(10)
                            Rectangle { width: SimpleTheme.px(16); height: width; radius: width / 2; color: ch.colors[index]; anchors.verticalCenter: parent.verticalCenter }
                            // long names elide so the chips end left of the window selector (review of PR #372)
                        SText { text: modelData.name; size: 22; medium: true; anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, ch._nameMax) }
                            SIcon { name: "close"; size: 24; color: SimpleTheme.textSecondary; anchors.verticalCenter: parent.verticalCenter
                                    MouseArea { anchors.fill: parent; anchors.margins: -SimpleTheme.px(10); onClicked: ch.removeField(modelData.name) } }
                        }
                    }
                }
            }
            // hint chip (Figma S88), shown also with two fields when it fits left of the window selector
            // (long field names or translations would run it under the 10 s / 30 s / 60 s buttons)
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: (chips.width > 0 ? chips.width + SimpleTheme.px(12) : 0) + width <= ch._availHdr
                height: SimpleTheme.px(48); width: hint.implicitWidth + SimpleTheme.px(32); radius: SimpleTheme.px(12)
                color: "transparent"; border.width: SimpleTheme.px(2); border.color: SimpleTheme.line
                SText { id: hint; anchors.centerIn: parent; size: 22; color: SimpleTheme.textSecondary
                        text: qsTr("Tick “Chart” on a field to add it (max 2)") }
            }
        }
        SSegmented {
            id: seg
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            model: ["10 s", "30 s", "60 s"]; designWidth: 360
            currentIndex: [10, 30, 60].indexOf(ch.windowS)
            onActivated: ch.windowS = [10, 30, 60][index]
        }
    }
    Rectangle {
        width: ch.innerWidth; height: SimpleTheme.px(420); radius: SimpleTheme.px(16); color: SimpleTheme.bgBase
        Canvas {
            id: canvas
            anchors.fill: parent
            property real vmin: 0
            property real vmax: 1
            property real zeroY: -1
            onPaint: {
                var ctx = getContext("2d"), w = width, h = height, left = SimpleTheme.px(110), top = SimpleTheme.px(20), bot = SimpleTheme.px(20)
                ctx.reset()
                var mn = Infinity, mx = -Infinity
                for (var i = 0; i < 2; i++) { var s = ch.series[i] || []; for (var k = 0; k < s.length; k++) { mn = Math.min(mn, s[k].v); mx = Math.max(mx, s[k].v) } }
                if (!isFinite(mn)) { mn = 0; mx = 1 }
                if (mx - mn < 1e-9) { mn -= 0.5; mx += 0.5 }
                var pad = (mx - mn) * 0.08; mn -= pad; mx += pad
                vmin = mn; vmax = mx
                ctx.strokeStyle = SimpleTheme.line; ctx.lineWidth = 1
                for (var g = 0; g <= 4; g++) { var y = top + (h - top - bot) * g / 4; ctx.beginPath(); ctx.moveTo(left, y); ctx.lineTo(w - SimpleTheme.px(20), y); ctx.stroke() }
                // zero line (Figma S88) when 0 is inside the range
                if (mn < 0 && mx > 0) {
                    var y0 = top + (h - top - bot) * (1 - (0 - mn) / (mx - mn))
                    ctx.strokeStyle = SimpleTheme.textSecondary; ctx.lineWidth = SimpleTheme.px(2)
                    ctx.beginPath(); ctx.moveTo(left, y0); ctx.lineTo(w - SimpleTheme.px(20), y0); ctx.stroke()
                }
                zeroY = mn < 0 && mx > 0 ? top + (h - top - bot) * (1 - (0 - mn) / (mx - mn)) : -1
                var now = Date.now(), span = ch.windowS * 1000
                for (var j = 0; j < 2; j++) {
                    var d = ch.series[j] || []
                    if (d.length < 2) continue
                    ctx.strokeStyle = ch.colors[j]; ctx.lineWidth = SimpleTheme.px(3)
                    ctx.beginPath()
                    for (var n = 0; n < d.length; n++) {
                        var x = left + (w - left - SimpleTheme.px(20)) * (1 - (now - d[n].t) / span)
                        var yy = top + (h - top - bot) * (1 - (d[n].v - mn) / (mx - mn))
                        if (n === 0) ctx.moveTo(x, yy); else ctx.lineTo(x, yy)
                    }
                    ctx.stroke()
                }
            }
        }
        SText { x: SimpleTheme.px(12); y: SimpleTheme.px(10); text: ch.axisLabel(canvas.vmax); size: 18; color: SimpleTheme.textSecondary }
        SText { x: SimpleTheme.px(12); anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(10); text: ch.axisLabel(canvas.vmin); size: 18; color: SimpleTheme.textSecondary }
        SText { x: SimpleTheme.px(12); visible: canvas.zeroY > SimpleTheme.px(40) && canvas.zeroY < parent.height - SimpleTheme.px(40)
                y: canvas.zeroY - height / 2; text: "0"; size: 18; color: SimpleTheme.textSecondary }
        SText { anchors.centerIn: parent; visible: ch.fields.length === 0; text: qsTr("No field chosen"); size: 24; color: SimpleTheme.textSecondary }
    }
    Item {
        width: ch.innerWidth; height: SimpleTheme.px(48)
        SText { anchors.verticalCenter: parent.verticalCenter; size: 24; medium: true
                text: ch.fields.map(function(f, i) { return f.name + "  " + Units.withUnit(ch.fmt(ch.latest(i)), ch.messageName, f.name) }).join("   ·   ") }
        SText { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; size: 22; color: SimpleTheme.textSecondary; text: qsTr("Scale: auto") }
    }
    Row {
        spacing: SimpleTheme.px(12)
        SButton { objectName: "chartPause"; width: (ch.innerWidth - parent.spacing) / 2; designHeight: 72; textSize: 26
                  text: ch.paused ? qsTr("Resume") : qsTr("Pause"); onClicked: ch.paused = !ch.paused }
        SButton { width: (ch.innerWidth - parent.spacing) / 2; designHeight: 72; textSize: 26; kind: "outline"; text: qsTr("Close"); onClicked: ch.close() }   // not a run button (bug #41564)
    }
}
