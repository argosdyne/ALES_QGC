import QtQuick 2.12
import "."

// Segmented control. model: array of strings
Rectangle {
    id: seg
    property var    model:          []
    property int    currentIndex:   0
    property real   designWidth:    300
    property real   textSize:       24
    property int    dangerIndex:    -1      // this choice, when selected, is red (e.g. S32 "Do not enter", bug #41565)
    property var    disabledItems:  []      // indexes shown at 40 % that cannot be picked (e.g. a map style the provider lacks)
    signal activated(int index)

    width:  SimpleTheme.px(designWidth)
    height: SimpleTheme.px(80)
    radius: SimpleTheme.px(16)
    color:  SimpleTheme.surfaceControl

    Row {
        anchors.fill: parent
        anchors.margins: SimpleTheme.px(4)
        spacing: SimpleTheme.px(4)
        Repeater {
            model: seg.model
            Rectangle {
                width:  (seg.width - SimpleTheme.px(8) - SimpleTheme.px(4) * (seg.model.length - 1)) / seg.model.length
                height: parent.height
                radius: SimpleTheme.px(12)
                readonly property bool _off: seg.disabledItems.indexOf(index) >= 0
                opacity: _off ? 0.4 : 1
                // v1.2 selected choice: green tint + 2 px green border + white text
                readonly property bool _red: index === seg.dangerIndex
                color:  index === seg.currentIndex ? (_red ? SimpleTheme.tint(SimpleTheme.danger) : SimpleTheme.accentTint) : "transparent"
                border.width: index === seg.currentIndex ? SimpleTheme.px(2) : 0
                border.color: _red ? SimpleTheme.danger : SimpleTheme.brandGreen
                SText {
                    anchors.centerIn: parent
                    width: parent.width - SimpleTheme.px(8)
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData
                    size: seg.textSize
                    bold: true
                    fitMin: 0.8
                    color: index === seg.currentIndex ? SimpleTheme.textPrimary : SimpleTheme.textSecondary
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: !parent._off
                    onClicked: { seg.currentIndex = index; seg.activated(index) }
                }
            }
        }
    }
}
