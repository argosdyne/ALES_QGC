// fence / rally controller double for tst_geosource.qml (own file: an inline component overflowed the stack)
import QtQuick 2.12

QtObject {
    property bool supported: true
    property bool syncInProgress: false
    property int  serial: 0
    property bool ok: false
    property bool requested: false
    property bool isEmpty: true
    signal loadComplete()
    function lastLoadSerial() { return serial }
    function lastLoadSucceeded() { return ok }
    function loadFromVehicle() { requested = true; syncInProgress = true }
    // the core: transaction off, then (Plan view) loadComplete only when asked for or the plan is empty
    function finishRead(success) {
        ok = success; serial++
        syncInProgress = false
        if (requested || isEmpty) loadComplete()
        requested = false
    }
    function write() { syncInProgress = true; syncInProgress = false }

}
