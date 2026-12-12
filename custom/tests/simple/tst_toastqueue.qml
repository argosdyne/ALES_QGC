// Toast turns (SimpleToastQueue.js, code review 2026-12-12 of backlog #36): a new toast waits until the shown one has
// been up 3 s; nothing is lost in a burst, the same text is not queued twice
import QtQuick 2.12
import QtTest 1.12
import "../../res/Simple/SimpleToastQueue.js" as ToastQueue

TestCase {
    name: "SimpleToastQueue"

    function test_burst_keeps_every_text_in_order() {
        var q = []
        q = ToastQueue.add(q, "Tether action unavailable", "Drone: A")      // FC warning right after a refusal
        q = ToastQueue.add(q, "Tether action unavailable", "Drone: B")
        compare(q, ["Drone: A", "Drone: B"], "the refusal stays shown, both warnings wait")
    }
    function test_same_text_not_twice() {
        var q = ToastQueue.add([], "X", "X")
        compare(q.length, 0, "the shown text")
        q = ToastQueue.add(["Y"], "X", "Y")
        compare(q, ["Y"], "a waiting text")
        compare(ToastQueue.add([], "X", "").length, 0, "empty text")
    }
    function test_long_burst_drops_the_oldest() {
        var q = []
        for (var i = 0; i < 8; ++i) q = ToastQueue.add(q, "shown", "t" + i, 6)
        compare(q.length, 6)
        compare(q[0], "t2")
        compare(q[5], "t7")
    }
    function test_wait_until_the_shown_text_had_its_turn() {
        compare(ToastQueue.waitMs(1000, 1000), ToastQueue.minMs, "just shown: full minimum")
        compare(ToastQueue.waitMs(1000, 2500), ToastQueue.minMs - 1500)
        compare(ToastQueue.waitMs(1000, 9000), 1, "already long enough: next at once")
        verify(ToastQueue.minMs < ToastQueue.fullMs)
    }
}
