// S31 customize telemetry (bug #41545): 4 slots per product profile, swap on pick, defaults, reset
import QtQuick 2.12
import QtTest 1.12
import QGroundControl 1.0
import "../../res/Simple"

Item {
    id: root
    width: 1920; height: 1080

    TestCase {
        id: tc
        name: "SimpleTelemetry"
        when: windowShown

        Component { id: barComp; STelemetryBar { } }
        Component { id: edComp; SimpleTelemetryEditor { visible: false } }
        property var bar: null
        property var ed: null

        function init() {
            bar = createTemporaryObject(barComp, root, { profileKey: "t0" })
            bar.saveKeys(bar.defaultKeys())                 // clear what an earlier run stored
            ed = createTemporaryObject(edComp, root, { bar: bar })
        }

        function test_defaults() {
            compare(bar.keys, ["alt", "home", "speed", "time"])
            compare(bar.optionKeys.indexOf("cable"), -1, "cable only with a tether station")
            compare(bar.optionKeys.length, 11)
        }

        function test_pickSwapAndSave() {
            ed.visible = true
            compare(ed.work, ["alt", "home", "speed", "time"])
            ed.slot = 1; ed.pick("batt")
            compare(ed.work, ["alt", "batt", "speed", "time"])
            ed.slot = 3; ed.pick("alt")                     // alt is in slot 0: they swap
            compare(ed.work, ["time", "batt", "speed", "alt"])
            compare(bar.keys, ["alt", "home", "speed", "time"], "not saved before Done")
            var doneCount = 0
            ed.done.connect(function() { doneCount++ })
            ed.finish()
            compare(doneCount, 1)
            compare(bar.keys, ["time", "batt", "speed", "alt"])
            compare(JSON.parse(bar._storedJson())["t0"], ["time", "batt", "speed", "alt"])
        }

        function test_perProfile() {
            bar.saveKeys(["heading", "home", "speed", "time"])
            bar.profileKey = "t1"
            compare(bar.keys, ["alt", "home", "speed", "time"], "another profile keeps its own defaults")
            bar.profileKey = "t0"
            compare(bar.keys, ["heading", "home", "speed", "time"])
            // a new bar (app start): the profile key is set while it is created, the stored choice still wins
            wait(800)       // Settings writes after a short delay
            var again = createTemporaryObject(barComp, root, { profileKey: "t0" })
            compare(again.keys, ["heading", "home", "speed", "time"])
            bar.saveKeys(bar.defaultKeys())
            verify(JSON.parse(bar._storedJson())["t0"] === undefined, "defaults are not stored")
        }

        function test_reset() {
            bar.saveKeys(["wind", "amsl", "photos", "nextwp"])
            ed.visible = true
            compare(ed.work, ["wind", "amsl", "photos", "nextwp"])
            ed.reset()
            compare(ed.work, ["alt", "home", "speed", "time"])
            ed.finish()
            compare(bar.keys, ["alt", "home", "speed", "time"])
        }

        function test_noVehicleShowsDash() {
            for (var i = 0; i < bar.optionKeys.length; i++) {
                if (bar.optionKeys[i] === "time") continue    // flight time shows 00:00 without a drone
                var it = bar.itemFor(bar.optionKeys[i])
                compare(it.val.v, "—", bar.optionKeys[i])
                verify(it.label.length > 0, bar.optionKeys[i])
                verify(bar.optionName(bar.optionKeys[i]) !== bar.optionKeys[i], bar.optionKeys[i])
            }
        }

        // user report 2026-12-22: m <-> ft in Settings changed the fly screen only after a restart. The Facts keep the
        // cooked value / unit of app start (here feet); the bar converts the raw SI value with the setting of now.
        function test_unitSwitchAppliesAtOnce() {
            var us = QGroundControl.settingsManager.unitsSettings
            function fact(raw, ru, cooked, cu) { return { rawValue: raw, value: cooked, units: cu } }   // ru: for the reader only
            bar.vehicle = { altitudeRelative: fact(10, "m", 32.8, "ft"), distanceToHome: fact(100, "m", 328, "ft"),
                            groundSpeed: fact(5, "m/s", 11.2, "mph"), climbRate: fact(-0.0, "m/s", 0, "mph"),
                            altitudeAMSL: fact(50, "m", 164, "ft"), wind: { speed: fact(2, "m/s", 4.5, "mph") },
                            getFact: function() { return { valueString: "00:00:00" } } }
            try {
                us.verticalDistanceUnits.rawValue = 1; us.horizontalDistanceUnits.rawValue = 1; us.speedUnits.rawValue = 1
                compare(bar.itemFor("alt").val.v, "10.0");  compare(bar.itemFor("alt").val.u, "m")
                compare(bar.itemFor("home").val.v, "100");  compare(bar.itemFor("home").val.u, "m")
                compare(bar.itemFor("speed").val.v, "5.0"); compare(bar.itemFor("speed").val.u, "m/s")
                compare(bar.itemFor("wind").val.u, "m/s")
                us.verticalDistanceUnits.rawValue = 0; us.horizontalDistanceUnits.rawValue = 0; us.speedUnits.rawValue = 2
                compare(bar.itemFor("alt").val.v, "32.8");  compare(bar.itemFor("alt").val.u, "ft")
                compare(bar.itemFor("home").val.v, "328");  compare(bar.itemFor("home").val.u, "ft")
                compare(bar.itemFor("speed").val.v, "11.2"); compare(bar.itemFor("speed").val.u, "mph")
                compare(bar.itemFor("amsl").val.v, "164.0")
                compare(bar.itemFor("wind").val.v, "4.5")
                compare(bar.itemFor("vspeed").val.u, "mph")
                // a Fact with other units keeps the cooked value
                bar.vehicle = { altitudeRelative: fact(3, "", 3, "x"), getFact: function() { return { valueString: "00:00:00" } } }
                compare(bar.itemFor("alt").val.v, "3.0"); compare(bar.itemFor("alt").val.u, "x")
            } finally {
                us.verticalDistanceUnits.rawValue = 1; us.horizontalDistanceUnits.rawValue = 1; us.speedUnits.rawValue = 1
                bar.vehicle = null
            }
        }

        function test_longPressRequestsEditor() {
            var n = 0
            bar.customizeRequested.connect(function() { n++ })
            mousePress(bar, bar.width / 2, bar.height / 2)
            wait(1500)      // press-and-hold is 800 ms; room for a busy test machine
            mouseRelease(bar, bar.width / 2, bar.height / 2)
            compare(n, 1)
        }
    }
}
