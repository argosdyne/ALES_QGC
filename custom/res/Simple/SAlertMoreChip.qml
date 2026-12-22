/****************************************************************************
 * AQGC Simple UI — "+N alerts" chip under the fly-screen alert stack (Figma v1.2 §8-A, Tuleap task 44648)
 * 48 high: "+N alerts" and the hidden titles on one elided line. A tap opens the messages panel ("Active alerts").
 ****************************************************************************/
import QtQuick 2.12
import "."

Rectangle {
    id: chip
    property int  count:  0
    property var  titles: []
    signal clicked()

    visible: count > 0
    readonly property real _maxW: parent && parent.bannerWidth > 0 ? parent.bannerWidth : SimpleTheme.px(760)
    width: Math.min(_maxW, row.implicitWidth + SimpleTheme.px(36))
    height: SimpleTheme.px(48)
    radius: height / 2
    color: SimpleTheme.surfaceGlass
    border.width: 1; border.color: SimpleTheme.lineSoft

    Row {
        id: row
        x: SimpleTheme.px(18)
        anchors.verticalCenter: parent.verticalCenter
        spacing: SimpleTheme.px(10)
        SIcon { name: "bell"; size: 26; color: SimpleTheme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
        SText {
            objectName: "alertMoreCount"
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("+%n alerts", "", chip.count); size: 24; bold: true
        }
        SText {
            id: list
            objectName: "alertMoreTitles"
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, Math.max(0, chip._maxW - row.x - x - SimpleTheme.px(18)))
            visible: chip.titles.length > 0
            text: chip.titles.join(" · "); size: 22; color: SimpleTheme.textSecondary
            elide: Text.ElideRight; maximumLineCount: 1; wrapMode: Text.NoWrap
        }
    }
    MouseArea { anchors.fill: parent; onClicked: chip.clicked() }
}
