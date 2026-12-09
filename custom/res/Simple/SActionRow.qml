import QtQuick 2.12
import "."

// AQGC Simple UI — one row of a list of actions (Figma v1.2 S78 "More actions": icon, title, one-line description,
// chevron or a hold hint on the right). A tap opens the row's own controls under it (default content);
// with holdMs > 0 the row itself is "hold to run" (fill grows, `activated` once after holdMs, release cancels).
Rectangle {
    id: row
    property string icon:         ""
    property string title:        ""
    property string subtitle:     ""
    property color  titleColor:   SimpleTheme.textPrimary
    property color  accent:       SimpleTheme.danger      // hold fill and hold hint colour
    property bool   enabled_:     true
    property bool   expanded:     false
    property int    holdMs:       0
    property string holdText:     qsTr("Hold")
    property real   progress:     0
    property bool   iconSquare:   false                    // S78 emergency stop: a stop square instead of an icon file
    default property alias content: extra.data
    signal clicked()
    signal activated()

    readonly property bool _hasExtra: extra.children.length > 0
    height: head.height + (extra.visible ? extra.height + SimpleTheme.px(18) : 0)
    radius: SimpleTheme.px(12)
    color:  SimpleTheme.surfaceRaised
    clip: true

    Rectangle {
        visible: row.holdMs > 0
        width: parent.width * row.progress; height: parent.height
        radius: parent.radius
        color: SimpleTheme.withAlpha(row.accent, 0.45)
    }
    Item {
        id: head
        width: parent.width; height: SimpleTheme.px(88)
        opacity: row.enabled_ ? 1 : 0.45
        Item {
            id: ic
            x: SimpleTheme.px(20); width: SimpleTheme.px(36); height: width
            anchors.verticalCenter: parent.verticalCenter
            SIcon { anchors.centerIn: parent; visible: !row.iconSquare && row.icon !== ""; name: row.icon; size: 36; color: SimpleTheme.textPrimary }
            Rectangle { anchors.centerIn: parent; visible: row.iconSquare; width: SimpleTheme.px(22); height: width
                        radius: SimpleTheme.px(4); color: "transparent"; border.width: SimpleTheme.px(3); border.color: SimpleTheme.textPrimary }
        }
        Column {
            anchors.left: ic.right; anchors.leftMargin: SimpleTheme.px(20)
            anchors.right: trail.left; anchors.rightMargin: SimpleTheme.px(12)
            anchors.verticalCenter: parent.verticalCenter
            SText { width: parent.width; text: row.title; size: 28; medium: true; color: row.titleColor; elide: Text.ElideRight; fitMin: 0.8 }
            SText { width: parent.width; text: row.subtitle; size: 20; color: SimpleTheme.textSecondary; visible: text !== ""
                    elide: Text.ElideRight; fitMin: 0.8 }
        }
        Item {
            id: trail
            anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(20)
            anchors.verticalCenter: parent.verticalCenter
            width: row.holdMs > 0 ? (row.enabled_ ? holdLbl.implicitWidth : 0) : row._hasExtra ? SimpleTheme.px(32) : 0
            height: SimpleTheme.px(36)
            SText { id: holdLbl; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    visible: row.holdMs > 0 && row.enabled_; text: row.holdText; size: 24; medium: true; color: row.accent }
            SIcon { anchors.centerIn: parent; visible: row.holdMs === 0 && row._hasExtra; name: "chevron"; size: 32
                    color: SimpleTheme.textPrimary; rotation: row.expanded ? 90 : 0 }
        }
        NumberAnimation {
            id: fill
            target: row; property: "progress"; from: 0; to: 1; duration: row.holdMs
            onFinished: if (ma.pressed) { row.activated(); row.progress = 0 }
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            enabled: row.enabled_
            onPressed: if (row.holdMs > 0) { row.forceActiveFocus(); fill.restart() }
            onReleased: if (row.holdMs > 0) { fill.stop(); row.progress = 0 }
            onCanceled: if (row.holdMs > 0) { fill.stop(); row.progress = 0 }
            onClicked: if (row.holdMs === 0) row.clicked()
        }
    }
    Column {
        id: extra
        visible: row.expanded && row._hasExtra
        x: SimpleTheme.px(20); y: head.height
        width: parent.width - SimpleTheme.px(40)
        spacing: SimpleTheme.px(10)
    }
}
