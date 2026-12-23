// Tuleap task 44648 (Figma v1.2 §8-A): compact alert rows, the stack order (max 2 + "+N" chip), info timeout,
// mission strip.
import QtQuick 2.12
import QtTest 1.12
import QGroundControl 1.0
import "../../res/Simple"
import "../../res/Simple/SimpleFlyRules.js" as FlyRules

Item {
    id: root
    width: 1920; height: 1080

    // the stack gives the row width (bannerWidth); 760 = the rule's maximum
    Item { id: col; width: SimpleTheme.px(760); property real bannerWidth: SimpleTheme.px(760) }
    Component { id: bannerComp; SBanner { } }
    Component { id: chipComp; SAlertMoreChip { } }
    Component { id: spyComp; SignalSpy { } }

    TestCase {
        name: "SimpleAlertStack"
        when: windowShown

        function test_compact_row() {
            var b = createTemporaryObject(bannerComp, col, { level: "warn", title: "Battery low (24 %) — returning home automatically",
                                                             detail: "About 6 min left." })
            compare(b.height, SimpleTheme.px(72))
            compare(b.width, SimpleTheme.px(760))
            var d = findChild(b, "bannerDetail")
            verify(!d.visible, "detail hidden until tapped")
            verify(findChild(b, "bannerChevron").visible)
            mouseClick(b, SimpleTheme.px(200), SimpleTheme.px(36))
            verify(b.expanded)
            verify(d.visible)
            verify(b.height > SimpleTheme.px(72))
            mouseClick(b, SimpleTheme.px(200), SimpleTheme.px(36))
            verify(!b.expanded, "second tap hides it")
            compare(b.height, SimpleTheme.px(72))
        }

        function test_detail_collapses_after_10s() {
            var b = createTemporaryObject(bannerComp, col, { title: "T", detail: "D" })
            b.expanded = true
            tryCompare(b, "expanded", false, 11500)
        }

        function test_title_one_line_elided() {
            var b = createTemporaryObject(bannerComp, col, { level: "danger", title: "Inside: Prohibited zone — a very long zone name that does not fit in one row of 760 pixels at all, never",
                                                             actionText: "Return home" })
            var t = findChild(b, "bannerTitle")
            verify(t.truncated, "elided, not wrapped")
            compare(t.lineCount, 1)
            compare(b.height, SimpleTheme.px(72), "the button stays on the title line")
            var btn = findChild(b, "bannerButton")
            verify(btn.visible)
            compare(btn.height, SimpleTheme.px(52))
            verify(t.x + t.width <= findChild(b, "bannerControls").x, "title ends before the button")
        }

        function test_decision_row_expanded() {
            var b = createTemporaryObject(bannerComp, col, { level: "warn", title: "Obstacle 6 m ahead — drone stopped · choose what to do",
                                                             actions: ["Go around", "Return home", "Hold here"] })
            verify(b.decision)
            var c = findChild(b, "bannerControls")
            compare(c.y, SimpleTheme.px(72), "choices on a row under the title")
            verify(b.height > SimpleTheme.px(72 + 52))
            verify(c.x + c.width <= b.width, "choices fit inside the row")
            var sp = createTemporaryObject(spyComp, root, { target: b, signalName: "actionAt" })
            mouseClick(c.children[3])     // children: hold, one button, the repeater, then its buttons
            compare(sp.count, 1)
        }

        function test_hold_compact() {
            var b = createTemporaryObject(bannerComp, col, { level: "danger", title: "LiDAR critical — USB full", holdText: "Hold to stop LiDAR",
                                                             actionText: "OK" })
            var h = findChild(b, "bannerHold")
            verify(h.visible)
            compare(h.height, SimpleTheme.px(52))
            verify(b.height <= SimpleTheme.px(72 + 52 + 14), "one row of controls at most")
        }

        // §8-A 6: a warn row can be closed (to the messages panel); danger rows and rows with buttons cannot
        function test_close_warn_row() {
            var w = createTemporaryObject(bannerComp, col, { level: "warn", title: "Wind is strong", detail: "D" })
            var x = findChild(w, "bannerClose")
            verify(x.visible)
            verify(findChild(w, "bannerChevron").x + findChild(w, "bannerChevron").width <= x.x, "chevron left of close")
            mouseClick(x, x.width / 2, x.height / 2)
            verify(w.expired, "closed: off the stack")
            verify(!w.expanded, "the close tap does not open the detail")
            w.show = false; w.show = true
            verify(!w.expired, "condition back: shown again")
            w.expired = true; w.level = "danger"
            verify(!w.expired, "turned danger: shown again")
            verify(!x.visible, "danger: no close")
            var a = createTemporaryObject(bannerComp, col, { level: "warn", title: "Obstacle", actionText: "Go around" })
            verify(!findChild(a, "bannerClose").visible, "row with a button: no close")
        }

        // code review high of PR #394: a closed row comes back when the alert is about something else (key), not when
        // only its numbers change
        function test_closed_row_back_on_new_key() {
            var w = createTemporaryObject(bannerComp, col, { level: "warn", title: "No-entry zone 40 m ahead", key: "A" })
            mouseClick(findChild(w, "bannerClose"), 5, 5)
            verify(w.expired)
            w.title = "No-entry zone 30 m ahead"
            verify(w.expired, "same zone, new distance: stays closed")
            w.key = "B"
            verify(!w.expired, "another zone: shown again")
            w.show = false; w.expired = true; w.key = "C"
            verify(w.expired, "not shown: nothing to bring back")
        }

        function test_info_expires() {
            var b = createTemporaryObject(bannerComp, col, { level: "info", title: "Going around", show: false })
            b.show = true
            verify(!b.expired)
            tryCompare(b, "expired", true, 9500)
            b.show = false; b.show = true
            verify(!b.expired, "shown again: back in the stack")
            var w = createTemporaryObject(bannerComp, col, { level: "warn", title: "W" })
            wait(8500)
            verify(!w.expired, "warn rows never expire")
        }

        function test_stack_order_and_limit() {
            var list = [
                { show: true,  level: "info",   shownAt: 1, title: "i" },
                { show: true,  level: "warn",   shownAt: 3, title: "w-new" },
                { show: false, level: "danger", shownAt: 0, title: "off" },
                { show: true,  level: "warn",   shownAt: 2, title: "w-old" },
                { show: true,  level: "danger", shownAt: 9, title: "d" },
                { show: true,  level: "info",   shownAt: 0, title: "i-expired", expired: true }
            ]
            var p = FlyRules.stackPick(list, 2)
            compare(p.placed.map(function(b) { return b.title }).join(","), "d,w-old")
            compare(p.hidden.map(function(b) { return b.title }).join(","), "w-new,i")
            compare(FlyRules.stackPick([], 2).placed.length, 0)
        }

        // PR #391 review: a row with buttons (the drone waits for the pilot) is never hidden behind the chip
        function test_rows_with_buttons_always_placed() {
            var list = [
                { show: true, level: "danger", shownAt: 1, title: "link" },
                { show: true, level: "danger", shownAt: 2, title: "battery" },
                { show: true, level: "warn",   shownAt: 3, title: "obstacle", hasControls: true },
                { show: true, level: "info",   shownAt: 4, title: "info" }
            ]
            var p = FlyRules.stackPick(list, 2)
            compare(p.placed.map(function(b) { return b.title }).join(","), "link,obstacle")
            compare(p.hidden.map(function(b) { return b.title }).join(","), "battery,info")
            list[0].hasControls = true; list[1].hasControls = true
            p = FlyRules.stackPick(list, 2)
            compare(p.placed.length, 3, "all rows with buttons, even above the limit")
            compare(p.hidden.map(function(b) { return b.title }).join(","), "info")
        }

        function test_info_with_button_and_hidden_rows_do_not_expire() {
            var b = createTemporaryObject(bannerComp, col, { level: "info", title: "Mission on the drone", actions: ["OK"], show: false })
            b.show = true
            verify(b.hasControls)
            var h = createTemporaryObject(bannerComp, col, { level: "info", title: "Hidden", show: false, inStack: false })
            h.show = true
            wait(8500)
            verify(!b.expired, "waits for the pilot")
            verify(!h.expired, "not on screen: the 8 s do not run")
        }

        function test_more_chip() {
            var c = createTemporaryObject(chipComp, col, { count: 0 })
            verify(!c.visible)
            c.titles = ["Battery low (24 %) — returning home automatically", "No flight zone data here"]
            c.count = 2
            verify(c.visible)
            compare(c.height, SimpleTheme.px(48))
            verify(String(findChild(c, "alertMoreCount").text).indexOf("2") >= 0)
            verify(c.width <= SimpleTheme.px(760))
            var sp = createTemporaryObject(spyComp, root, { target: c, signalName: "clicked" })
            mouseClick(c)
            compare(sp.count, 1)
        }
    }
}
