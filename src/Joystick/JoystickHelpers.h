#pragma once

// Pure joystick rules shared by Joystick.cc and the Simple UI unit tests (custom/tests/simple, tst_joystick.qml).
// No QGC dependencies: keep it that way so the test runner can include it.

#include <QString>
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

/// True when an axis calibration has no usable range on one side (EasyGripper dials get the full range then).
inline bool calibrationUnusable(int min, int max, int center, int deadband)
{
    return max - center <= deadband || center - min <= deadband;
}

/// True in a return or landing mode, where the EasyGripper M button needs the 2 s hold (code review round 3 #6).
/// rtl / smartRtl / land are the firmware plugin's names (empty if it has none); ArduCopter Auto RTL is "AutoRTL".
inline bool isReturnOrLandingMode(const QString& mode, const QString& rtl, const QString& smartRtl, const QString& land)
{
    if (mode.isEmpty()) {
        return false;
    }
    return mode == rtl || mode == smartRtl || mode == land || mode == QStringLiteral("AutoRTL");
}

} // namespace JoystickHelpers
