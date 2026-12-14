// Fly-screen sheet rules (SimpleFlyRules.js): which sheet closes, may open and may be confirmed in the drone's state
// (round 10 backlog items 3 / 4)
import QtQuick 2.12
import QtTest 1.12
import "../../res/Simple/SimpleFlyRules.js" as FlyRules

TestCase {
    name: "SimpleFlyRules"

    // a drone flying normally; `extra` overrides fields
    function st(extra) {
        var s = { lost: false, critical: false, landing: false, state: "flying", readyToTakeOff: false,
                  showChangeAlt: true, showGotoLocation: true }
        for (var k in extra) s[k] = extra[k]
        return s
    }

    // existing rules kept
    function test_existing_rules() {
        verify(!FlyRules.closes("rtl", st({})))
        verify(FlyRules.closes("rtl", st({ state: "ground" })))
        verify(FlyRules.closes("land", st({ state: "ground" })))
        verify(FlyRules.closes("takeoff", st({ state: "flying", readyToTakeOff: true })))
        verify(FlyRules.closes("takeoff", st({ state: "ground", readyToTakeOff: false })))
        verify(!FlyRules.closes("takeoff", st({ state: "ground", readyToTakeOff: true })))
        verify(FlyRules.closes("gohere", st({ state: "returning" })))
        verify(FlyRules.closes("altitude", st({ showChangeAlt: false })))
        verify(FlyRules.closes("gohere", st({ showGotoLocation: false })))
        verify(FlyRules.closes("rtl", st({ critical: true })))
        verify(!FlyRules.closes("", st({ lost: true })))
        verify(!FlyRules.closes("chip", st({ lost: true })))
    }

    // item 3: a failsafe landing must not be turned into a return by a sheet left open
    function test_rtl_closes_when_landing() {
        verify(FlyRules.closes("rtl", st({ state: "returning", landing: true })))
        compare(FlyRules.refusal("rtl", st({ state: "returning", landing: true })), "landing")
        // a return (RTL) in progress: a Land here stays possible
        verify(!FlyRules.closes("land", st({ state: "returning", landing: false })))
        compare(FlyRules.refusal("land", st({ state: "returning" })), "")
    }

    // item 4: nothing that sends to the drone while the link is lost
    function test_lost_closes_and_refuses_command_sheets() {
        var lost = st({ lost: true, state: "lost" })
        var names = ["takeoff", "mission", "rtl", "land", "gohere", "sethome", "altitude", "more", "mode", "waypoint"]
        for (var i = 0; i < names.length; i++) {
            verify(FlyRules.closes(names[i], lost), names[i] + " closes on lost")
            compare(FlyRules.refusal(names[i], lost), "lost", names[i] + " refused on lost")
        }
        // views and the station's own sheets stay (no drone command)
        var views = ["chip", "messages", "coords", "preflight", "tetheroff", "tethernp"]
        for (var j = 0; j < views.length; j++) {
            verify(!FlyRules.closes(views[j], lost), views[j] + " stays")
            compare(FlyRules.refusal(views[j], lost), "", views[j] + " allowed")
        }
    }

    // item 4: a critical battery while returning must not cancel an Advanced emergency-stop hold in More
    function test_more_stays_on_critical_battery() {
        verify(!FlyRules.closes("more", st({ critical: true, state: "returning" })))
        compare(FlyRules.refusal("more", st({ critical: true, state: "returning" })), "")
    }

    // the S118 emergency stop sheet is never closed or refused by these rules (the core resends it; S118 shows the result)
    function test_estop_never_closed() {
        verify(!FlyRules.closes("estop", st({ lost: true, state: "lost" })))
        verify(!FlyRules.closes("estop", st({ critical: true })))
        compare(FlyRules.refusal("estop", st({ lost: true, state: "lost" })), "")
    }
    // item 6: full-screen video hides the banners
    function test_full_screen_rules() {
        verify(FlyRules.bannerEndsFullScreen("warn"))
        verify(FlyRules.bannerEndsFullScreen("danger"))
        verify(!FlyRules.bannerEndsFullScreen("info"))
        verify(!FlyRules.bannerEndsFullScreen("ok"))
        verify(!FlyRules.fullScreenRefused([]))
        verify(!FlyRules.fullScreenRefused([{ show: true, level: "warn" }, { show: false, level: "danger" }]))
        verify(FlyRules.fullScreenRefused([{ show: true, level: "warn" }, { show: true, level: "danger" }]))
    }
}
