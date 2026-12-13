// MAVLink packet loss per stream (core src/comm/MAVLinkLossRules.h; feeds S27 and the S123 5 s loss window).
// Round 10 backlog item 28: a gap of 128 or more was not counted (a 2-3 s radio blackout = 0 lost), and a late
// older packet moved the newest sequence number back.
import QtQuick 2.12
import QtTest 1.12

TestCase {
    name: "LinkLoss"

    property real t: 0
    property int  seq: 0

    // a steady stream: n packets, one every `ms` ms; returns the packets counted lost
    function stream(n, ms) {
        var lost = 0
        for (var i = 0; i < n; ++i) { seq = (seq + 1) % 256; t += ms; lost += linkLossTest.packet(seq, t) }
        return lost
    }
    // the next packet after `missing` packets were lost, `ms` apart
    function after(missing, ms) {
        seq = (seq + missing + 1) % 256
        t += (missing + 1) * ms
        return linkLossTest.packet(seq, t)
    }
    function init() { linkLossTest.reset(); t = 0; seq = 0; linkLossTest.packet(0, 0) }

    function test_steady_stream_loses_nothing() {
        compare(stream(600, 20), 0)
    }
    function test_small_gap_is_counted() {
        stream(100, 20)
        compare(after(5, 20), 5)
    }
    function test_burst_of_200_is_counted() {
        stream(300, 20)                                  // 50 packets / s
        compare(after(200, 20), 200, "a 4 s blackout of one 50 Hz stream")
    }
    function test_burst_of_150_with_bursty_arrival() {
        // packets come in bunches (one radio frame of 10 packets every 200 ms = 50 / s): the rate is still 50 / s
        for (var b = 0; b < 30; ++b) {
            for (var i = 0; i < 10; ++i) { seq = (seq + 1) % 256; linkLossTest.packet(seq, t) }
            t += 200
        }
        seq = (seq + 151) % 256; t += 3000
        var lost = linkLossTest.packet(seq, t)
        verify(lost >= 140 && lost <= 160, "150 lost, counted " + lost)
    }
    function test_blackout_longer_than_the_sequence_range() {
        stream(300, 20)
        var lost = after(300, 20)                        // 300 lost = 44 modulo 256
        verify(lost >= 200, "a 6 s blackout counts at least a 5 s window of packets, counted " + lost)
        verify(lost <= 260, "no more than a 5 s window of packets, counted " + lost)
    }
    function test_duplicate_and_swap_do_not_count_or_move_back() {
        stream(100, 20)
        var newest = seq
        t += 5
        compare(linkLossTest.packet(newest, t), 0, "a duplicate of the newest (two radios)")
        compare(linkLossTest.packet((newest + 255) % 256, t), 0, "an older packet just after")
        seq = newest
        compare(stream(10, 20), 0, "the newest number did not move back: the next packets are in order")
    }
    function test_swapped_pair_counts_at_most_one() {
        stream(100, 20)
        var a = seq
        t += 20
        var lost = linkLossTest.packet((a + 2) % 256, t) // 2 before 1
        t += 1
        lost += linkLossTest.packet((a + 1) % 256, t)
        seq = (a + 2) % 256
        lost += stream(10, 20)
        verify(lost <= 1, "counted " + lost)
    }
    function test_old_number_after_a_long_silence_is_a_blackout() {
        stream(300, 20)
        seq = (seq + 246) % 256                          // 245 lost: the number lands 10 behind the newest
        t += 246 * 20
        var lost = linkLossTest.packet(seq, t)
        verify(lost >= 200, "not a duplicate after 5 s of silence, counted " + lost)
    }
    function test_slow_stream() {
        compare(stream(60, 1000), 0, "a 1 Hz stream (heartbeat only)")
        compare(after(1, 1000), 1)
    }
    function test_first_packet_and_restart() {
        linkLossTest.reset()
        compare(linkLossTest.packet(200, 99000), 0, "first packet of a stream")
        compare(linkLossTest.packet(201, 99020), 0)
    }
}
