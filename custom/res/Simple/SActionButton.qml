import QtQuick 2.12
import "."

// Left-side flight action: 96 px round button with label (Figma ui/ActionButton)
Item {
    id: control
    property string text:   ""
    property string icon:   ""
    property color  fill:   SimpleTheme.withAlpha(SimpleTheme.surfaceGlass, 0.92)
    property bool   enabled_: true
    signal clicked()

    width:  SimpleTheme.px(140)
    height: SimpleTheme.px(148)
    opacity: enabled_ ? 1 : 0.4

    Rectangle {
        id: circle
        anchors.horizontalCenter: parent.horizontalCenter
        width:  SimpleTheme.px(112)
        height: width
        radius: width / 2
        color:  mouse.pressed ? Qt.darker(control.fill, 1.3) : control.fill
        border.width: SimpleTheme.px(2)
        border.color: SimpleTheme.line
        SIcon { anchors.centerIn: parent; name: control.icon; size: 48 }
    }
    Rectangle {     // QA F1: backing so the label stays readable on a bright map
        anchors.centerIn: label
        width: label.contentWidth + SimpleTheme.px(16); height: label.implicitHeight + SimpleTheme.px(4)
        radius: height / 2
        color: SimpleTheme.withAlpha(SimpleTheme.bgBase, 0.6)
    }
    SText {
        id: label
        anchors.top: circle.bottom
        anchors.topMargin: SimpleTheme.px(8)
        anchors.horizontalCenter: parent.horizontalCenter
        width: control.width
        horizontalAlignment: Text.AlignHCenter
        text: control.text
        size: 22
        medium: true
        fitMin: 0.8
        style: Text.Raised
        styleColor: SimpleTheme.withAlpha("black", 0.7)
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
