/****************************************************************************
 * AQGC Simple UI — S03 take-off: height presets + slide to take off (Arm + Takeoff in one step)
 ****************************************************************************/
import QtQuick 2.12
import QGroundControl 1.0
import "."

SPanel {
    id: sheet
    property real altitude: 10
    // the drone's altitude fence lowers the maximum (SimpleVehicleState.fenceCeilingM; NaN = none; code review round 5 #12)
    property real fenceCeilingM: NaN
    readonly property real _appMax: Number(QGroundControl.settingsManager.flyViewSettings.guidedMaximumAltitude.rawValue)
    readonly property real _max: isFinite(fenceCeilingM) ? Math.floor(Math.min(_appMax, fenceCeilingM)) : _appMax
    readonly property bool _byFence: isFinite(fenceCeilingM) && fenceCeilingM < _appMax
    // the sheet lives for the session: a lower Maximum altitude set later must also lower the stored height
    // (code review round 4 #11; the slide sends safeAltitude, clamped again there)
    readonly property real safeAltitude: Math.min(altitude, _max)
    on_MaxChanged: if (altitude > _max) altitude = _max
    signal confirmed()

    // v1.2 S03: description, four height choices (selected = tint + green border), slide (no stepper)
    width:  SimpleTheme.px(900)
    height: SimpleTheme.px(_byFence ? 436 : 400)
    title:  qsTr("Take off")
    titleIcon: "takeoff"
    onVisibleChanged: if (visible) { slider.reset(); if (altitude > _max) altitude = _max }

    Column {
        anchors.fill: parent
        spacing: SimpleTheme.px(20)
        SText {
            width: parent.width
            text: qsTr("The drone arms its motors, climbs to %1 m and holds position. Maximum %2 m.").arg(sheet.altitude).arg(sheet._max)
            size: 22; color: SimpleTheme.textSecondary; wrapMode: Text.WordWrap
        }
        SText {
            visible: sheet._byFence; width: parent.width; size: 22; color: SimpleTheme.textSecondary; wrapMode: Text.WordWrap
            text: qsTr("The drone's altitude fence limits the height to %1.").arg(sheet._max + " m")
        }
        Row {
            spacing: SimpleTheme.px(16)
            Repeater {
                model: [5, 10, 20, 30]
                SButton {
                    width: (sheet.bodyItem.width - SimpleTheme.px(16) * 3) / 4
                    designHeight: 80; textSize: 26
                    text: Math.min(modelData, sheet._max) + " m"
                    kind: sheet.altitude === Math.min(modelData, sheet._max) ? "selected" : "secondary"
                    onClicked: sheet.altitude = Math.min(modelData, sheet._max)
                }
            }
        }
        SSlideConfirm {
            id: slider
            width: parent.width
            text: qsTr("Slide to take off")
            onConfirmed: sheet.confirmed()
        }
    }
}
