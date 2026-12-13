/****************************************************************************
 *
 * AQGC: MAVLink packet loss count per stream (link channel, system id, component id), kept apart from
 * MAVLinkProtocol so the unit tests can run it without links. The counts feed the S27 loss value and the 5 s loss
 * window of the S123 link quality warning (Vehicle::_sampleLinkLoss).
 *
 * Round 10 backlog item 28 (code review 2026-12-08, carried over from round 9 #6): the round-8 L2 rule took every gap
 * of 128 or more as a duplicate / reorder, so a 2-3 s radio blackout (~200 packets of a 50-100 Hz stream) counted
 * nothing, and a late older packet moved the newest number back. Now:
 *  - only a packet a little behind the newest (reorderWindow) that comes soon after it (reorderMaxMs) is a
 *    duplicate (two radios, a router) or a swap: not counted, and the newest number stays;
 *  - every other packet is ahead: the gap counts, plus whole turns of the 8-bit number when the silence was long
 *    enough for them (the stream's own rate, measured in 1 s blocks so bunched arrival does not fool it);
 *  - a long silence counts at most one loss window (windowMs) of packets: the S123 window is 5 s, and a longer total
 *    loss is the link-lost state, not a quality value.
 *
 ****************************************************************************/

#pragma once

#include <QtGlobal>
#include <cmath>
#include <cstdint>

namespace MAVLinkLossRules {

constexpr int    reorderWindow = 64;    ///< packets behind the newest that may be a duplicate / swap
constexpr qint64 reorderMaxMs  = 1000;  ///< ... when they come this soon after the newest
constexpr qint64 rateBlockMs   = 1000;  ///< rate measured over blocks of this length
constexpr qint64 windowMs      = 5000;  ///< a silence counts at most this long of packets

struct Stream {
    bool    seen = false;           ///< a packet of this stream came since the counters were reset
    uint8_t last = 0;               ///< newest sequence number
    qint64  lastMs = 0;             ///< time of the newest packet
    qint64  blockStartMs = 0;       ///< rate block: start time
    quint32 blockCount = 0;         ///< ... packets in order since then
    double  msPerPacket = 0;        ///< measured interval, 0 = not known yet
};

inline void _startBlock(Stream& s, qint64 nowMs)
{
    s.blockStartMs = nowMs;
    s.blockCount = 0;
}

/// One received packet of a stream: returns the number of packets counted as lost before it.
inline quint64 onPacket(Stream& s, uint8_t seq, qint64 nowMs)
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
    if (gap != 0 && behind < reorderWindow && elapsed < reorderMaxMs) {
        return 0;                                       // duplicate or swapped: the newest number stays
    }

    quint64 lost = gap;
    if (s.msPerPacket > 0) {
        // whole turns of the 8-bit number the silence had room for, and no more than one loss window
        const double missed = static_cast<double>(qMin(elapsed, windowMs)) / s.msPerPacket - 1.0;
        const double turns  = std::floor((missed - static_cast<double>(gap)) / 256.0 + 0.5);
        if (turns > 0) {
            lost += static_cast<quint64>(turns) * 256u;
        }
        const quint64 cap = static_cast<quint64>(std::ceil(static_cast<double>(windowMs) / s.msPerPacket));
        if (lost > cap) {
            lost = cap;
        }
    }

    // the stream's rate: packets sent (received + skipped) over 1 s blocks; a long silence starts a new block (its
    // length is not known), so a lossy link still has a rate
    if (elapsed < reorderMaxMs) {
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

} // namespace MAVLinkLossRules
