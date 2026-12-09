// S* components: stepper, slide-to-confirm, segmented, toggle, button, setting row (mouse-driven)
import QtQuick 2.12
import QtTest 1.12
import QGroundControl 1.0
import "../../res/Simple"

Item {
    id: root
    width: 1920; height: 1080

TestCase {
    id: tc
    name: "SimpleControls"
    when: windowShown

    // owner pattern: the stepper never writes `value` itself (5cc0a6937); its owner writes the source in onEdited
    Component { id: stepperComp; SStepper { id: ownedStepper; onEdited: ownedStepper.value = value } }
    Component { id: slideComp;   SSlideConfirm { width: 640; text: "Slide to start" } }
    Component { id: segComp;     SSegmented { designWidth: 338; model: ["Metric", "Imperial"] } }
    Component { id: toggleComp;  SToggle { } }
    // owner pattern: checked bound to a device state, onToggled writes the request (ignored when `ignore`)
    Component { id: boundToggleComp
                SToggle { property bool state_: false; property bool ignore: false
                          checked: state_; onToggled: if (!ignore) state_ = checked } }
    Component { id: spyComp;     SignalSpy { } }
    Component { id: langComp;    SLanguageCombo { } }
    Component { id: buttonComp;  SButton { text: "OK" } }
    Component { id: rowComp;     SSettingRow { width: 900; title: "Legal & licenses"; sub: "x" } }
    Component { id: actionComp;  SActionButton { icon: "takeoff"; text: "Take off" } }
    Component { id: fitComp;     SText { width: 200; size: 24; fitMin: 0.8 } }
    Component { id: textComp;    STextField { label: "Station IP"; text: "192.168.1.10" } }
    Component { id: focusComp;   Item { width: 10; height: 10; focus: true } }
    SignalSpy { id: spy }

    function cleanup() { SimpleTheme.scale = 1.0; SimpleTheme.textScale = 1.0; spy.clear() }

    // ---- SStepper
    function test_stepper_clamp() {
        var st = createTemporaryObject(stepperComp, root, { value: 50, from: 10, to: 120, step: 10 })
        spy.target = null; spy.signalName = "edited"; spy.target = st
        for (var i = 0; i < 20; i++) st._set(st.value + st.step)
        compare(st.value, 120)
        for (i = 0; i < 20; i++) st._set(st.value - st.step)
        compare(st.value, 10)
        compare(spy.count, 18, "edited only when the value really changes")
    }
    function test_stepper_decimals_no_float_drift() {
        var st = createTemporaryObject(stepperComp, root, { value: 0, from: 0, to: 5, step: 0.1, decimals: 1 })
        for (var i = 0; i < 3; i++) st._set(st.value + st.step)
        compare(st.value, 0.3, "0.1 + 0.1 + 0.1 must show 0.3")
    }
    function test_stepper_abnormal() {
        var st = createTemporaryObject(stepperComp, root, { value: 5, from: 0, to: 10 })
        st._set(NaN)
        verify(!isNaN(st.value), "NaN input must not reach the value (got " + st.value + ")")
    }
    function test_stepper_from_greater_than_to() {
        var st = createTemporaryObject(stepperComp, root, { value: 5, from: 10, to: 0 })
        st._set(7)
        verify(st.value === 0 || st.value === 10, "inverted range clamps to a bound: " + st.value)
    }
    function test_stepper_buttons_disable_at_limits() {
        var st = createTemporaryObject(stepperComp, root, { value: 0, from: 0, to: 2, step: 1 })
        var minus = st.children[0], plus = st.children[2]
        verify(!minus.enabled_); verify(plus.enabled_)
        mouseClick(plus); mouseClick(plus); mouseClick(plus)
        compare(st.value, 2); verify(!plus.enabled_)
    }
    function test_stepper_random() {
        var st = createTemporaryObject(stepperComp, root, { value: 50, from: 0, to: 120, step: 5 })
        for (var i = 0; i < 3000; i++) {
            st._set(st.value + (Math.random() < 0.5 ? -1 : 1) * st.step * Math.floor(Math.random() * 4))
            verify(st.value >= 0 && st.value <= 120)
            compare(st.value % 5, 0)
        }
    }

    // a value outside the range is never shown as the bound (high re-run H11: 4.6 m shown as "5", 120.4 m as "120")
    function test_stepper_out_of_range_value_not_shown_as_bound() {
        var st = createTemporaryObject(stepperComp, root, { value: 4.6, from: 5, to: 120, step: 5 })
        compare(st.shownText, "4.6")
        st.value = 120.4;  compare(st.shownText, "120.4")
        st.value = 4.96;   compare(st.shownText, "4.96")
        st.value = 3;      compare(st.shownText, "3")
        st.value = 30;     compare(st.shownText, "30")
        st.value = 29.9999999; compare(st.shownText, "30", "inside the range: whole number as before")
    }
    // snapToStep: + / - go to the next step mark (4.6 -> 5 not 9.6, 120.4 -> 120 not 115.4)
    function test_stepper_snap_to_step() {
        var st = createTemporaryObject(stepperComp, root, { value: 4.6, from: 5, to: 120, step: 5, snapToStep: true })
        var minus = st.children[0], plus = st.children[2]
        mouseClick(plus);  compare(st.value, 5)
        mouseClick(plus);  compare(st.value, 10)
        st.value = 120.4;  mouseClick(minus); compare(st.value, 120)
        st.value = 29.9999999; mouseClick(plus); compare(st.value, 35, "float noise does not eat a press")
        st.value = 30.0000001; mouseClick(minus); compare(st.value, 25)
        st.value = 17; mouseClick(minus); compare(st.value, 15)
    }

    // ---- SSlideConfirm
    function test_slide_full_confirms() {
        var sl = createTemporaryObject(slideComp, root, { y: 100 })
        spy.target = null; spy.signalName = "confirmed"; spy.target = sl
        var knob = sl.children[1]
        mouseDrag(sl, knob.x + knob.width / 2, sl.height / 2, sl.width, 0)
        compare(spy.count, 1)
        tryCompare(knob, "x", SimpleTheme.px(6), 1000, "knob returns after confirm")
    }
    function test_slide_half_does_not_confirm() {
        var sl = createTemporaryObject(slideComp, root, { y: 100 })
        spy.target = null; spy.signalName = "confirmed"; spy.target = sl
        var knob = sl.children[1]
        mouseDrag(sl, knob.x + knob.width / 2, sl.height / 2, (sl.width - knob.width) / 2, 0)
        compare(spy.count, 0)
    }
    function test_slide_tap_does_not_confirm() {
        var sl = createTemporaryObject(slideComp, root, { y: 100 })
        spy.target = null; spy.signalName = "confirmed"; spy.target = sl
        var knob = sl.children[1]
        for (var i = 0; i < 20; i++) mouseClick(knob)
        compare(spy.count, 0, "a tap must never fly the drone")
    }
    function test_slide_knob_left_at_end_does_not_confirm_on_tap() {
        // code review round 5 #7: a cancelled touch (system dialog, screen off) left the knob at the end and a later
        // plain tap on it confirmed. Put the knob at the end as such a touch would, then tap it.
        var sl = createTemporaryObject(slideComp, root, { y: 100 })
        spy.target = null; spy.signalName = "confirmed"; spy.target = sl
        var knob = sl.children[1]
        var end = sl.width - knob.width - SimpleTheme.px(6)
        knob.x = end
        tryCompare(knob, "x", end, 1000, "knob at the end (after the move animation)")
        mouseClick(knob)
        compare(spy.count, 0, "a tap on a knob already at the end must not confirm")
        tryCompare(knob, "x", SimpleTheme.px(6), 1000, "the knob goes back to the start")
        mouseDrag(sl, knob.x + knob.width / 2, sl.height / 2, sl.width, 0)
        compare(spy.count, 1, "a real slide afterwards still confirms")
    }
    function test_slide_reset_when_hidden() {
        var sl = createTemporaryObject(slideComp, root, { y: 100 })
        var knob = sl.children[1]
        knob.x = sl.width / 2
        tryCompare(knob, "x", sl.width / 2, 1000, "knob in the middle (after the move animation)")
        sl.visible = false
        tryCompare(knob, "x", SimpleTheme.px(6), 1000, "a hidden slide starts from the beginning")
    }
    function test_slide_narrow_track() {
        // abnormal: track narrower than the knob (tiny window / wrong layout)
        var sl = createTemporaryObject(slideComp, root, { y: 100, width: 150 })
        spy.target = null; spy.signalName = "confirmed"; spy.target = sl
        mouseClick(sl.children[1])
        compare(spy.count, 0, "tap on a too-narrow track must not confirm")
    }
    function test_slide_vertical_drag_ignored() {
        var sl = createTemporaryObject(slideComp, root, { y: 300 })
        spy.target = null; spy.signalName = "confirmed"; spy.target = sl
        var knob = sl.children[1]
        mouseDrag(sl, knob.x + knob.width / 2, sl.height / 2, 0, 200)
        compare(spy.count, 0)
    }
    function test_slide_random_drags() {
        var sl = createTemporaryObject(slideComp, root, { y: 100 })
        spy.target = null; spy.signalName = "confirmed"; spy.target = sl
        var knob = sl.children[1]
        var expected = 0
        for (var i = 0; i < 60; i++) {
            var maxX = sl.width - knob.width - SimpleTheme.px(6)
            var dx
            do { dx = Math.random() * sl.width * 1.2 - sl.width * 0.1 }
            while (Math.abs(SimpleTheme.px(6) + dx - (maxX - SimpleTheme.px(8))) < 20)   // skip the drag-threshold band
            var endX = Math.max(SimpleTheme.px(6), Math.min(maxX, SimpleTheme.px(6) + dx))
            if (endX >= maxX - SimpleTheme.px(8)) expected++
            mouseDrag(sl, knob.x + knob.width / 2, sl.height / 2, dx, 0)
            wait(200)
            compare(knob.x, SimpleTheme.px(6), "knob back at start")
        }
        compare(spy.count, expected)
    }

    // ---- SSegmented / SToggle / SButton / SSettingRow
    function test_segmented_click() {
        var sg = createTemporaryObject(segComp, root)
        spy.target = null; spy.signalName = "activated"; spy.target = sg
        mouseClick(sg, sg.width * 0.75, sg.height / 2)
        compare(sg.currentIndex, 1); compare(spy.signalArguments[0][0], 1)
        mouseClick(sg, sg.width * 0.25, sg.height / 2)
        compare(sg.currentIndex, 0)
    }
    function test_segmented_empty_model() {
        var sg = createTemporaryObject(segComp, root, { model: [] })
        mouseClick(sg); compare(sg.currentIndex, 0)
    }
    function test_toggle() {
        var t = createTemporaryObject(toggleComp, root, { x: 100, y: 100 })
        spy.target = null; spy.signalName = "toggled"; spy.target = t
        mouseClick(t); compare(spy.count, 1); compare(spy.signalArguments[0][0], true)
        verify(!t.checked, "a tap only asks for the new value; the owner sets checked")
        t.checked = true
        mouseClick(t); compare(spy.signalArguments[1][0], false)
        mouseClick(t, -10, t.height / 2); compare(spy.count, 3, "touch area extends 20 px around the toggle")
    }
    // A switch bound to a device state keeps following it after a tap (payload test 2026-11-20: searchlight and
    // auto torque stopped following the device once the tap had assigned checked).
    function test_toggle_keeps_binding() {
        var t = createTemporaryObject(boundToggleComp, root, { x: 100, y: 100 })
        mouseClick(t); verify(t.checked, "owner wrote the state, the binding shows it")
        t.state_ = false; verify(!t.checked, "device turned it off: the switch follows")
        t.ignore = true; mouseClick(t); verify(!t.checked, "a refused request leaves the switch as the device reports")
        t.state_ = true; verify(t.checked, "and it still follows the device")
    }
    function test_button_disabled() {
        var b = createTemporaryObject(buttonComp, root, { enabled_: false })
        spy.target = null; spy.signalName = "clicked"; spy.target = b
        mouseClick(b); compare(spy.count, 0)
        b.enabled_ = true; mouseClick(b); compare(spy.count, 1)
    }
    function test_setting_row_clickable() {
        var r = createTemporaryObject(rowComp, root)
        spy.target = null; spy.signalName = "clicked"; spy.target = r
        mouseClick(r); compare(spy.count, 0, "plain rows are not clickable")
        r.clickable = true; mouseClick(r); compare(spy.count, 1)
        r.locked = true; mouseClick(r); compare(spy.count, 1, "locked rows ignore taps")
    }
    function test_setting_row_control_keeps_clicks() {
        var r = createTemporaryObject(rowComp, root, { clickable: true })
        var t = toggleComp.createObject(r.children[r.children.length - 1])   // into the control slot (ctl), as `SSettingRow { SToggle {} }` does
        spy.target = null; spy.signalName = "clicked"; spy.target = r
        var p = t.mapToItem(r, t.width / 2, t.height / 2)
        var ts = createTemporaryObject(spyComp, root, { target: t, signalName: "toggled" })
        mouseClick(r, p.x, p.y)
        compare(ts.count, 1, "the control on the right still gets its tap")
        compare(spy.count, 0, "and the row does not open at the same time")
    }
    // ---- stress: rapid taps
    // ---- SText.fitMin (long translations, TASK-i18n-five-languages.md §3.5)
    function test_fit_short_text_keeps_size() {
        var t = createTemporaryObject(fitComp, root, { text: "Land" })
        compare(t.fontInfo.pixelSize, SimpleTheme.fs(24))
    }
    function test_fit_long_text_shrinks_not_below_min() {
        var t = createTemporaryObject(fitComp, root, { text: "Bắt đầu nhiệm vụ" })   // just over 200 px at 24
        verify(t.contentWidth <= t.width + 1, "fits: " + t.contentWidth)
        verify(t.fontInfo.pixelSize >= Math.round(SimpleTheme.fs(24) * 0.8), "min 80 %: " + t.fontInfo.pixelSize)
        var w = createTemporaryObject(fitComp, root, { text: "Hold 2 s to stop · 12 of 30 lines left · very long" })
        compare(w.fontInfo.pixelSize, Math.round(SimpleTheme.fs(24) * 0.8), "very long text stops at 80 %")
        verify(w.truncated, "then elides")
    }
    function test_fit_off_by_default() {
        var t = createTemporaryObject(fitComp, root, { text: "A much too long label for this box", fitMin: 1 })
        compare(t.fontInfo.pixelSize, SimpleTheme.fs(24))
    }
    function test_action_button_label_stays_in_button() {
        var b = createTemporaryObject(actionComp, root, { text: "Bắt đầu nhiệm vụ" })     // 171 px at 22 > 140
        var label = b.children[2]
        verify(label.contentWidth <= b.width + 1, "label " + label.contentWidth + " in " + b.width)
        verify(label.fontInfo.pixelSize < SimpleTheme.fs(22), "shrunk")
        SimpleTheme.textScale = 1.2
        verify(label.contentWidth <= b.width + 1, "large text: label " + label.contentWidth)
    }
    function test_stress_rapid_taps() {
        var t = createTemporaryObject(boundToggleComp, root, { x: 100, y: 100 })
        for (var i = 0; i < 500; i++) mouseClick(t)
        verify(!t.checked); verify(!t.state_)
        mouseClick(t); verify(t.checked, "binding still alive after 501 taps")
    }

    // language list: a saved value the list does not offer shows System, not a blank box (code review)
    function test_language_combo_unknown_value() {
        var f = QGroundControl.settingsManager.appSettings.qLocaleLanguage
        f.rawValue = 10000
        var c = createTemporaryObject(langComp, root)
        compare(c.currentIndex, c.languageValues.indexOf(10000))
        f.rawValue = 125                                  // Türk, saved by an older build
        compare(c.currentIndex, 0)
        f.rawValue = 25                                   // 简体中文
        compare(c.currentIndex, 0)
        f.rawValue = 66
        compare(c.currentIndex, c.languageValues.indexOf(66))
        f.rawValue = 0
    }
    // round 6 #6: a field disabled while typing (armed lock) drops the half-typed text instead of saving it
    function test_textfield_disabled_while_typing_does_not_save() {
        var tf = createTemporaryObject(textComp, tc)
        var other = createTemporaryObject(focusComp, tc)
        var spy = createTemporaryObject(spyComp, tc, { target: tf, signalName: "edited" })
        var input = findChild(tf, "stextInput")
        input.forceActiveFocus()
        input.text = "192.168.1."                  // half typed
        tf.enabled_ = false                        // the motors start: the field locks and loses the focus
        compare(spy.count, 0, "not saved")
        compare(tf.currentText, "192.168.1.10", "back to the saved value")
        tf.enabled_ = true
        input.forceActiveFocus()
        input.text = "192.168.1.20"
        other.forceActiveFocus()                   // normal focus loss saves
        compare(spy.count, 1)
        compare(spy.signalArguments[0][0], "192.168.1.20")
    }
    // round 6 #10: a Save button reads what is typed now (the button takes the focus, the field saves first)
    Component {
        id: formComp
        Item {
            width: 900; height: 200
            property string draft: "37.5"
            property string saved: ""
            property alias field: f
            property alias button: b
            STextField { id: f; text: parent.draft; decimal: true; onEdited: parent.draft = text }
            SButton { id: b; y: 120; text: "Save"; onClicked: parent.saved = parent.draft }
        }
    }
    function test_save_while_typing_saves_the_typed_value() {
        var form = createTemporaryObject(formComp, root)
        var input = findChild(form.field, "stextInput")
        input.forceActiveFocus()
        input.text = "37.6123"                     // typed, focus still in the field
        mouseClick(form.button)
        compare(form.saved, "37.6123")
        verify(!input.activeFocus)
    }
}
}
