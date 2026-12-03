import QtQuick 2.12
import "."

// Top-bar status chip: icon + value + label (Figma ui/StatusChip). level: ok | warn | danger | off
Rectangle {
    id: chip
    property string icon:   ""
    property string value:  ""
    property string label:  ""
    property string level:  "ok"
    property bool   dot:    false       // small orange dot (e.g. link not protected while a signing key exists, S66)
    signal clicked()

    readonly property color _levelColor: level === "danger" ? SimpleTheme.danger
                                       : level === "warn"   ? SimpleTheme.warn
                                       : level === "off"    ? SimpleTheme.textTertiary
                                       : SimpleTheme.ok

    implicitWidth:  row.implicitWidth + SimpleTheme.px(32)
    height:         SimpleTheme.px(72)
    radius:         SimpleTheme.px(16)
    // v1.2: no chip filled with a status colour: tint + the status colour on the icon only
    color:          level === "danger" || level === "warn" ? SimpleTheme.tint(_levelColor) : SimpleTheme.surfaceRaised
    border.width:   level === "danger" ? SimpleTheme.px(2) : 0
    border.color:   SimpleTheme.danger

    Row {
        id: row
        anchors.centerIn: parent
        spacing: SimpleTheme.px(12)
        SIcon {
            name: chip.icon
            size: 36
            color: chip._levelColor
            anchors.verticalCenter: parent.verticalCenter
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            SText { text: chip.value; size: 28; bold: true }
            SText { text: chip.label; size: 22; color: SimpleTheme.textSecondary }
        }
    }
    Rectangle {
        visible: chip.dot
        width: SimpleTheme.px(16); height: width; radius: width / 2
        color: SimpleTheme.warn
        anchors.right: parent.right; anchors.top: parent.top; anchors.margins: SimpleTheme.px(8)
    }
    MouseArea { anchors.fill: parent; onClicked: chip.clicked() }
}
