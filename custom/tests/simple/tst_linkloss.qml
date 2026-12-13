// MAVLink packet loss per stream (core src/comm/MAVLinkLossRules.h; feeds S27 and the S123 5 s loss window).
// Round 10 backlog item 28: a gap of 128 or more was not counted (a 2-3 s radio blackout = 0 lost), and a late
// older packet moved the newest sequence number back. Time in the packet tests is the main thread's running time
// (MAVLinkLossRules::StallClock: it does not advance while the main thread is stalled).
import QtQuick 2.12
import QtTest 1.12

TestCase {
    name: "LinkLoss"

    property real t: 0
    property int  seq: 0

    // a steady stream: n packets, one every `ms` ms; returns the packets counted lost
    function stream(n, ms) {
        var lost = 0
        for (var i = 0; i < n; ++i) { seq = (seq + 1) % 256; t += ms; lost += linkLossTest.packet(seq, t, -1) }
        return lost
    }
    // the next packet after `missing` packets were lost, `ms` apart
    function after(missing, ms) {
        seq = (seq + missing + 1) % 256
        t += (missing + 1) * ms
        return linkLossTest.packet(seq, t, -1)
    }
    function init() { linkLossTest.reset(); t = 0; seq = 0; linkLossTest.packet(0, 0, -1) }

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
            for (var i = 0; i < 10; ++i) { seq = (seq + 1) % 256; linkLossTest.packet(seq, t, -1) }
            t += 200
        }
        seq = (seq + 151) % 256; t += 3000
        var lost = linkLossTest.packet(seq, t, -1)
        verify(lost >= 140 && lost <= 160, "150 lost, counted " + lost)
    }
    function test_blackout_longer_than_the_sequence_range() {
        stream(300, 20)
        var lost = after(300, 20)                        // 300 lost = 44 modulo 256
        verify(lost >= 200 && lost <= 260, "at most a 5 s window of packets, counted " + lost)
    }
    // SITL 2026-12-13: 2.5 s blackout of a ~100 Hz stream = ~250 lost; the number lands a few behind the newest
    function test_blackout_landing_just_behind_the_newest() {
        stream(300, 10)                                  // 100 Hz
        var lost = after(250, 10)
        verify(lost >= 240 && lost <= 260, "counted " + lost)
        compare(linkLossTest.packet((seq + 254) % 256, t + 1, -1), 0, "a duplicate right after still is one")
    }
    function test_duplicate_and_swap_do_not_count_or_move_back() {
        stream(100, 20)
        var newest = seq
        t += 5
        compare(linkLossTest.packet(newest, t, -1), 0, "a duplicate of the newest (two radios)")
        compare(linkLossTest.packet((newest + 255) % 256, t, -1), 0, "an older packet just after")
        seq = newest
        compare(stream(10, 20), 0, "the newest number did not move back: the next packets are in order")
    }
    // review 2026-12-13 (2nd) #2: the window had shrunk to 16; a packet delayed 400 ms on a second path (20 behind,
    // 20 ms after the newest) counted ~250 lost and moved the newest number back
    function test_late_packet_20_behind_is_a_duplicate() {
        stream(100, 20)
        var newest = seq
        t += 20
        compare(linkLossTest.packet((newest + 236) % 256, t, -1), 0, "20 behind, just after the newest")
        seq = newest
        compare(stream(10, 20), 0, "the newest number stayed")
    }
    function test_swapped_pair_counts_at_most_one() {
        stream(100, 20)
        var a = seq
        t += 20
        var lost = linkLossTest.packet((a + 2) % 256, t, -1) // 2 before 1
        t += 1
        lost += linkLossTest.packet((a + 1) % 256, t, -1)
        seq = (a + 2) % 256
        lost += stream(10, 20)
        verify(lost <= 1, "counted " + lost)
    }
    function test_large_gap_after_a_silence_is_a_blackout() {
        stream(300, 20)
        compare(after(235, 20), 235, "the number lands 20 behind the newest after 4.7 s: lost, not a duplicate")
    }
    function test_slow_stream() {
        compare(stream(60, 1000), 0, "a 1 Hz stream (heartbeat only)")
        compare(after(1, 1000), 1)
    }
    function test_first_packet_and_restart() {
        linkLossTest.reset()
        compare(linkLossTest.packet(200, 99000, -1), 0, "first packet of a stream")
        compare(linkLossTest.packet(201, 99020, -1), 0)
    }

    // ---- main-thread stalls. Reviews 2026-12-13 of item 28 found a new stall case in each of 5 runs while the time was
    // taken on the main thread; now (user 2026-12-13) the time is the bytes' receive time.
    // A UDP link reads on its own thread: its receive times stay true through a main-thread stall (stallMs -1), so a
    // main-thread stall is no case at all. The cases of review runs 2 #1, 4 #1 and 5 #2 are plain blackouts:
    function test_udp_blackout_with_a_stall_inside_is_a_blackout() {
        stream(300, 10)                                  // 100 Hz
        var lost = after(250, 10)                        // 2.5 s, lands 5 behind; the stall does not change the times
        verify(lost >= 240 && lost <= 260, "counted " + lost)
        stream(300, 10)
        lost = after(220, 10)                            // 2.2 s, lands 36 behind
        verify(lost >= 210 && lost <= 230, "counted " + lost)
    }
    // ... and run 5 #1 (a packet on a second path 20 behind, in the burst after a stall) is a duplicate
    function test_udp_late_packet_after_a_stall_is_a_duplicate() {
        stream(100, 20)
        var newest = seq
        compare(linkLossTest.packet((newest + 236) % 256, t + 20, -1), 0)
    }

    // When the READING thread stalls (Serial / TCP: the main thread; any link: the whole app paused, e.g. Android in the
    // background, review run 6 #1) the read itself is late. The link's tick on its reading thread gives the stall time
    function test_stall_time_from_the_tick() {
        compare(linkLossTest.stallTime(10000, 9950, -1), -1, "tick on time, never stalled")
        compare(linkLossTest.stallTime(10000, 9950, 7000), 7000, "tick on time: the last stall")
        compare(linkLossTest.stallTime(10000, 9000, 7000), 10000, "tick 1 s overdue: stalled now")
    }
    function test_reading_thread_stall_is_not_a_loss() {
        stream(300, 20)                                  // 50 Hz
        t += 3000                                        // 3 s stall: the queued bytes are read at once
        for (var i = 0; i < 150; ++i) { seq = (seq + 1) % 256; compare(linkLossTest.packet(seq, t, t), 0) }
        compare(stream(50, 20), 0, "and after it")
    }
    function test_stall_with_a_real_gap_counts_only_the_gap() {
        stream(300, 20)
        t += 3000
        seq = (seq + 6) % 256
        compare(linkLossTest.packet(seq, t, t), 5)
    }
    // the packets buffered during a stall come at once: they must not make the measured rate faster (a later pause
    // would then add a false turn of 256)
    function test_rate_not_taken_from_the_buffered_packets() {
        stream(300, 20)                                  // 50 Hz
        t += 3000
        var stallEnd = t
        for (var i = 0; i < 150; ++i) { seq = (seq + 1) % 256; linkLossTest.packet(seq, t, stallEnd) }
        for (i = 0; i < 60; ++i) { seq = (seq + 1) % 256; t += 20; linkLossTest.packet(seq, t, stallEnd) }
        compare(after(49, 20), 49, "a 1 s pause of a 50 Hz stream: 49 lost, no extra turn")
    }
    // known limit (user 2026-12-13): a blackout with a stall of the reading thread inside counts only its gap
    // modulo 256, nothing when it lands up to 15 behind the newest
    function test_known_limit_blackout_with_a_reading_thread_stall() {
        stream(300, 10)
        seq = (seq + 251) % 256; t += 2500               // 2.5 s blackout, lands 5 behind, stall at the end
        compare(linkLossTest.packet(seq, t, t), 0)
    }
}
