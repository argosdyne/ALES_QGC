import QtQuick 2.12
import "."

// "Slide to confirm" track (Figma S03/S33/S38). Emits confirmed() when the knob reaches the end.
Rectangle {
    id: slide
    property string text: ""
    property bool   danger: false           // deleting / irreversible: red knob (Design System §8, bug #41565)
    signal confirmed()

    height: SimpleTheme.px(96)
    radius: SimpleTheme.px(48)
    color:  SimpleTheme.surfaceControl
    opacity: enabled ? 1 : 0.4                  // a disabled slide (e.g. S03 minimum above maximum) looks off

    function reset() { knob.x = SimpleTheme.px(6) }
    onVisibleChanged: if (!visible) reset()      // a sheet closed mid-slide starts from the beginning next time

    SText {
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: SimpleTheme.px(40)
        text: slide.text
        size: 28
        medium: true
        color: SimpleTheme.textSecondary
        opacity: 1 - (knob.x / Math.max(1, slide.width - knob.width))
    }
    Rectangle {
        id: knob
        x: SimpleTheme.px(6)
        y: SimpleTheme.px(6)
        width:  SimpleTheme.px(156)
        height: parent.height - SimpleTheme.px(12)
        radius: height / 2
        color:  slide.danger ? SimpleTheme.danger : SimpleTheme.brandGreen
        SIcon { anchors.centerIn: parent; name: "chevron"; size: 40; color: slide.danger ? SimpleTheme.textPrimary : SimpleTheme.textOnAccent }
        Behavior on x { enabled: !drag.drag.active; NumberAnimation { duration: 150 } }
        MouseArea {
            id: drag
            anchors.fill: parent
            drag.target: knob
            drag.axis: Drag.XAxis
            drag.minimumX: SimpleTheme.px(6)
            drag.maximumX: slide.width - knob.width - SimpleTheme.px(6)
            property real startX: -1        // knob position when this press began; -1 = no press
            onPressed: startX = knob.x
            onReleased: {
                // Confirm only after a real slide within this press: the track must leave room to move (a too-narrow
                // track would otherwise confirm on a plain tap), the press must start at the beginning and the knob
                // must reach the end. A knob left at the end by a cancelled touch never confirms on a later tap
                // (code review round 5 #7).
                var travel = drag.drag.maximumX - drag.drag.minimumX
                if (travel > SimpleTheme.px(40) && startX >= 0 && startX <= drag.drag.minimumX + SimpleTheme.px(8)
                        && knob.x >= drag.drag.maximumX - SimpleTheme.px(8)) {
                    slide.confirmed()
                }
                startX = -1
                slide.reset()
            }
            // the touch was taken away (system dialog, screen off, window lost focus): nothing is sent
            onCanceled: { startX = -1; slide.reset() }
        }
    }
}
