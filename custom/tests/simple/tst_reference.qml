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
        // S60 confirm: a list value by its name (review 2026-12-09 (2), (3))
        function enumFact(strings, values) {
            var f = { reads: 0, enumStrings: strings }
            Object.defineProperty(f, "enumValues", { get: function() { f.reads++; return values } })
            return f
        }
        function test_enumIndexOf() {
            var f = enumFact(["Off", "On"], [0, 1])
            compare(SimpleReference.enumIndexOf(f, 1), 1)
            compare(SimpleReference.enumIndexOf(f, "1"), 1)         // a typed value
            compare(SimpleReference.enumIndexOf(f, 7), -1)
            f.reads = 0
            SimpleReference.enumIndexOf(f, 7)
            compare(f.reads, 1)                                     // the list is a copy per read: read once
        }
        // the S60 row asked the core for enumIndex first: for a value off the list the core added an "Unknown: n" choice;
        // that is no name of the value
        function test_enumIndexOfSkipsUnknown() {
            var f = enumFact(["Off", "On", qsTranslate("Fact", "Unknown: %1").arg("7")], [0, 1, 7])
            compare(SimpleReference.enumIndexOf(f, 7), -1)
            compare(SimpleReference.enumIndexOf(f, 1), 1)
        }
        // review 2026-12-09 (4): the core wrote the choice in the language of that moment (the app language changed later)
        function test_enumIndexOfSkipsUnknownOtherLanguage() {
            compare(SimpleReference.enumIndexOf(enumFact(["Off", "On", "알 수 없음: 7"], [0, 1, 7]), 7), -1)
            compare(SimpleReference.enumIndexOf(enumFact(["Off", "On", "未知：7"], [0, 1, 7]), 7), -1)
            compare(SimpleReference.enumIndexOf(enumFact(["Off", "Mode: 2"], [0, 1]), 1), 1)   // a label with a colon
        }
        // review 2026-12-09 (5) nit: a real label that ends in ":<its value>" is a name; the core's choices are only at
        // the end of the list and have no digit before the colon
        function test_enumIndexOfRealColonLabel() {
            compare(SimpleReference.enumIndexOf(enumFact(["Off", "Ratio 1:1", "High"], [0, 1, 2]), 1), 1)
            compare(SimpleReference.enumIndexOf(enumFact(["Off", "Ratio 1:1"], [0, 1]), 1), 1)
            compare(SimpleReference.enumIndexOf(enumFact(["Off", "Mode:1", "On"], [0, 1, 2]), 1), 1)    // not at the end
            // two values off the list, added one after the other
            compare(SimpleReference.enumIndexOf(enumFact(["Off", "On", "Unknown: 7", "Unknown: 9"], [0, 1, 7, 9]), 7), -1)
        }
        // review 2026-12-09 (4), pre-existing: a float parameter is not exactly its listed value (core: within 1e-6)
        function test_enumIndexOfFloat() {
            var f = enumFact(["Low", "High"], [0.1, 0.5])
            compare(SimpleReference.enumIndexOf(f, 0.10000000149011612), 0)
            compare(SimpleReference.enumIndexOf(f, 0.2), -1)
        }
    }
}
