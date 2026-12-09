import QtQuick 2.12
import "."

// [-] value unit [+]
Row {
    id: st
    property real   value:  0
    property real   step:   1
    property real   from:   0
    property real   to:     100
    property int    decimals: 0
    property string unit:   ""
    property bool   enabled_: true
    // + / - go to the next multiple of `step` (4.6 -> 5, 120.4 -> 120) instead of adding `step` to an off-step value
    property bool   snapToStep: false
    // the number on screen: a value outside from..to is never rounded onto the bound (4.6 shown as "5" next to a
    // 5 m minimum, 120.4 as "120" next to a red "above the limit 120"; high re-run H11)
    readonly property string shownText: {
        var d = decimals, t = value.toFixed(d)
        var bound = value < from - 1e-6 ? from : value > to + 1e-6 ? to : NaN
        while (isFinite(bound) && d < decimals + 2 && Number(t) === bound) t = value.toFixed(++d)
        return t
    }
    signal edited(real value)

    spacing: SimpleTheme.px(8)

    // The stepper never writes `value` itself: every caller binds `value` to its source and writes the source in
    // onEdited, so the binding shows the new value. Assigning `value` here broke that binding, and a reused sheet
    // then showed an old number while it sent another (Go here height, code review max finding 5).
    function _set(v) {
        if (!isFinite(v)) return            // ignore NaN / Infinity from callers
        v = Math.max(from, Math.min(to, v))
        v = Number(v.toFixed(decimals))
        if (v !== value) edited(v)
    }

    // one press of - (dir -1) or + (dir 1)
    function _press(dir) {
        if (!snapToStep || !(step > 0)) { _set(value + dir * step); return }
        var g = value / step          // 1e-6: float noise (29.9999999) must not swallow a press
        _set((dir > 0 ? Math.floor(g + 1e-6) + 1 : Math.ceil(g - 1e-6) - 1) * step)
    }

    SRoundIconButton { icon: "minus"; enabled_: st.enabled_ && st.value > st.from; onClicked: st._press(-1) }
    Item {
        width:  SimpleTheme.px(140)
        height: SimpleTheme.px(80)
        opacity: st.enabled_ ? 1 : 0.4
        Row {
            anchors.centerIn: parent
            spacing: SimpleTheme.px(6)
            SText { id: valueText; text: st.shownText; size: 34; bold: true }
            SText { text: st.unit; size: 22; color: SimpleTheme.textSecondary; anchors.baseline: valueText.baseline }
        }
    }
    SRoundIconButton { icon: "plus"; enabled_: st.enabled_ && st.value < st.to; onClicked: st._press(1) }
}
