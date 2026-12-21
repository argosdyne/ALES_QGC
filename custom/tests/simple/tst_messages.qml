// S29 messages as cards (bug #41546): parse Vehicle.formattedMessages, filters, plain title + FC line
import QtQuick 2.12
import QtTest 1.12
import QGroundControl 1.0
import "../../res/Simple"

Item {
    id: root
    width: 1920; height: 1080

    QtObject {
        id: veh
        property string formattedMessages: ""
        property int resets: 0
        property int clears: 0
        signal newFormattedMessage(string formattedMessage)
        function resetAllMessages() { resets++ }
        function clearMessages() { clears++; formattedMessages = "" }
    }
    function line(style, time, sev, text) {
        return "<font style=\"<#" + style + ">\">[" + time + "] " + sev + " " + text + "</font><br/>"
    }

    TestCase {
        id: tc
        name: "SimpleMessages"
        when: windowShown

        Component { id: comp; SimpleMessages { visible: false } }
        property var p: null

        function init() {
            veh.formattedMessages =
                line("N", "10:18:02.120", "Info:", "AQ3F Z01.07.00EASA (5c44bbc1)") +
                line("I", "10:28:40.000", "Warning:", "PreArm: Compass not calibrated") +
                line("N", "10:30:00.000", "Info:", "EKF3 IMU0 in-flight yaw alignment complete") +
                line("E", "10:42:11.500", "Critical:", "Battery 1 low 24% &amp; RTL")
            veh.resets = 0; veh.clears = 0
            p = createTemporaryObject(comp, root, { vehicle: veh })
            p.visible = true
        }

        function test_parse_newest_first_with_plain_titles() {
            var m = p._parse(veh.formattedMessages)
            compare(m.length, 4)
            p.reload()
            // model is newest first
            var first = p._parse(line("E", "10:42:11.500", "Critical:", "Battery 1 low 24% &amp; RTL"))[0]
            compare(first.sev, "danger")
            compare(first.time, "10:42")
            compare(first.title, "Battery low")
            compare(first.fc, "Battery 1 low 24% & RTL", "unescaped, severity word removed")
            compare(veh.resets, 2, "opening (and each reload) marks the messages read")
        }
        function test_prearm_and_banner_and_unknown() {
            var m = p._parse(veh.formattedMessages)
            compare(m[0].title, "Connected to the drone")
            compare(m[0].fc, "AQ3F Z01.07.00EASA (5c44bbc1)")
            compare(m[1].sev, "warn")
            compare(m[1].title, "Pre-flight check failed")
            compare(m[1].fc, "PreArm: Compass not calibrated")
            // a text the app has no plain title for: the text is the title, no FC line
            compare(m[2].sev, "info")
            compare(m[2].title, "EKF3 IMU0 in-flight yaw alignment complete")
            compare(m[2].fc, "")
        }
        function test_cleared_text_is_not_a_problem_title() {
            var m = p._parse(line("I", "11:00:00.000", "Warning:", "GPS Glitch cleared"))
            compare(m[0].title, "GPS Glitch cleared")
            compare(m[0].fc, "")
        }
        function test_filters_count() {
            p.reload()
            p.filter = 0; compare(p._shownCount, 4)
            p.filter = 1; compare(p._shownCount, 2, "warnings = error + warning")
            p.filter = 2; compare(p._shownCount, 2, "info")
            p.filter = 3; compare(p.filter, 0, "raw log only in Advanced mode")
        }
        function test_new_message_added_while_open() {
            p.reload()
            veh.newFormattedMessage(line("I", "10:50:00.000", "Warning:", "Vibration high"))
            tryCompare(p, "_shownCount", 5)
            p.filter = 1
            compare(p._shownCount, 3)
        }
        function test_untranslated_comp_tag() {
            var m = p._parse("<font style=\"<#I>\">[12:01:02.003 COMP:1] Warning: Radio Failsafe</font><br/>")
            compare(m[0].time, "12:01")
            compare(m[0].title, "Controller signal lost")
            compare(m[0].fc, "Radio Failsafe")
        }
    }
}
