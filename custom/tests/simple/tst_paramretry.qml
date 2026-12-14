// ParameterManager read retries (core src/FactSystem/ParameterRetryRules.h), SITL check 2026-12-12 (user (가) + (나)):
// a read that waits while the link is lost is neither resent nor counted, and a quiet background read that fails
// shows no popup. Before: retries ran out during the loss and "Parameter read failed: CHUTE_ENABLED" covered the fly
// screen when the link came back.
import QtQuick 2.12
import QtTest 1.12

TestCase {
    name: "ParamRetry"

    readonly property int rResend: 0
    readonly property int rWait:   1
    readonly property int rGiveUp: 2

    // runs rounds of one read: lost[i] = link lost in round i; returns the round results
    function _rounds(lost, max) {
        paramRetryTest.reset()
        var out = []
        for (var i = 0; i < lost.length; i++) out.push(paramRetryTest.round(max, lost[i], false))
        return out
    }

    function test_rounds_count_with_link() {
        compare(_rounds([false, false, false, false, false, false], 5), [rResend, rResend, rResend, rResend, rResend, rGiveUp])
        compare(paramRetryTest.retries(), 6)
    }
    function test_lost_link_does_not_count() {
        // 30 rounds (90 s) with the link lost: still waiting, nothing counted
        var lost = []
        for (var i = 0; i < 30; i++) lost.push(true)
        var r = _rounds(lost, 5)
        for (var j = 0; j < r.length; j++) compare(r[j], rWait, "round " + j)
        compare(paramRetryTest.retries(), 0)
    }
    function test_goes_on_after_link_back() {
        // 2 rounds with link, 10 lost, then the read has its 3 remaining retries before it fails
        var r = _rounds([false, false, true, true, true, true, true, true, true, true, true, true, false, false, false, false], 5)
        compare(r.slice(12), [rResend, rResend, rResend, rGiveUp])
        compare(paramRetryTest.retries(), 6)
    }
    function test_no_retries_gives_up_with_link_only() {
        paramRetryTest.reset()
        compare(paramRetryTest.round(5, true, true), rWait, "link lost: waits even with retries disabled")
        compare(paramRetryTest.round(5, false, true), rGiveUp)
    }
    function test_quiet_read_failure_not_reported() {
        verify(paramRetryTest.reportFailure(false), "a pilot's read that fails is shown")
        verify(!paramRetryTest.reportFailure(true), "a quiet background read that fails is not")
    }
}
