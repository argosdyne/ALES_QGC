/****************************************************************************
 *
 * AQGC: MAVLink packet loss count per stream (link channel, system id, component id), kept apart from
 * MAVLinkProtocol so the unit tests can run it without links. The counts feed the S27 loss value and the 5 s loss
 * window of the S123 link quality warning (Vehicle::_sampleLinkLoss).
 *
 * Round 10 backlog item 28 (code review 2026-12-08, carried over from round 9 #6): the round-8 L2 rule took every gap
 * of 128 or more as a duplicate / reorder, so a 2-3 s radio blackout (~150-300 packets of a 50-100 Hz stream) counted
 * nothing, and a late older packet moved the newest number back. Now:
 *  - a packet a little behind the newest (reorderWindow) is a duplicate (two radios, a router) or a swap: not counted,
 *    and the newest number stays. Not after a silence of reorderMaxMs: that is a blackout of 241-255 packets;
 *  - every other packet is ahead: the gap counts, plus whole turns of the 8-bit number when the silence was long
 *    enough for them (the stream's own rate, measured in 1 s blocks so bunched arrival does not fool it);
 *  - a silence counts at most one loss window (windowMs) of packets: the S123 window is 5 s, and a longer total loss
 *    is the link-lost state, not a quality value.
 * Time is the main thread's (packets are queued from the link thread). A main-thread stall hands over buffered packets
 * late with no number skipped, so the silence is not used when the main thread was stalled after the stream's newest
 * packet (stallMs, MAVLinkProtocol's 100 ms tick; review 2026-12-13 of item 28: a 3 s stall counted ~250 lost). Then
 * only the gap counts and the time rules are off (SITL 2026-12-13: without any time a 2.5 s blackout of a 100 Hz
 * stream landed 5 behind the newest and counted nothing).
 *
 ****************************************************************************/

#pragma once

#include <QtGlobal>
#include <cmath>
#include <cstdint>

namespace MAVLinkLossRules {

constexpr int    reorderWindow = 16;    ///< packets behind the newest that may be a duplicate / swap
constexpr qint64 reorderMaxMs  = 1000;  ///< ... unless the stream was silent this long (and the main thread ran)
constexpr qint64 rateBlockMs   = 1000;  ///< rate measured over blocks of this length
constexpr qint64 windowMs      = 5000;  ///< a silence counts at most this long of packets
constexpr qint64 stallTickMs   = 300;   ///< a main-thread tick this late (100 ms timer) = the main thread was stalled

struct Stream {
    bool    seen = false;           ///< a packet of this stream came since the counters were reset
    uint8_t last = 0;               ///< newest sequence number
    qint64  lastMs = 0;             ///< time of the newest packet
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
/// @param nowMs    main-thread monotonic time
/// @param stallMs  the latest time the main thread is known to have been stalled, -1 = never
inline quint64 onPacket(Stream& s, uint8_t seq, qint64 nowMs, qint64 stallMs = -1)
{
    if (!s.seen) {
        s.seen = true;
        s.last = seq;
        s.lastMs = nowMs;
        _startBlock(s, nowMs);
        return 0;
    }
    const bool    timeOk  = stallMs < s.lastMs;           // the main thread ran since the stream's newest packet
    const qint64  elapsed = qMax<qint64>(0, nowMs - s.lastMs);
    const uint8_t gap     = static_cast<uint8_t>(seq - static_cast<uint8_t>(s.last + 1));   // packets skipped, modulo 256
    const uint8_t behind  = static_cast<uint8_t>(s.last - seq);                               // 0 = the newest again
    if (gap != 0 && behind < reorderWindow && !(timeOk && elapsed >= reorderMaxMs)) {
        return 0;                                       // duplicate or swapped: the newest number stays
    }

    quint64 lost = gap;
    if (s.msPerPacket > 0) {
        if (timeOk) {
            // whole turns of the 8-bit number the silence had room for
            const double missed = static_cast<double>(qMin(elapsed, windowMs)) / s.msPerPacket - 1.0;
            const double turns  = std::floor((missed - static_cast<double>(gap)) / 256.0 + 0.5);
            if (turns > 0) {
                lost += static_cast<quint64>(turns) * 256u;
            }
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
    if (timeOk && elapsed < reorderMaxMs && (stallMs < 0 || nowMs - stallMs >= rateBlockMs)) {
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

/// The stall time to pass to onPacket: now while the main-thread tick is overdue, else the end of the last stall.
inline qint64 stallTime(qint64 nowMs, qint64 lastTickMs, qint64 lastStallEndMs)
{
    return nowMs - lastTickMs > stallTickMs ? nowMs : lastStallEndMs;
}

} // namespace MAVLinkLossRules
