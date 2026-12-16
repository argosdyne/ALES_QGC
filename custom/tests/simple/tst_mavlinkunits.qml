// S63 / S88 MAVLink units (SimpleMavlinkUnits.js, bug #41559 / #41569, PR #372 review)
import QtQuick 2.12
import QtTest 1.12
import "../../res/Simple/SimpleMavlinkUnits.js" as Units

TestCase {
    name: "SimpleMavlinkUnits"

    function test_units() {
        compare(Units.unitOf("ATTITUDE", "roll"), "rad")
        compare(Units.unitOf("ATTITUDE", "time_boot_ms"), "ms", "generic time_boot_ms")
        compare(Units.unitOf("RC_CHANNELS", "chan3_raw"), "us")
        compare(Units.unitOf("UNKNOWN_MSG", "foo"), "")
    }
    // the inspector shows SYSTEM_TIME as clock / date text: no unit, also not the generic time_boot_ms one
    function test_system_time_has_no_unit() {
        compare(Units.unitOf("SYSTEM_TIME", "time_boot_ms"), "")
        compare(Units.unitOf("SYSTEM_TIME", "time_unix_usec"), "")
        compare(Units.withUnit("00:12:34", "SYSTEM_TIME", "time_boot_ms"), "00:12:34")
    }
    // only plain numbers get a unit
    function test_with_unit_numbers_only() {
        compare(Units.withUnit("0.042", "ATTITUDE", "roll"), "0.042 rad")
        compare(Units.withUnit("-1.5e-06", "ATTITUDE", "roll"), "-1.5e-06 rad")
        compare(Units.withUnit("", "ATTITUDE", "roll"), "")
        compare(Units.withUnit("—", "ATTITUDE", "roll"), "—")
        compare(Units.withUnit("00:12:34", "ATTITUDE", "time_boot_ms"), "00:12:34", "formatted text: no unit")
        compare(Units.withUnit("2026 12 16 05:44:04", "GPS_RAW_INT", "time_usec"), "2026 12 16 05:44:04")
        compare(Units.withUnit("0.042", "UNKNOWN_MSG", "foo"), "0.042")
    }
}
