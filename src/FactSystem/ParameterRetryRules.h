/****************************************************************************
 *
 * AQGC: retry rules of ParameterManager's reads, kept apart so the unit tests can run them without a Vehicle.
 *
 ****************************************************************************/

#pragma once

/// One answer-timeout round of a parameter read that still waits (named read, initial-load index read, initial
/// request list).
///
/// AQGC (2026-12-12, SITL check of round 10 items 3-6, user options A (quiet read) + B (no retries counted while lost)): while the drone's link is lost
/// nothing can be read, so a round neither resends nor counts a retry; the read waits for the link and goes on
/// from where it was. Before, the retries ran out during a link loss and "Parameter read failed" popped up over the
/// fly screen in flight when the link came back (the S118 / S78 parachute card reads CHUTE_ENABLED every 5 s).
/// Writes are not under this rule: a write held through a link loss could reach a drone that restarted meanwhile
/// (reviews 2026-12-11 (29)-(31)), so writes keep counting and end in "write failed" with the drone's value read back.
namespace ParameterRetryRules {

enum ReadRound {
    ReadResend = 0, ///< send the request again (one retry counted)
    ReadWait   = 1, ///< link lost: nothing sent, nothing counted
    ReadGiveUp = 2, ///< retries used up (or retries disabled): the read failed
};

/// @param retries      the read's retry count so far; counted up here unless the link is lost
/// @param maxRetries   retries allowed
/// @param linkLost     the vehicle's communication is lost on every link
/// @param noRetries    retries disabled (unit tests of core)
inline ReadRound readRound(int& retries, int maxRetries, bool linkLost, bool noRetries = false)
{
    if (linkLost) {
        return ReadWait;
    }
    if (noRetries || ++retries > maxRetries) {
        return ReadGiveUp;
    }
    return ReadResend;
}

/// A failed read is shown to the pilot unless it was a quiet background read (a status read the app repeats by
/// itself, e.g. the parachute card's CHUTE_ENABLED): its next round tells the value, a popup would only cover the
/// fly screen. The failure is still logged.
inline bool reportReadFailure(bool quietRead)
{
    return !quietRead;
}

} // namespace ParameterRetryRules
