import QtQuick 2.12
import "."

// Settings row: title + one-line description on the left, control on the right (Figma S09/S45)
Rectangle {
    id: row
    property string title:  ""
    property string sub:    ""
    property bool   locked: false
    property string lockReason: ""
    property bool   clickable: false        // whole row opens a sub-page (chevron rows, Figma S48)
    property bool   warn:   false           // needs action: orange tint, 2 px orange border, orange sub text (S46c)
    default property alias control: ctl.data
    signal clicked()

    width:  parent ? parent.width : 0
    height: Math.max(SimpleTheme.px(116), txt.implicitHeight + SimpleTheme.px(36))
    radius: SimpleTheme.px(16)
    color:  rowMouse.pressed ? Qt.darker(SimpleTheme.surfaceRaised, 1.25) : SimpleTheme.surfaceRaised
    border.width: warn ? SimpleTheme.px(2) : 0
    border.color: SimpleTheme.warn
    Rectangle { anchors.fill: parent; radius: parent.radius; visible: row.warn; color: SimpleTheme.tint(SimpleTheme.warn) }

    MouseArea {
        id: rowMouse
        anchors.fill: parent
        enabled: row.clickable && !row.locked
        onClicked: { row.forceActiveFocus(); row.clicked() }    // a field being typed in saves first (round 6 #10)
    }

    Column {
        id: txt
        anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(28)
        anchors.right: ctl.left; anchors.rightMargin: SimpleTheme.px(24)
        anchors.verticalCenter: parent.verticalCenter
        SText { width: parent.width; text: row.title; size: 30; medium: true }
        SText { width: parent.width; text: row.locked && row.lockReason !== "" ? row.lockReason : row.sub; size: 24; color: row.locked || row.warn ? SimpleTheme.warn : SimpleTheme.textSecondary; visible: text !== ""; wrapMode: Text.WordWrap; maximumLineCount: 3 }   // 3: long translations (ja S57 units)
    }
    Item {
        id: ctl
        anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(20)
        anchors.verticalCenter: parent.verticalCenter
        width: childrenRect.width; height: childrenRect.height
        opacity: row.locked ? 0.4 : 1
        enabled: !row.locked
    }
}
