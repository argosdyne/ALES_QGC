/****************************************************************************
 *
 * AQGC: MAVLink packet loss count per stream (link channel, system id, component id), kept apart from
 * MAVLinkProtocol so the unit tests can run it without links. The counts feed the S27 loss value and the 5 s loss
 * window of the S123 link quality warning (Vehicle::_sampleLinkLoss).
 *
 * Round 10 backlog item 28 (code review 2026-12-08, carried over from round 9 #6): the round-8 L2 rule took every gap
 * of 128 or more as a duplicate / reorder, so a 2-3 s radio blackout (~150-300 packets of a 50-100 Hz stream) counted
 * nothing, and a late older packet moved the newest number back. Now:
 *  - a packet up to reorderWindow behind the newest that comes within reorderMaxMs is a duplicate (two radios, a
 *    router, a second path) or a swap: not counted, and the newest number stays. After a longer silence it is a
 *    blackout of 193-255 packets;
 *  - every other packet is ahead: the gap counts, plus whole turns of the 8-bit number when the silence was long
 *    enough for them (the stream's own rate, measured in 1 s blocks so bunched arrival does not fool it);
 *  - a silence counts at most one loss window (windowMs) of packets: the S123 window is 5 s, and a longer total loss
 *    is the link-lost state, not a quality value.
 * Time is the main thread's RUNNING time (StallClock): packets are queued from the link thread, so a main-thread stall
 * hands them over late without losing any. Reviews 2026-12-13 of item 28: the plain clock counted a 3 s stall as
 * ~250 lost; ignoring the silence after any stall made a blackout with a 400 ms stall inside count nothing; a narrow
 * duplicate window (16) counted a packet delayed on a second path as ~250 lost.
 *
 ****************************************************************************/

#pragma once

#include <QtGlobal>
#include <cmath>
#include <cstdint>

namespace MAVLinkLossRules {

constexpr int    reorderWindow = 64;    ///< packets behind the newest that may be a duplicate / swap
constexpr qint64 reorderMaxMs  = 1000;  ///< ... when they come this soon after the newest (running time)
constexpr int    stallReorderWindow = 16; ///< the window when a stall ended after the newest: the silence length is not known
constexpr qint64 rateBlockMs   = 1000;  ///< rate measured over blocks of this length
constexpr qint64 windowMs      = 5000;  ///< a silence counts at most this long of packets
constexpr qint64 stallTickMs   = 300;   ///< a main-thread tick this late (100 ms timer) = the main thread was stalled

struct Stream {
    bool    seen = false;           ///< a packet of this stream came since the counters were reset
    uint8_t last = 0;               ///< newest sequence number
    qint64  lastMs = 0;             ///< running time of the newest packet
    qint64  blockStartMs = 0;       ///< rate block: start time
    quint32 blockCount = 0;         ///< ... packets sent (received + skipped) since then
    double  msPerPacket = 0;        ///< measured interval, 0 = not known yet
};

inline void _startBlock(Stream& s, qint64 nowMs)
{
    s.blockStartMs = nowMs;
    s.blockCount = 0;
}

/// One received packet of a stream: returns the number of packets counted as lost before it.
/// @param nowMs       main-thread running time (StallClock::run)
/// @param stallEndMs  running time when the last main-thread stall ended (StallClock::stallEnd), -1 = never
inline quint64 onPacket(Stream& s, uint8_t seq, qint64 nowMs, qint64 stallEndMs = -1)
{
    if (!s.seen) {
        s.seen = true;
        s.last = seq;
        s.lastMs = nowMs;
        _startBlock(s, nowMs);
        return 0;
    }
    const qint64  elapsed = qMax<qint64>(0, nowMs - s.lastMs);
    const uint8_t gap     = static_cast<uint8_t>(seq - static_cast<uint8_t>(s.last + 1));   // packets skipped, modulo 256
    const uint8_t behind  = static_cast<uint8_t>(s.last - seq);                               // 0 = the newest again
    // a stall that ended after the newest packet hides how long the stream was silent: a blackout of 193-255 packets
    // mostly inside the stall looks short in running time, so only a narrow window counts as duplicate (review
    // 2026-12-13, 4th run)
    const int window = (stallEndMs >= s.lastMs) ? stallReorderWindow : reorderWindow;
    if (gap != 0 && behind < window && elapsed < reorderMaxMs) {
        return 0;                                       // duplicate or swapped: the newest number stays
    }

    quint64 lost = gap;
    if (s.msPerPacket > 0) {
        // whole turns of the 8-bit number the silence had room for
        const double missed = static_cast<double>(qMin(elapsed, windowMs)) / s.msPerPacket - 1.0;
        const double turns  = std::floor((missed - static_cast<double>(gap)) / 256.0 + 0.5);
        if (turns > 0) {
            lost += static_cast<quint64>(turns) * 256u;
        }
        // no more than one loss window of packets (a slow stream, or a restarted drone's new numbering)
        const quint64 cap = static_cast<quint64>(std::ceil(static_cast<double>(windowMs) / s.msPerPacket));
        if (lost > cap) {
            lost = cap;
        }
    }

    // the stream's rate: packets sent (received + skipped) over 1 s blocks; a long silence or a stall starts a new
    // block (its length is not known), so a lossy link still has a rate. No block in the first second after a stall:
    // the packets buffered during it come at once and would make the stream look faster.
    if (elapsed < reorderMaxMs && (stallEndMs < 0 || nowMs - stallEndMs >= rateBlockMs)) {
        s.blockCount += 1u + gap;
        const qint64 blockMs = nowMs - s.blockStartMs;
        if (blockMs >= rateBlockMs && s.blockCount > 0) {
            s.msPerPacket = static_cast<double>(blockMs) / static_cast<double>(s.blockCount);
            _startBlock(s, nowMs);
        }
    } else {
        _startBlock(s, nowMs);
    }

    s.last = seq;
    s.lastMs = nowMs;
    return lost;
}

/// The main thread's running time: monotonic time minus the time the main thread was stalled. MAVLinkProtocol ticks it
/// every tickMs from a main-thread timer; a tick later than stallTickMs means the main thread did not run in between,
/// and that time (beyond one tick interval) does not count. Packets are queued from the link thread, so a stall hands
/// them over late without losing any: in running time they come without a silence. A real blackout with a stall
/// inside keeps its length minus the stall (review 2026-12-13 of item 28, 2nd run #1).
struct StallClock {
    static constexpr qint64 tickMs = 100;
    qint64 stalledMs  = 0;      ///< total stalled time
    qint64 lastTickMs = 0;      ///< monotonic time of the last tick
    qint64 stallEndRunMs = -1;  ///< running time when the last stall ended, -1 = none

    void reset(qint64 nowMs) { stalledMs = 0; lastTickMs = nowMs; stallEndRunMs = -1; }
    qint64 _overdue(qint64 nowMs) const
    {
        const qint64 late = nowMs - lastTickMs;
        return late > stallTickMs ? late - tickMs : 0;
    }
    void tick(qint64 nowMs)
    {
        const qint64 over = _overdue(nowMs);
        if (over > 0) {
            stalledMs += over;
            stallEndRunMs = nowMs - stalledMs;
        }
        lastTickMs = nowMs;
    }
    /// running time now (a stall still going on, tick overdue, does not count either)
    qint64 run(qint64 nowMs) const { return nowMs - stalledMs - _overdue(nowMs); }
    /// running time when the last stall ended (now while one is going on)
    qint64 stallEnd(qint64 nowMs) const { return _overdue(nowMs) > 0 ? run(nowMs) : stallEndRunMs; }
};

} // namespace MAVLinkLossRules
