// MAVLink 2 signing helper (src/comm/MAVLinkSigning, Figma S66): key, fingerprint, timestamp units, link states,
// accept / drop rules. Uses the signingTest hooks of the test runner (main.cpp).
import QtQuick 2.12
import QtTest 1.12

TestCase {
    name: "MAVLinkSigning"

    readonly property int noKey: 0
    readonly property int notProtected: 1
    readonly property int protectedLink: 2
    readonly property int mismatch: 3
    readonly property int heartbeat: 0
    readonly property int radioStatus: 109

    function init() {
        signingTest.removeKey()
        signingTest.resetFeedClock()
        for (var c = 1; c <= 3; c++) signingTest.clearChannel(c)
        for (var s = 1; s <= 3; s++) signingTest.forgetSystem(s)
    }
    function cleanupTestCase() { init() }

    // ---- basic
    function test_fingerprint_and_timestamp() {
        var fp = signingTest.fingerprintOf(7)
        verify(/^[0-9A-F]{4}…[0-9A-F]{4}$/.test(fp), fp)
        verify(signingTest.fingerprintOf(7) !== signingTest.fingerprintOf(8))
        compare(signingTest.fingerprint(), "", "no key, no fingerprint")
        // 10 microsecond units since 2015-01-01
        var expected = (Date.now() - 1420070400000) * 100
        verify(Math.abs(signingTest.timestampNow() - expected) < 100 * 2000, "timestamp in 10 us units")
    }
    function test_pairing_states() {
        signingTest.setKey(7)
        verify(signingTest.hasKey())
        compare(signingTest.fingerprint(), signingTest.fingerprintOf(7))
        signingTest.initChannel(1)
        compare(signingTest.state(1), notProtected, "key here, drone not paired yet")
        verify(signingTest.feed(1, heartbeat, 0), "unpaired drone: unsigned packets accepted")
        compare(signingTest.state(1), notProtected)
        verify(signingTest.feed(1, heartbeat, 7), "packet signed with our key")
        compare(signingTest.state(1), protectedLink)
    }
    function test_protected_link_drops() {
        signingTest.setKey(7); signingTest.initChannel(1)
        signingTest.feed(1, heartbeat, 7)
        compare(signingTest.state(1), protectedLink)
        verify(!signingTest.feed(1, heartbeat, 0), "unsigned packet dropped on a protected link")
        verify(signingTest.feed(1, radioStatus, 0), "RADIO_STATUS from the radio is accepted unsigned")
        verify(!signingTest.feed(1, heartbeat, 9), "packet signed with another key dropped")
        verify(signingTest.feed(1, heartbeat, 7), "our key still accepted")
        compare(signingTest.state(1), protectedLink, "stays protected")
    }
    // code review round 5, cut V19: protection is per system, not per link
    function test_second_drone_on_protected_link() {
        signingTest.setKey(7); signingTest.initChannel(1)
        signingTest.feed(1, heartbeat, 7)                              // drone 1 paired
        compare(signingTest.state(1), protectedLink)
        verify(signingTest.feed(1, heartbeat, 0, 0, 2), "unpaired drone 2 on the same port: shown")
        verify(signingTest.feed(1, heartbeat, 9, 0, 3), "drone 3 paired with another app: shown")
        verify(!signingTest.feed(1, heartbeat, 0, 0, 1), "paired drone 1 unsigned: dropped")
        verify(!signingTest.feed(1, heartbeat, 9, 0, 1), "paired drone 1 with another key: dropped")
        compare(signingTest.state(1), protectedLink)
    }
    function test_bridge_ping_unsigned() {
        signingTest.setKey(7); signingTest.initChannel(1)
        signingTest.feed(1, heartbeat, 7)
        verify(signingTest.feed(1, 4, 0, 0, 1, 240), "UDP bridge Local / LTE PING (component 240) accepted unsigned")
        verify(!signingTest.feed(1, 4, 0, 0, 1, 1), "an unsigned PING from the autopilot component is dropped")
    }
    // code review round 5, cut V21: a drone clock ahead of the tablet raises our timestamps on its channel and on
    // channel 0 (messages packed with the plain encode functions), or the drone refuses them as too old
    function test_drone_clock_ahead_raises_channel0() {
        signingTest.setKey(7); signingTest.initChannel(2)
        var ahead = signingTest.timestampNow() + 300 * 1e5             // drone 5 min ahead
        verify(signingTest.feed(2, heartbeat, 7, -300))
        verify(signingTest.channelTimestamp(2) >= ahead - 1e5, "drone link follows the drone clock")
        verify(signingTest.channelTimestamp(0) >= ahead - 1e5, "channel 0 follows it too")
    }
    // code review 8 #15: a new link is not protected until the drone signs there, but a paired drone's id stays
    // paired (no unsigned packets in its name on a new port) until its Vehicle is gone
    function test_new_link_forgets_systems() {
        signingTest.setKey(7); signingTest.initChannel(1)
        signingTest.feed(1, heartbeat, 7)
        signingTest.clearChannel(1); signingTest.initChannel(1)
        compare(signingTest.state(1), notProtected, "a new link: not protected until the drone signs again")
        verify(!signingTest.feed(1, heartbeat, 0), "the paired id still refuses unsigned autopilot packets")
        signingTest.forgetSystem(1)
        verify(signingTest.feed(1, heartbeat, 0), "its Vehicle is gone: another drone with id 1 is shown")
        verify(signingTest.feed(1, heartbeat, 7), "the paired drone signs again")
        verify(!signingTest.feed(1, heartbeat, 0), "and is protected again")
    }
    // code review 8 #2: a paired id signing with another key on a link where it has not signed yet
    function test_paired_other_key_on_new_link() {
        signingTest.setKey(7); signingTest.initChannel(1); signingTest.initChannel(2)
        signingTest.feed(1, heartbeat, 7)
        verify(!signingTest.feed(2, heartbeat, 9), "another key in the paired drone's name on a second port: dropped")
        verify(signingTest.feed(2, heartbeat, 9, 0, 3), "another drone (id 3) with another key: shown")
        verify(signingTest.feed(2, heartbeat, 7), "the paired drone on the second port")
    }
    // code review 8 #1: unsigned payload components of a paired drone may not report flight state
    function test_payload_component_flight_state() {
        signingTest.setKey(7); signingTest.initChannel(1)
        signingTest.feed(1, heartbeat, 7)
        verify(!signingTest.feed(1, 242, 0, 0, 1, 25), "HOME_POSITION from component 25 unsigned: dropped")
        verify(signingTest.feed(1, 4, 0, 0, 1, 25), "PING (no flight state) from component 25: kept")
        verify(signingTest.feed(1, 242, 7, 0, 1, 1), "signed HOME_POSITION from the autopilot")
        verify(signingTest.feed(1, 242, 0, 0, 2, 25), "an unpaired drone's component: kept")
    }
    // code review 10 #27: SETUP_SIGNING carries the key in clear and must never reach the .tlog
    function test_tlog_without_setup_signing() {
        compare(signingTest.tlogKeeps("s"), "", "a SETUP_SIGNING alone is not logged")
        compare(signingTest.tlogKeeps("s", true), "", "nor signed with the old key")
        compare(signingTest.tlogKeeps("h"), "h", "other packets are logged")
        compare(signingTest.tlogKeeps("hsh"), "hh", "only the SETUP_SIGNING is left out of a joined buffer")
        compare(signingTest.tlogKeeps("hsh", true), "hh")
        verify(signingTest.tlogKeeps("xs") !== "KEY", "a buffer that does not start at a frame never keeps the key")
        compare(signingTest.tlogKeeps("hx"), "h?3", "short junk after a frame is kept")
    }
    // ---- one key per drone (code review 10 #26)
    function test_pairing_second_drone_keeps_first() {
        signingTest.initChannel(1)
        var a = signingTest.beginPairing(1, 1, 7, "boardA")
        verify(a > 0)
        compare(signingTest.channelSignsWith(1), 7, "the channel signs with the new key at once")
        verify(signingTest.feed(1, heartbeat, 7), "drone A answers with its new key")
        compare(signingTest.systemKey(1), signingTest.fingerprintOf(7), "drone A is bound to key 7")
        // drone swap: A is gone, B (same system id) is paired with this tablet
        signingTest.forgetSystem(1)
        signingTest.clearChannel(1); signingTest.initChannel(1)
        signingTest.beginPairing(1, 1, 8, "boardB")
        verify(signingTest.feed(1, heartbeat, 8), "drone B answers with its own key")
        compare(signingTest.keyCount(), 2, "drone A's key is still here")
        compare(signingTest.keyList(), [signingTest.fingerprintOf(7) + "|0|1", signingTest.fingerprintOf(8) + "|0|1"], "S66 key list: one row per drone")
        // A comes back: its key still works (pairing B did not break it)
        signingTest.forgetSystem(1)
        signingTest.clearChannel(1); signingTest.initChannel(1)
        verify(signingTest.feed(1, heartbeat, 7), "drone A signs with key 7")
        compare(signingTest.systemKey(1), signingTest.fingerprintOf(7))
        compare(signingTest.channelSignsWith(1), 7, "and the channel signs with A's key")
        verify(!signingTest.feed(1, heartbeat, 8), "now B's key in A's name is not A")
    }
    function test_repair_same_drone_replaces_its_key() {
        signingTest.initChannel(1)
        signingTest.beginPairing(1, 1, 7, "boardA")
        signingTest.feed(1, heartbeat, 7)
        signingTest.beginPairing(1, 1, 9, "boardA")
        verify(signingTest.feed(1, heartbeat, 7), "until the drone takes the new key its old key is still taken")
        compare(signingTest.systemKey(1), signingTest.fingerprintOf(7))
        verify(signingTest.feed(1, heartbeat, 9), "the drone answers with the new key")
        compare(signingTest.systemKey(1), signingTest.fingerprintOf(9))
        compare(signingTest.keyCount(), 1, "the old key of this drone is deleted")
        verify(!signingTest.feed(1, heartbeat, 7), "and no longer taken")
    }
    function test_refused_key_change_goes_back() {
        signingTest.initChannel(1)
        signingTest.beginPairing(1, 1, 7, "boardA")
        signingTest.feed(1, heartbeat, 7)
        var n = signingTest.beginPairing(1, 1, 9, "boardA")
        compare(signingTest.channelSignsWith(1), 9)
        signingTest.cancelPairing(1, 1, n)
        compare(signingTest.keyCount(), 1, "the refused key is deleted")
        compare(signingTest.channelSignsWith(1), 7, "the channel signs with the drone's old key again")
        verify(signingTest.feed(1, heartbeat, 7))
        verify(!signingTest.feed(1, heartbeat, 9), "the refused key is not taken")
    }
    function test_pairing_a_drone_with_another_apps_key() {
        signingTest.initChannel(1)
        var n = signingTest.beginPairing(1, 1, 7, "boardA")
        verify(signingTest.feed(1, heartbeat, 9), "while the pairing waits, the drone's telemetry (other app's key) is still shown")
        signingTest.cancelPairing(1, 1, n)
        compare(signingTest.keyCount(), 0)
        verify(signingTest.feed(1, heartbeat, 9))
        compare(signingTest.systemState(1, 1), mismatch, "the drone keeps the other key")
    }
    function test_board_must_match_its_key() {
        signingTest.initChannel(1)
        signingTest.beginPairing(1, 1, 7, "boardA")
        signingTest.feed(1, heartbeat, 7)
        verify(signingTest.confirmBoard(1, "boardA"), "the drone the key was made for")
        verify(!signingTest.confirmBoard(1, "boardB"), "another board with that key: refused")
        verify(!signingTest.feed(1, heartbeat, 7), "its signed packets are dropped")
        verify(!signingTest.feed(1, heartbeat, 0), "and its unsigned packets")
        compare(signingTest.systemState(1, 1), mismatch)
        signingTest.forgetSystem(1)
        verify(signingTest.feed(1, heartbeat, 7), "after its Vehicle is gone a drone with that key is taken (it may be the genuine one)")
        compare(signingTest.systemState(1, 1), mismatch, "but never shown protected before its board is checked")
        verify(!signingTest.confirmBoard(1, "boardB"), "the copied board again: refused")
        verify(!signingTest.feed(1, heartbeat, 7))
        signingTest.forgetSystem(1)
        verify(signingTest.feed(1, heartbeat, 7))
        verify(signingTest.confirmBoard(1, "boardA"), "the genuine drone")
        verify(signingTest.feed(1, heartbeat, 7))
        compare(signingTest.systemState(1, 1), protectedLink, "is protected again")
        signingTest.forgetSystem(1)
        verify(signingTest.feed(1, heartbeat, 0), "another (unpaired) drone with the id is taken")
    }
    // code review 10 #22: a lost drone closed on the ground; the next drone with that id connects like the first one
    function test_next_drone_after_forget_is_shown_as_it_is() {
        signingTest.setKey(7); signingTest.initChannel(1)
        verify(signingTest.feed(1, heartbeat, 7))
        compare(signingTest.systemState(1, 1), protectedLink)
        signingTest.forgetSystem(1)
        verify(signingTest.feed(1, heartbeat, 0), "an unpaired drone B with id 1 is taken")
        compare(signingTest.systemState(1, 1), notProtected, "and shown not protected, not as the paired drone A")
        signingTest.forgetSystem(1)
        verify(signingTest.feed(1, heartbeat, 9), "a drone B paired by another tablet is shown")
        compare(signingTest.systemState(1, 1), mismatch, "as a key mismatch")
    }
    function test_other_key_drone_forgotten_too() {
        signingTest.setKey(7); signingTest.initChannel(1)
        verify(signingTest.feed(1, heartbeat, 9))
        compare(signingTest.systemState(1, 1), mismatch)
        signingTest.forgetSystem(1)
        verify(signingTest.feed(1, heartbeat, 7), "our paired drone with that id")
        compare(signingTest.systemState(1, 1), protectedLink, "is not shown as the other tablet's drone")
    }
    // review of #26: a first key the drone did not confirm in time is kept: it may have stored it
    function test_first_key_kept_when_not_confirmed() {
        signingTest.initChannel(1)
        var n = signingTest.beginPairing(1, 1, 7, "boardA")
        signingTest.abandonPairing(1, n)
        compare(signingTest.keyCount(), 1, "the new key is kept")
        compare(signingTest.systemKey(1), "", "not bound yet")
        verify(signingTest.feed(1, heartbeat, 7), "the drone signs with it later")
        compare(signingTest.systemKey(1), signingTest.fingerprintOf(7), "and it is bound")
        compare(signingTest.systemState(1, 1), protectedLink)
    }
    // review of #26: a refused second paired drone does not move the link to its key
    function test_other_paired_drone_does_not_switch_key() {
        signingTest.initChannel(1)
        signingTest.beginPairing(1, 2, 8, "boardB")
        verify(signingTest.feed(1, heartbeat, 8, 0, 2))
        signingTest.forgetSystem(2)
        signingTest.beginPairing(1, 1, 7, "boardA")
        verify(signingTest.feed(1, heartbeat, 7))
        signingTest.vehicleAdded(1)
        compare(signingTest.channelSignsWith(1), 7)
        verify(signingTest.feed(1, heartbeat, 8, 0, 2), "drone B (refused second vehicle) is still read")
        compare(signingTest.channelSignsWith(1), 7, "the link keeps signing with the flown drone's key")
        compare(signingTest.channelSignsWith(0), 7, "and channel 0 too")
    }
    // review of #26: the key is deleted here only once the drone sends unsigned (it took the zero key)
    function test_unsigned_packets_counted() {
        signingTest.setKey(7); signingTest.initChannel(1)
        signingTest.initChannel(2)
        verify(signingTest.feed(1, heartbeat, 7))
        var n = signingTest.unsignedCount(1, 1)
        var s = signingTest.signedCount(1)
        verify(signingTest.feed(1, heartbeat, 7))
        compare(signingTest.unsignedCount(1, 1), n, "signed packets do not count as unsigned")
        compare(signingTest.signedCount(1), s + 1, "they count as signed")
        signingTest.feed(1, radioStatus, 0)
        compare(signingTest.unsignedCount(1, 1), n, "radio packets do not count")
        signingTest.feed(2, heartbeat, 0)
        compare(signingTest.unsignedCount(1, 1), n, "unsigned packets on another link do not count for this one")
        signingTest.feed(1, heartbeat, 0)
        compare(signingTest.unsignedCount(1, 1), n + 1, "the autopilot sends unsigned on this link")
    }
    // review of #26: a saved key this PC cannot read is not deleted by a save
    function test_unreadable_key_kept() {
        signingTest.setKey(7)
        signingTest.addUnreadableStoredKey()
        compare(signingTest.storedDroneCount(), 2)
        signingTest.reloadKeys()
        compare(signingTest.keyCount(), 1, "only the readable key is used")
        signingTest.initChannel(1)
        signingTest.beginPairing(1, 1, 8, "boardA")      // saves the keys
        compare(signingTest.storedDroneCount(), 3, "the unreadable key is written back")
        signingTest.removeKey()
        compare(signingTest.storedDroneCount(), 0, "Delete my data deletes it too")
        signingTest.addUnreadableStoredKey()
        signingTest.reloadKeys()
        verify(!signingTest.hasKey() && signingTest.hasStoredKeys(), "only an unreadable key: still listed for Delete my data")
        signingTest.removeKey()
        verify(!signingTest.hasStoredKeys())
        compare(signingTest.storedDroneCount(), 0, "Delete my data deletes it too")
    }
    function test_shared_old_key_learns_boards() {
        signingTest.setKey(7); signingTest.initChannel(1)
        signingTest.feed(1, heartbeat, 7)
        verify(signingTest.confirmBoard(1, "boardA"), "the old app key: drone A")
        signingTest.forgetSystem(1)
        signingTest.feed(1, heartbeat, 7)
        verify(signingTest.confirmBoard(1, "boardB"), "and drone B, both paired with the old app key")
        // B gets its own key: the shared key stays for A
        signingTest.beginPairing(1, 1, 8, "boardB")
        verify(signingTest.feed(1, heartbeat, 8))
        compare(signingTest.keyCount(), 2, "the shared key is kept for the other drones")
        // S66 key list (bug #41553): the shared key with drone A, then B's own key
        compare(signingTest.keyList(), [signingTest.fingerprintOf(7) + "|1|1", signingTest.fingerprintOf(8) + "|0|1"])
        signingTest.forgetSystem(1)
        verify(signingTest.feed(1, heartbeat, 7), "drone A still signs with the shared key")
    }
    function test_remove_one_drone_key() {
        signingTest.initChannel(1)
        signingTest.beginPairing(1, 1, 7, "boardA"); signingTest.feed(1, heartbeat, 7)
        signingTest.forgetSystem(1)
        signingTest.beginPairing(1, 1, 8, "boardB"); signingTest.feed(1, heartbeat, 8)
        signingTest.removeSystemKey(1)
        compare(signingTest.keyCount(), 1, "only drone B's key is removed")
        verify(signingTest.feed(1, heartbeat, 0), "drone B unsigned is taken again")
        compare(signingTest.channelSignsWith(1), 0, "the channel sends unsigned until a paired drone signs")
    }
    // ---- code review 10 #10: a recorded signed stream played again (stream = system, component, drone link id)
    function test_replayed_packet_dropped() {
        signingTest.setKey(7); signingTest.initChannel(1)
        var t = signingTest.timestampNow()
        verify(signingTest.feedAt(1, heartbeat, 7, t), "first packet")
        verify(!signingTest.feedAt(1, heartbeat, 7, t), "the same packet again: replay")
        verify(!signingTest.feedAt(1, heartbeat, 7, t - 100), "an older packet of the stream: replay")
        verify(signingTest.feedAt(1, heartbeat, 7, t + 1), "the next packet")
        compare(signingTest.state(1), protectedLink, "a replay does not change the link state")
    }
    function test_replay_on_another_link_dropped() {
        // the drone's stream copied into a second app link (another UDP port) is still the same stream
        signingTest.setKey(7); signingTest.initChannel(1); signingTest.initChannel(2)
        var t = signingTest.timestampNow()
        verify(signingTest.feedAt(1, heartbeat, 7, t))
        verify(!signingTest.feedAt(2, heartbeat, 7, t - 6 * 1e5), "a packet 6 s older replayed into another app link")
        verify(!signingTest.feedAt(1, heartbeat, 7, t), "the same packet again on its own link")
    }
    function test_copy_on_another_link_taken() {
        // the UDP bridge sends the drone's stream to the local radio and to LTE: the slower copy is not a replay
        signingTest.setKey(7); signingTest.initChannel(1); signingTest.initChannel(2)
        var t = signingTest.timestampNow()
        verify(signingTest.feedAt(1, heartbeat, 7, t))
        verify(signingTest.feedAt(1, heartbeat, 7, t + 100000))
        verify(signingTest.feedAt(2, heartbeat, 7, t), "the slower copy on the second link")
        verify(signingTest.feedAt(2, heartbeat, 7, t + 100000), "and the next one")
        verify(!signingTest.feedAt(2, heartbeat, 7, t + 100000), "a repeat on that link is still a replay")
        verify(signingTest.feedAt(1, heartbeat, 7, t + 120 * 1e5), "link 1 goes on for 2 min")
        verify(!signingTest.feedAt(2, heartbeat, 7, t + 200000), "a recording played into the quiet link 2 is dropped")
    }
    function test_streams_are_separate() {
        signingTest.setKey(7); signingTest.initChannel(1)
        var t = signingTest.timestampNow()
        verify(signingTest.feedAt(1, heartbeat, 7, t))
        verify(signingTest.feedAt(1, 4, 7, t - 1000, 1, 154), "another component: its own stream")
        verify(signingTest.feedAt(1, heartbeat, 7, t - 1000, 1, 1, 2), "another drone link id: its own stream")
    }
    function test_new_stream_any_age() {
        // a drone without GPS time lets its signing clock fall behind: a new stream is taken at any age
        signingTest.setKey(7); signingTest.initChannel(1)
        verify(signingTest.feedAt(1, heartbeat, 7, signingTest.timestampNow() - 3600 * 1e5))
    }
    function test_drone_key_recording_refused_after_restart() {
        signingTest.initChannel(1)
        signingTest.beginPairing(1, 1, 7, "boardA")
        var t = signingTest.timestampNow()
        verify(signingTest.feedAt(1, heartbeat, 7, t), "paired drone")
        signingTest.reloadKeys()                // app restart: the streams of this session are gone
        signingTest.initChannel(1)
        compare(signingTest.keyCount(), 1, "the drone key is read again")
        verify(!signingTest.feedAt(1, heartbeat, 7, t - 120 * 1e5), "a recording 2 min older than the newest packet seen")
        compare(signingTest.channelSignsWith(1), 7, "the link signs with that key anyway: a drone clock behind moves up from our packets")
        verify(signingTest.feedAt(1, heartbeat, 7, t - 30 * 1e5), "within 60 s (the drone saves its clock every 30 s)")
        verify(signingTest.feedAt(1, heartbeat, 7, t + 1e5), "the drone after a restart")
    }
    function test_drone_key_same_drone_after_forget() {
        signingTest.initChannel(1)
        signingTest.beginPairing(1, 1, 7, "boardA")
        var t = signingTest.timestampNow()
        verify(signingTest.feedAt(1, heartbeat, 7, t))
        signingTest.forgetSystem(1)             // its Vehicle is gone
        verify(!signingTest.feedAt(1, heartbeat, 7, t - 1e5), "its old packets are still a replay")
        verify(signingTest.feedAt(1, heartbeat, 7, t + 1e5), "the drone itself comes back")
    }
    function test_shared_key_other_drone_same_id() {
        // the old shared key: two drones with system id 1; once drone A's Vehicle is gone, drone B (clock behind) is taken
        signingTest.setKey(7); signingTest.initChannel(1)
        var t = signingTest.timestampNow()
        verify(signingTest.feedAt(1, heartbeat, 7, t))
        verify(!signingTest.feedAt(1, heartbeat, 7, t - 300 * 1e5), "while drone A is connected: a replay")
        signingTest.forgetSystem(1)
        verify(signingTest.feedAt(1, heartbeat, 7, t - 300 * 1e5), "drone B with the shared key, clock 5 min behind")
    }
    // ---- abnormal
    function test_key_mismatch() {
        signingTest.setKey(7); signingTest.initChannel(1)
        verify(signingTest.feed(1, heartbeat, 9), "not paired: telemetry still shown")
        compare(signingTest.state(1), mismatch, "the drone signs with another key")
        verify(signingTest.feed(1, heartbeat, 7))
        compare(signingTest.state(1), protectedLink, "after the drone takes our key")
    }
    function test_no_key_but_drone_signs() {
        signingTest.initChannel(2)
        compare(signingTest.state(2), noKey)
        verify(signingTest.feed(2, heartbeat, 0))
        compare(signingTest.state(2), noKey, "unsigned drone, no key: no warning")
        verify(signingTest.feed(2, heartbeat, 9), "signed by a drone paired elsewhere: shown")
        compare(signingTest.state(2), mismatch, "but it ignores our unsigned commands")
    }
    // review of the SITL run 2026-11-17: a drone without GPS time lets its signing clock fall behind
    function test_drone_clock_behind() {
        signingTest.setKey(7); signingTest.initChannel(1)
        verify(signingTest.feed(1, heartbeat, 7, 300), "5 minutes behind: still our key")
        compare(signingTest.state(1), protectedLink, "a slow drone clock is not a key mismatch")
        verify(signingTest.feed(1, heartbeat, 7, 600), "telemetry keeps flowing")
    }
    function test_remove_key() {
        signingTest.setKey(7); signingTest.initChannel(1); signingTest.feed(1, heartbeat, 7)
        signingTest.removeKey()
        verify(!signingTest.hasKey())
        compare(signingTest.state(1), noKey, "no key: the link is not signed any more")
        verify(signingTest.feed(1, heartbeat, 0), "unsigned accepted again")
    }
    function test_channel_cleared() {
        signingTest.setKey(7); signingTest.initChannel(3); signingTest.feed(3, heartbeat, 7)
        signingTest.clearChannel(3)
        compare(signingTest.state(3), noKey)
        signingTest.initChannel(3)
        compare(signingTest.state(3), notProtected, "a new link starts not protected")
    }
    // ---- random / stress
    function test_random_packets() {
        signingTest.setKey(7); signingTest.initChannel(1)
        var wasProtected = false
        for (var i = 0; i < 2000; i++) {
            var r = Math.random()
            var key = r < 0.4 ? 7 : r < 0.6 ? 9 : 0
            var id = Math.random() < 0.1 ? radioStatus : heartbeat
            var ok = signingTest.feed(1, id, key, Math.random() * 900)
            var st = signingTest.state(1)
            if (key === 7) { verify(ok, "our key accepted, step " + i); compare(st, protectedLink) ; wasProtected = true }
            if (wasProtected && key === 9) verify(!ok, "other key dropped once protected, step " + i)
            if (wasProtected && key === 0 && id === heartbeat) verify(!ok, "unsigned dropped once protected, step " + i)
            if (wasProtected) compare(st, protectedLink, "never leaves protected, step " + i)
        }
    }
}
