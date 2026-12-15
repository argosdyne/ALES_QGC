/****************************************************************************
 * AQGC Simple UI — one column of the Advanced flight mode list (Figma S79 v1.2, bug #41530): group titles and
 * full-width rows (plain name + ArduPilot name, description in full). Modes the drone does not offer are left out.
 ****************************************************************************/
import QtQuick 2.12
import "."

Column {
    id: col
    property var sheet              // SimpleModeSheet: vehicle, confirmMode, _refused, _pick()
    property var groups: []
    spacing: SimpleTheme.px(10)

    Repeater {
        model: col.groups
        Column {
            readonly property var avail: modelData.modes.filter(function(m) {
                return col.sheet.vehicle && col.sheet.vehicle.flightModes.indexOf(m.n) !== -1 && !col.sheet._refused[m.n] })
            visible: avail.length > 0
            width: col.width
            spacing: SimpleTheme.px(8)
            SText { text: modelData.t; size: 20; medium: true; color: SimpleTheme.textSecondary }
            Repeater {
                model: parent.avail
                Rectangle {
                    readonly property bool cur:    col.sheet.vehicle && col.sheet.vehicle.flightMode === modelData.n
                    readonly property bool asking: col.sheet.confirmMode === modelData.n
                    width: col.width
                    height: Math.max(SimpleTheme.px(82), textCol.implicitHeight + SimpleTheme.px(24))
                    radius: SimpleTheme.px(12)
                    color: asking ? SimpleTheme.tint(SimpleTheme.warn) : cur ? SimpleTheme.accentTint : SimpleTheme.surfaceRaised
                    border.width: cur || asking ? SimpleTheme.px(2) : 0
                    border.color: asking ? SimpleTheme.warn : SimpleTheme.brandGreen
                    Column {
                        id: textCol
                        x: SimpleTheme.px(18)
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - SimpleTheme.px(18 + 18 + 44)
                        Row {
                            width: parent.width
                            spacing: SimpleTheme.px(10)
                            SText { id: plainName; text: modelData.t; size: 26; bold: true; width: Math.min(implicitWidth, parent.width) }
                            // ArduPilot name next to the plain name (Advanced only), when it differs
                            SText { visible: modelData.t !== modelData.n; text: modelData.n; size: 18; color: SimpleTheme.textTertiary
                                    anchors.baseline: plainName.baseline
                                    width: Math.max(0, Math.min(implicitWidth, parent.width - plainName.width - parent.spacing)) }
                        }
                        SText { width: parent.width; size: 20; wrapMode: Text.WordWrap
                                color: asking ? SimpleTheme.warn : SimpleTheme.textSecondary
                                visible: text !== ""
                                text: asking ? qsTr("No GPS hold. Tap again to change.") : modelData.d }
                    }
                    SIcon {
                        anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(18); anchors.verticalCenter: parent.verticalCenter
                        visible: cur || !!modelData.warn
                        name: cur ? "check" : "warn"; size: 28
                        color: cur ? SimpleTheme.brandGreen : SimpleTheme.warn
                    }
                    MouseArea { anchors.fill: parent; onClicked: col.sheet._pick(modelData) }
                }
            }
        }
    }
}
