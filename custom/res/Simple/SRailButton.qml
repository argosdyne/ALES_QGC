import QtQuick 2.12
import "."

// v1.2 navigation rail item (Figma v1.2 S04 rail: 100 px wide, icon 40 over a label).
// kind: "nav" (place: current = accentTint + green) | "action" (flight action on surface/raised) | "run" (filled green,
// dark icon and text: one per screen) | "menu" (☰, open = ✕ on accentTint) | "danger" (S118 emergency stop: red tint +
// 2 px red border, red text)
Item {
    id: control
    property string text:     ""
    property string icon:     ""
    property string kind:     "nav"
    property bool   current:  false
    property bool   enabled_: true
    signal clicked()

    width:  SimpleTheme.px(100)
    height: SimpleTheme.px(kind === "nav" ? 90 : kind === "menu" ? 80 : 100)
    opacity: enabled_ ? 1 : 0.4

    readonly property color _fg: kind === "run" ? SimpleTheme.textOnAccent
                               : kind === "danger" ? SimpleTheme.textDanger
                               : current ? SimpleTheme.brandGreen
                               : kind === "nav" ? SimpleTheme.textSecondary : SimpleTheme.textPrimary

    Rectangle {
        anchors.fill: parent
        radius: SimpleTheme.px(12)
        color: control.kind === "run" ? (mouse.pressed ? SimpleTheme.brandGreenDark : SimpleTheme.brandGreen)
             : control.current ? SimpleTheme.accentTint
             : control.kind === "danger" ? (mouse.pressed ? SimpleTheme.withAlpha(SimpleTheme.danger, 0.35) : SimpleTheme.tint(SimpleTheme.danger))
             : control.kind === "action" ? (mouse.pressed ? SimpleTheme.surfaceControl : SimpleTheme.surfaceRaised)
             : mouse.pressed ? SimpleTheme.surfaceRaised : "transparent"
        border.width: control.kind === "danger" ? SimpleTheme.px(2) : control.kind === "action" ? SimpleTheme.px(1) : 0
        border.color: control.kind === "danger" ? SimpleTheme.danger : SimpleTheme.lineSoft
    }
    SIcon {
        anchors.horizontalCenter: parent.horizontalCenter
        y: control.kind === "menu" ? (parent.height - height) / 2 : SimpleTheme.px(control.kind === "nav" ? 10 : 15)
        name: control.icon
        size: 40
        color: control._fg
    }
    SText {
        visible: control.text !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        y: SimpleTheme.px(control.kind === "nav" ? 54 : 59)
        width: parent.width - SimpleTheme.px(8)
        height: SimpleTheme.px(30)
        horizontalAlignment: Text.AlignHCenter
        text: control.text
        size: 20
        medium: control.kind === "nav" && !control.current
        bold: control.kind !== "nav" || control.current
        fitMin: 0.7
        color: control._fg
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: control.enabled_
        onClicked: control.clicked()
    }
}
