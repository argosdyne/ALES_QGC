/****************************************************************************
 * AQGC Simple UI — S31 customize telemetry (Figma v1.2, bug #41545)
 *
 * Opened by a long press on the telemetry bar. Tap one of the 4 slots, then pick what it shows. An option that is
 * already in another slot swaps places with it. Done saves (per product profile, STelemetryBar.saveKeys);
 * Reset goes back to the profile defaults. Values in the slots are live.
 ****************************************************************************/
import QtQuick 2.12
import "."

SPanel {
    id: ed
    property var bar: null                      // STelemetryBar
    signal done()

    width:  SimpleTheme.px(1320)
    height: col.implicitHeight + SimpleTheme.px(130 + 28)
    title:    qsTr("Values on screen")
    subtitle: qsTr("Tap a slot, then pick what it shows. 4 slots.")
    closable: false

    property var work: []                       // the 4 keys being edited
    property int slot: 0
    function begin() { work = bar ? bar.keys.slice(0) : []; slot = 0 }
    onVisibleChanged: if (visible) begin()
    function pick(key) {
        var k = work.slice(0)
        var other = k.indexOf(key)
        if (other >= 0 && other !== slot) k[other] = k[slot]      // swap with the slot that had it
        k[slot] = key
        work = k
    }
    function reset() { if (bar) work = bar.defaultKeys() }
    function finish() { if (bar && work.length === 4) bar.saveKeys(work); ed.done() }

    // Reset / Done at the right end of the title row
    Row {
        parent: ed
        anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(28)
        anchors.top: parent.top; anchors.topMargin: SimpleTheme.px(24)
        spacing: SimpleTheme.px(12)
        SButton { designHeight: 80; text: qsTr("Reset"); objectName: "telemetryReset"; onClicked: ed.reset() }
        SButton { designHeight: 80; kind: "primary"; text: qsTr("Done"); objectName: "telemetryDone"; onClicked: ed.finish() }
    }

    Column {
        id: col
        width: parent.width
        spacing: SimpleTheme.px(20)

        // the 4 slots with live values; the selected slot has the green border and label
        Row {
            spacing: SimpleTheme.px(16)
            Repeater {
                model: ed.work.length === 4 && ed.bar ? 4 : 0
                Rectangle {
                    readonly property var it: ed.bar.itemFor(ed.work[index])
                    readonly property bool sel: ed.slot === index
                    objectName: "telemetrySlot" + index
                    width: (col.width - SimpleTheme.px(16) * 3) / 4
                    height: SimpleTheme.px(116)
                    radius: SimpleTheme.px(12)
                    color: SimpleTheme.surfaceRaised
                    border.width: sel ? SimpleTheme.px(2) : 0
                    border.color: SimpleTheme.brandGreen
                    SText { x: SimpleTheme.px(20); y: SimpleTheme.px(14); text: ed.bar.optionName(ed.work[index]); size: 22
                            color: sel ? SimpleTheme.brandGreen : SimpleTheme.textSecondary; medium: sel
                            width: parent.width - SimpleTheme.px(40); elide: Text.ElideRight }
                    Row {
                        x: SimpleTheme.px(20); anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(12)
                        spacing: SimpleTheme.px(6)
                        SText { id: sv; text: it.val.v; size: 40; bold: true }
                        SText { text: it.val.u; size: 22; color: SimpleTheme.textTertiary; anchors.baseline: sv.baseline }
                    }
                    MouseArea { anchors.fill: parent; onClicked: ed.slot = index }
                }
            }
        }

        SText { text: qsTr("Choose what slot %1 shows").arg(ed.slot + 1); size: 24; color: SimpleTheme.textSecondary }

        Flow {
            width: parent.width
            spacing: SimpleTheme.px(12)
            Repeater {
                model: ed.bar ? ed.bar.optionKeys : []
                Rectangle {
                    readonly property bool sel: ed.work[ed.slot] === modelData
                    objectName: "telemetryOption_" + modelData
                    width: optRow.implicitWidth + SimpleTheme.px(40)
                    height: SimpleTheme.px(64)
                    radius: height / 2
                    color: sel ? SimpleTheme.accentTint : SimpleTheme.surfaceControl
                    border.width: sel ? SimpleTheme.px(2) : 0
                    border.color: SimpleTheme.brandGreen
                    Row {
                        id: optRow
                        anchors.centerIn: parent
                        spacing: SimpleTheme.px(8)
                        SIcon { visible: parent.parent.sel; name: "check"; size: 24; color: SimpleTheme.textPrimary; anchors.verticalCenter: parent.verticalCenter }
                        SText { text: ed.bar.optionName(modelData); size: 24; bold: parent.parent.sel; anchors.verticalCenter: parent.verticalCenter }
                    }
                    MouseArea { anchors.fill: parent; onClicked: ed.pick(modelData) }
                }
            }
        }

        Row {
            spacing: SimpleTheme.px(10)
            SIcon { name: "info"; size: 24; color: SimpleTheme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
            SText { text: qsTr("Saved per product profile. Values that need a payload (e.g. cable out) appear only while it is connected.")
                    size: 22; color: SimpleTheme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
        }
    }
}
