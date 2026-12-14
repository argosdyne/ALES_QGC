import QtQuick 2.12
import QGroundControl.FactSystem 1.0
import "."

// S120 (code review round 6 #9, Figma 672:8016): deploy the parachute with a 3 s hold (Vehicle.deployParachute =
// MAV_CMD_DO_PARACHUTE release). The classic toolbar had it (PARA ARMED / OFF + confirm); it went with the classic UI.
// Shown only for a drone with the CHUTE_ENABLED parameter: a card when it is on, one grey line when it is off
// (read again from the drone while shown: an RC switch changes it in the drone's memory only).
// The firmware decides the rest (too low, landed, disabled) and reports it as a message.
// Used in the S118 emergency sheet (Simple mode) and the S78 More sheet (Advanced mode).
Item {
    id: pc
    property var  vehicle:   null
    property bool canDeploy: false      // armed, flying and the link up (the caller's flight state)
    signal deployed()

    readonly property bool available: !!vehicle && vehicle.parachuteAvailable
    readonly property bool on:        available && vehicle.parachuteEnabled

    visible: available
    implicitHeight: !available ? 0 : on ? card.height : offRow.height

    // CHUTE_ALT_MIN: FactPanelController only once the parameters are ready (parachuteAvailable implies it)
    SFactLoader { id: fpc; vehicle: pc.vehicle; when: pc.available }   // rebuilt for another drone (round 5 cut V18)
    readonly property var _minAlt: pc.on && fpc.item && fpc.item.parameterExists(-1, "CHUTE_ALT_MIN")
                                   ? fpc.item.getParameterFact(-1, "CHUTE_ALT_MIN", false) : null

    // Round 10 backlog #29: an RC switch (RCx_OPTION 21 Parachute Enable) turns the parachute on or off only in the
    // drone's memory; the CHUTE_ENABLED the app loaded at connect stays as it was. While the card is shown (S118 / S78
    // open) CHUTE_ENABLED is read again from the drone every 5 s, so the deploy control follows the switch
    // (Vehicle.parachuteEnabled follows the parameter). A read only: nothing is sent to the parachute.
    // Every read restarts ParameterManager's one shared 3 s answer timeout: the interval is longer than it, so retries
    // and "write failed" of other parameters still happen (review 2026-12-10 (23)). Reads go on while a write waits:
    // skipping them held the deploy control back up to ~18 s while one write retried (review 2026-12-10 (24)); when the
    // writes end, one read at once. Not while CHUTE_ENABLED itself is being written: the drone's answer to the read (the
    // old value) would end that write as confirmed, with no retry and no "write failed" (review 2026-12-11 #3).
    // Quiet read (SITL check 2026-12-12, user option A): if it fails (a link loss), no "Parameter read failed" popup
    // over the fly screen; the next round tells the value. Core also counts no retries while the link is lost (B).
    function _reread() {
        if (!fpc.item || !pc.vehicle) return
        if (pc.vehicle.parameterManager.parameterWritePending(-1, "CHUTE_ENABLED")) return
        pc.vehicle.parameterManager.refreshParameterQuiet(-1, "CHUTE_ENABLED")
        rereadTimer.restart()                                        // keep reads at least 5 s apart
    }
    onVisibleChanged: if (visible) _reread()
    Connections { target: fpc; function onLoaded() { if (pc.visible) pc._reread() } }
    Connections {
        target: pc.vehicle ? pc.vehicle.parameterManager : null
        ignoreUnknownSignals: true
        function onPendingWritesChanged() { if (pc.visible && !pc.vehicle.parameterManager.pendingWrites) pc._reread() }
    }
    Timer {
        id: rereadTimer
        interval: 5000; repeat: true
        running: pc.visible && !!fpc.item
        onTriggered: pc._reread()
    }

    Row {
        id: offRow
        visible: pc.available && !pc.on
        width: parent.width
        spacing: SimpleTheme.px(12)
        SIcon { name: "info"; size: 28; color: SimpleTheme.textTertiary }
        SText { width: offRow.width - SimpleTheme.px(40); wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textTertiary
                text: qsTr("The parachute is off on this drone (CHUTE_ENABLED 0).") }
    }

    Rectangle {
        id: card
        visible: pc.on
        width: parent.width; height: col.height + SimpleTheme.px(44); radius: SimpleTheme.px(16)
        color: SimpleTheme.tint(SimpleTheme.warn); border.width: SimpleTheme.px(2); border.color: SimpleTheme.warn
        Column {
            id: col
            x: SimpleTheme.px(28); y: SimpleTheme.px(22); width: parent.width - SimpleTheme.px(56)
            spacing: SimpleTheme.px(14)
            SText { text: qsTr("Deploy parachute"); size: 30; medium: true; color: SimpleTheme.warn }
            SText {
                width: parent.width; wrapMode: Text.WordWrap; size: 24; color: SimpleTheme.textSecondary
                text: pc._minAlt
                      ? qsTr("The motors stop and the parachute opens. Use it when the drone cannot fly safely any more. It opens only in flight, at least %1 high.")
                            .arg(pc._minAlt.valueString + " " + pc._minAlt.units)
                      : qsTr("The motors stop and the parachute opens. Use it when the drone cannot fly safely any more. It opens only in flight.")
            }
            SHoldButton {
                objectName: "parachuteHold"
                width: parent.width; designHeight: 88; holdMs: 3000; fillColor: SimpleTheme.warn
                text: qsTr("Hold 3 s to deploy the parachute")
                enabled_: pc.canDeploy
                onActivated: { pc.vehicle.deployParachute(); pc.deployed() }
            }
        }
    }
}
