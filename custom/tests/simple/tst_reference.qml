// S60 reference values: a raw (parameter unit) value shown in the display unit (review 2026-12-09: a ratio of the
// current values gave a wrong °F value, and a current value of 0 gave the raw number with the display unit)
import QtQuick 2.12
import QtTest 1.12
import "../../res/Simple"

Item {
    TestCase {
        name: "Reference"
        function fact(units, raw, shown) {
            return { units: units, rawValue: raw, value: shown, decimalPlaces: 2,
                     enumStrings: [], bitmaskStrings: [], name: "X" }
        }
        function test_fahrenheit() {
            compare(SimpleReference.cooked(fact("F", 45, 113), 60), 140)
        }
        function test_factor() {
            compare(SimpleReference.cooked(fact("ft", 10, 32.8084), 20), 65.6168)
            compare(SimpleReference.cooked(fact("m", 10, 10), 20), 20)
        }
        function test_zeroGivesNoFactor() {
            verify(isNaN(SimpleReference.cooked(fact("deg", 0, 0), 0.15)))
        }
    }
}
