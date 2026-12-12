// Round 10 backlog item 5: modal SSheet popups lie in Overlay.overlay above every page. A critical alert or the
// emergency-stop combo brings the pilot back to the fly screen: SimpleAlerts.closeSheets() closes them there.
import QtQuick 2.12
import QtQuick.Controls 2.12
import QtTest 1.12
import QGroundControl 1.0
import "../../res/Simple"

Item {
    id: root
    width: 1920; height: 1080

    Component { id: sheetComp; SSheet { title: "Sheet" } }
    Component { id: spyComp; SignalSpy { } }
    // the fly overlay is hidden in full-screen video: its banners' `visible` reads false then
    Item { id: hiddenParent; visible: false
        SBanner { id: banner; show: false; level: "warn"; title: "Banner" } }

    TestCase {
        name: "SimpleAlertSheets"
        when: windowShown

        function test_alert_closes_open_sheets() {
            var a = createTemporaryObject(sheetComp, root)
            var b = createTemporaryObject(sheetComp, root)
            a.open(); b.open()
            tryCompare(a, "opened", true); tryCompare(b, "opened", true)
            SimpleAlerts.closeSheets()
            tryCompare(a, "visible", false); tryCompare(b, "visible", false)
        }

        // a locked sheet is a running ground step that only its own buttons end (CompassMot): it stays
        function test_locked_sheet_stays() {
            var a = createTemporaryObject(sheetComp, root, { locked: true })
            a.open()
            tryCompare(a, "opened", true)
            SimpleAlerts.closeSheets()
            wait(50)
            verify(a.visible)
            a.locked = false
            a.close()
        }
            // item 6: a banner of a hidden overlay still reports that it appeared (and when it turns to danger)
        function test_banner_appears_while_hidden() {
            var sp = createTemporaryObject(spyComp, root, { target: banner, signalName: "appeared" })
            banner.show = true
            compare(sp.count, 1)
            verify(!banner.visible, "hidden with its parent")
            banner.level = "danger"
            compare(sp.count, 2)
            banner.level = "warn"
            compare(sp.count, 2)
            banner.show = false
            banner.level = "danger"
            compare(sp.count, 2, "not while hidden by its own state")
        }
}
}
