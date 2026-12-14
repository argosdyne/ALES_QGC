/****************************************************************************
 * AQGC Simple UI — alert hooks shared by every page (round 10 backlog item 5).
 * SSheet popups are modal and lie in Overlay.overlay above every page, so a sheet left open in Settings or Vehicle
 * setup covered the fly screen after a critical alert (link lost in flight, low battery while returning) or the
 * emergency-stop combo brought the pilot back there. SimpleRoot calls closeSheets() then; every SSheet that is not
 * `locked` closes (a locked sheet is a running ground step that only its own buttons end, e.g. CompassMot).
 ****************************************************************************/
pragma Singleton
import QtQuick 2.12

QtObject {
    signal closeSheets()
}
