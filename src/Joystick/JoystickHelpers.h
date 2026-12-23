#pragma once

// Pure joystick rules shared by Joystick.cc and the Simple UI unit tests (custom/tests/simple, tst_joystick.qml).
// No QGC dependencies: keep it that way so the test runner can include it.

#include <QString>
#include <QVariantMap>
#include <algorithm>

namespace JoystickHelpers {

/// Raw axis value -> -1..1 for one axis calibration. A side without a usable length (e.g. min = max = trim = 0,
/// stored for an axis the calibration never moved) reads 0, never NaN or +-1 (code review round 3 #12).
inline float adjustRange(int value, int min, int max, int center, int deadband, bool reversed, bool withDeadbands)
{
    float valueNormalized;
    float axisLength;
    float axisBasis;

    if (value > center) {
        axisBasis = 1.0f;
        valueNormalized = value - center;
        axisLength = max - center;
    } else {
        axisBasis = -1.0f;
        valueNormalized = center - value;
        axisLength = center - min;
    }

    const float usableLength = withDeadbands ? axisLength - deadband : axisLength;
    if (usableLength <= 0.0f) {
        return 0.0f;
    }

    float axisPercent;
    if (withDeadbands) {
        if (valueNormalized > deadband) {
            axisPercent = (valueNormalized - deadband) / (axisLength - deadband);
        } else if (valueNormalized < -deadband) {
            axisPercent = (valueNormalized + deadband) / (axisLength - deadband);
        } else {
            axisPercent = 0.f;
        }
    } else {
        axisPercent = valueNormalized / axisLength;
    }

    float correctedValue = axisBasis * axisPercent;
    if (reversed) {
        correctedValue *= -1.0f;
    }
    return std::max(-1.0f, std::min(correctedValue, 1.0f));
}

/// Throttle axis. A throttle that does not spring back (USB RC transmitter, HOTAS) is often calibrated with its centre
/// at an end stop: that side then had no length and full down read 0 = 50 % throttle (no descent, no stick disarm;
/// code review 8, cut C3). With one side empty the middle of min..max is the centre. Other axes keep adjustRange:
/// a centring stick with a broken side must not read full deflection at rest.
inline float adjustThrottleRange(int value, int min, int max, int center, int deadband, bool reversed, bool withDeadbands)
{
    if (max > min && (center <= min || center >= max)) {
        center = min + (max - min) / 2;
    }
    return adjustRange(value, min, max, center, deadband, reversed, withDeadbands);
}

/// True when an axis calibration has no usable range on one side (EasyGripper dials get the full range then).
inline bool calibrationUnusable(int min, int max, int center, int deadband)
{
    return max - center <= deadband || center - min <= deadband;
}

/// EasyGripper M button (Position Hold / Guided): it acts only after a hold of holdMs in every flight mode (user
/// 2026-12-06, code review round 5 #3; before, only in RTL / Smart RTL / Auto RTL / Land), and only if the flight mode
/// is still the one it had when the button went down (a failsafe return or landing is never replaced by the hold).
inline bool heldModeActionFires(qint64 elapsedMs, int holdMs, const QString& modeAtPress, const QString& modeNow)
{
    return elapsedMs >= holdMs && modeAtPress == modeNow;
}

/// Flight-mode button guard (tether lock, user 2026-12-10): the reason a button press may not request this mode now,
/// empty = send it. Only a press is checked (a release sends nothing anyway); an empty map never refuses.
inline QString refusedFlightModeReason(const QVariantMap& blocked, const QString& mode, bool buttonDown)
{
    return buttonDown ? blocked.value(mode).toString() : QString();
}

/// EasyGripper Picture / Record keys (adb tuning T1, 2026-12-07): builds before the fix gave the Picture key (SYSRQ)
/// the record action and the Record key (MEDIA_RECORD) the photo action. True only for exactly that stored pair, so
/// an assignment the user changed is kept.
inline bool photoRecordSwapped(const QString& pictureKeyAction, const QString& recordKeyAction,
                               const QString& recordAction, const QString& photoAction)
{
    return pictureKeyAction == recordAction && recordKeyAction == photoAction;
}

/// Button index of an axis virtual button: after the real buttons and the hat buttons, two per axis from startAxis
/// (negative direction first). Joystick::_handleButtons uses the same order.
inline int axisVirtualButton(int buttonCount, int hatButtonCount, int startAxis, int axis, bool positive)
{
    return buttonCount + hatButtonCount + (axis - startAxis) * 2 + (positive ? 1 : 0);
}

/// Hold-to-move gimbal buttons (Gimbal Up / Down / Left / Right) share one held direction per axis. A dial or stick
/// moved straight from one side to the other changes both virtual buttons in one poll, and the buttons are handled in
/// index order: the press of the new direction could come before the release of the old one, whose "0" then stopped
/// the slew (user report 2026-12-22). A release stops the axis only while that button's direction is the held one.
/// Returns the axis direction after this press / release.
inline int gimbalHeldAfter(int heldDir, int buttonDir, bool buttonDown)
{
    if (buttonDown) {
        return buttonDir;
    }
    return heldDir == buttonDir ? 0 : heldDir;
}

} // namespace JoystickHelpers
