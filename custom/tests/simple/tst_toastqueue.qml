// Toast turns (SimpleToastQueue.js, code review 2026-12-12 of backlog #36): a new toast waits until the shown one has
// been up 3 s; the same text is not queued twice; an urgent text (a refused flight command, a propeller warning) goes
// ahead of the others, may replace a shown ordinary text and is never dropped (review 2026-12-13 #1)
import QtQuick 2.12
import QtTest 1.12
import "../../res/Simple/SimpleToastQueue.js" as ToastQueue

TestCase {
    name: "SimpleToastQueue"

    function texts(q) { return q.map(function (it) { return it.t }) }
    function urgent(t) { return { t: t, urgent: true } }

    function test_burst_keeps_every_text_in_order() {
        var q = []
        q = ToastQueue.add(q, "Tether action unavailable", "Drone: A")      // FC warning right after a refusal
        q = ToastQueue.add(q, "Tether action unavailable", "Drone: B")
        compare(texts(q), ["Drone: A", "Drone: B"], "the refusal stays shown, both warnings wait")
    }
    function test_same_text_not_twice() {
        var q = ToastQueue.add([], "X", "X")
        compare(q.length, 0, "the shown text")
        q = ToastQueue.add(ToastQueue.add([], "X", "Y"), "X", "Y")
        compare(texts(q), ["Y"], "a waiting text")
        compare(ToastQueue.add([], "X", "").length, 0, "empty text")
    }
    function test_long_burst_drops_the_oldest() {
        var q = []
        for (var i = 0; i < 8; ++i) q = ToastQueue.add(q, "shown", "t" + i, 6)
        compare(q.length, 6)
        compare(q[0].t, "t2")
        compare(q[5].t, "t7")
    }
    function test_wait_until_the_shown_text_had_its_turn() {
        compare(ToastQueue.waitMs(1000, 1000), ToastQueue.minMs, "just shown: full minimum")
        compare(ToastQueue.waitMs(1000, 2500), ToastQueue.minMs - 1500)
        compare(ToastQueue.waitMs(1000, 9000), 1, "already long enough: next at once")
        verify(ToastQueue.minMs < ToastQueue.fullMs)
    }

    // review 2026-12-13 #1: a tether refusal waited behind FC warnings (up to 6 x 3 s) or was pushed out of the queue
    function test_urgent_goes_ahead_of_ordinary_texts() {
        var q = []
        q = ToastQueue.add(q, "Drone: A", "Drone: B")
        q = ToastQueue.add(q, "Drone: A", "Drone: C")
        q = ToastQueue.add(q, "Drone: A", urgent("Power OFF not sent"))
        q = ToastQueue.add(q, "Drone: A", urgent("Land not sent"))
        compare(texts(q), ["Power OFF not sent", "Land not sent", "Drone: B", "Drone: C"], "urgent first, in their own order")
    }
    function test_urgent_is_never_dropped() {
        var q = ToastQueue.add([], "Drone: A", urgent("Power OFF not sent"), 6)
        for (var i = 0; i < 10; ++i) q = ToastQueue.add(q, "Drone: A", "Drone: w" + i, 6)
        compare(q.length, 6)
        compare(q[0].t, "Power OFF not sent", "the refusal stays at the head")
        compare(q[1].t, "Drone: w5", "the oldest ordinary texts were dropped")
        compare(q[5].t, "Drone: w9")
    }
    function test_waiting_text_becomes_urgent() {
        var q = ToastQueue.add(ToastQueue.add([], "S", "Drone: A"), "S", "R")
        q = ToastQueue.add(q, "S", urgent("R"))
        compare(texts(q), ["R", "Drone: A"])
        verify(q[0].urgent)
    }
    function test_urgent_replaces_a_shown_ordinary_text_only() {
        verify(ToastQueue.preempts(false, urgent("R")), "an FC warning on screen gives way at once")
        verify(!ToastQueue.preempts(true, urgent("R")), "another urgent text keeps its turn")
        verify(!ToastQueue.preempts(false, { t: "Drone: B" }), "ordinary texts wait")
    }
    function test_requeue_put_back_after_the_urgent_ones() {
        var q = ToastQueue.add([], "S", urgent("R2"))
        q = ToastQueue.add(q, "S", "Drone: B")
        q = ToastQueue.requeue(q, { t: "Drone: A", key: "A" })
        compare(texts(q), ["R2", "Drone: A", "Drone: B"], "the replaced text gets the next ordinary turn")
        compare(q[1].key, "A", "its key is kept")
    }

    // review 2026-12-13 (2nd) #2: the text an urgent one replaced was the first one dropped in a burst
    function test_requeued_text_survives_a_burst() {
        var q = ToastQueue.requeue([], { t: "Drone: A", key: "A" }, 6)
        for (var i = 0; i < 8; ++i) q = ToastQueue.add(q, "Urgent R", "Drone: w" + i, 6)
        compare(q.length, 6)
        compare(q[0].t, "Drone: A", "the replaced text keeps the next ordinary turn")
        compare(q[1].t, "Drone: w3", "the oldest other texts were dropped")
    }
    function test_requeue_keeps_the_limit() {
        var q = []
        for (var i = 0; i < 6; ++i) q = ToastQueue.add(q, "S", "w" + i, 6)
        q = ToastQueue.requeue(q, { t: "Drone: A" }, 6)
        compare(q.length, 6)
        compare(q[0].t, "Drone: A")
        compare(q[1].t, "w1", "the oldest other text made room")
    }
    // review 2026-12-13 (2nd) #1: a warning counts as seen only after a full turn on screen
    function test_counts_as_seen_after_a_full_turn() {
        verify(!ToastQueue.seen(1000, 1050), "replaced after 50 ms: not seen")
        verify(!ToastQueue.seen(1000, 1000 + ToastQueue.minMs - 1))
        verify(ToastQueue.seen(1000, 1000 + ToastQueue.minMs))
    }
    // review 2026-12-13 (3rd) #1: the turn timer may end a few ms before Date.now() says minMs passed (animation
    // clock, 15 ms clock steps): a text whose turn timer ended counts as read whatever the clock says
    function test_turn_end_counts_as_read() {
        verify(ToastQueue.readAtLeave(true, 1000, 1000 + ToastQueue.minMs - 15), "turn timer ended 15 ms early: read")
        verify(!ToastQueue.readAtLeave(false, 1000, 1050), "replaced by an urgent text after 50 ms: not read")
        verify(ToastQueue.readAtLeave(false, 1000, 1000 + ToastQueue.minMs), "replaced after a full turn: read")
    }
}
