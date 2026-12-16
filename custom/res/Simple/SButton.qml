import QtQuick 2.12
import "."

// Rounded button. kind: "primary" | "secondary" | "danger" | "ghost" | "selected" | "outline"
// v1.2 (Design System §8): primary = the one run button of a screen (filled green, dark text); danger = light red,
// red border, red text (filled red only for the emergency stop); selected = chosen option (green tint + 2 px border);
// outline = a green action that is not the run button (2 px green border, light green tint; one filled green per screen, bug #41564).
Rectangle {
    id: control
    property string text:       ""
    property string icon:       ""
    property string kind:       "secondary"
    property real   designHeight: 96
    property real   textSize:   28
    property bool   enabled_:   true
    property color  textColor:  kind === "danger" ? SimpleTheme.textDanger
                              : kind === "primary" ? SimpleTheme.textOnAccent : SimpleTheme.textPrimary
    property color  fillColor:  kind === "primary" ? SimpleTheme.brandGreen
                              : kind === "danger"  ? SimpleTheme.tint(SimpleTheme.danger)
                              : kind === "selected" ? SimpleTheme.accentTint
                              : kind === "outline" ? SimpleTheme.withAlpha(SimpleTheme.brandGreen, 0.12)
                              : kind === "ghost" ? "transparent"
                              : SimpleTheme.surfaceControl
    property real   fitMin:     1          // < 1: a label wider than the button shrinks to this share before eliding
    signal clicked()

    // from the label's natural width (not the Row), so a narrower button can elide its label without a loop
    readonly property real _iconW: icon !== "" ? SimpleTheme.px(32 + 12) : 0
    implicitWidth:  _iconW + label.implicitWidth + SimpleTheme.px(56)
    implicitHeight: SimpleTheme.px(designHeight)
    radius:         SimpleTheme.px(16)
    opacity:        enabled_ ? 1 : 0.4
    color:          mouse.pressed ? Qt.darker(fillColor, 1.25) : fillColor
    border.width:   kind === "ghost" || kind === "danger" || kind === "selected" || kind === "outline" ? SimpleTheme.px(2) : 0
    border.color:   kind === "danger" ? SimpleTheme.danger : kind === "selected" || kind === "outline" ? SimpleTheme.brandGreen : SimpleTheme.line

    Row {
        id: row
        anchors.centerIn: parent
        spacing: SimpleTheme.px(12)
        SIcon {
            visible: control.icon !== ""
            name: control.icon
            size: 32
            color: control.textColor
            anchors.verticalCenter: parent.verticalCenter
        }
        SText {
            id: label
            width: Math.min(implicitWidth, Math.max(0, control.width - SimpleTheme.px(56) - control._iconW))
            elide: Text.ElideRight
            fitMin: control.fitMin
            text: control.text
            size: control.textSize
            bold: true
            color: control.textColor
            anchors.verticalCenter: parent.verticalCenter
        }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: control.enabled_
        // take the focus first: a text field being typed in finishes (editingFinished) and saves what is typed now,
        // before this button reads it (code review round 6 #10: Save while typing saved the old value)
        onClicked: { control.forceActiveFocus(); control.clicked() }
    }
}
