/****************************************************************************
 * AQGC Simple UI — centred modal sheet (Figma S67 / S81–S90 pattern): dim 40 %, surface, radius 16, padding 36/40,
 * title 36 bold, optional subtitle 24 and step dots. Children go into a Column (spacing 16).
 ****************************************************************************/
import QtQuick 2.12
import QtQuick.Controls 2.12
import "."

Popup {
    id: sh
    property string title: ""
    property string subtitle: ""
    property int    steps: 0         // > 0: step dots
    property int    step: 0
    property real   designWidth: 1000
    property bool   closeOnOutside: false
    // locked: a running step that only the sheet's own buttons may end (e.g. CompassMot): Esc, the Android Back key and
    // taps outside do not close it, and Back / Esc are swallowed so they do not reach the window (code review 2026-12-04)
    property bool   locked: false
    // ✕ at the right end of the title row (Figma S84 / S85 / S89 pattern, bug #41561): the same as Esc / Back, so a sheet
    // that must not close by Esc is `locked` (no ✕ then)
    property bool   closable: true
    default property alias content: body.data
    readonly property real innerWidth: width - leftPadding - rightPadding

    parent: Overlay.overlay
    modal: true
    focus: true
    // a critical alert / the emergency-stop combo brings the pilot to the fly screen: an open sheet must not cover it
    // (round 10 backlog item 5); a locked sheet (a running ground step) stays
    property Connections _alertConn: Connections {
        target: SimpleAlerts
        function onCloseSheets() { if (sh.visible && !sh.locked) sh.close() }
    }
    // Tuleap #9614: no close on a tap outside while the on-screen keyboard is up (taps while it opens or closes)
    closePolicy: locked ? Popup.NoAutoClose
               : closeOnOutside && !Qt.inputMethod.visible ? (Popup.CloseOnEscape | Popup.CloseOnPressOutside) : Popup.CloseOnEscape
    x: parent ? Math.round((parent.width - width) / 2) : 0
    y: parent ? Math.max(SimpleTheme.px(16), Math.round((parent.height - height) / 2)) : 0
    width: Math.min(SimpleTheme.px(designWidth), parent ? parent.width - SimpleTheme.px(32) : SimpleTheme.px(designWidth))
    topPadding: SimpleTheme.px(36); bottomPadding: SimpleTheme.px(36)
    leftPadding: SimpleTheme.px(40); rightPadding: SimpleTheme.px(40)
    background: Rectangle { color: SimpleTheme.surfaceRaised; radius: SimpleTheme.px(16); border.width: SimpleTheme.px(2); border.color: SimpleTheme.line }
    Overlay.modal: Rectangle { color: SimpleTheme.dim }

    // taller than the window: the content scrolls (buttons stay reachable)
    contentItem: Flickable {
        focus: sh.locked                // takes the keys only while locked (text fields keep their focus otherwise)
        Keys.onPressed: if (sh.locked && (event.key === Qt.Key_Back || event.key === Qt.Key_Escape)) event.accepted = true
        Keys.onReleased: if (sh.locked && (event.key === Qt.Key_Back || event.key === Qt.Key_Escape)) event.accepted = true
        implicitHeight: Math.min(sheetCol.height, (sh.parent ? sh.parent.height : SimpleTheme.px(1080)) - SimpleTheme.px(32) - sh.topPadding - sh.bottomPadding)
        contentHeight: sheetCol.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: width
        Column {
            id: sheetCol
            width: sh.innerWidth
            spacing: SimpleTheme.px(16)
            Item {
                width: parent.width
                height: Math.max(titleText.height, closeBtn.visible ? closeBtn.height : 0)
                SText { id: titleText; width: parent.width - (closeBtn.visible ? closeBtn.width + SimpleTheme.px(16) : 0)
                        anchors.verticalCenter: parent.verticalCenter
                        text: sh.title; size: 36; bold: true; wrapMode: Text.WordWrap }
                SRoundIconButton {
                    id: closeBtn
                    objectName: "sheetClose"
                    visible: sh.closable && !sh.locked
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    designWidth: 56; designHeight: 56; iconSize: 32
                    radius: SimpleTheme.px(12)      // v1.2 close button (as SPanel)
                    icon: "close"
                    onClicked: sh.close()
                }
            }
            Row {
                visible: sh.steps > 0
                spacing: SimpleTheme.px(10)
                Repeater {
                    model: sh.steps
                    Rectangle { width: SimpleTheme.px(index === sh.step ? 48 : 16); height: SimpleTheme.px(16); radius: height / 2
                                color: index <= sh.step ? SimpleTheme.ok : SimpleTheme.line }
                }
            }
            SText { visible: text !== ""; width: parent.width; text: sh.subtitle; size: 24; color: SimpleTheme.textSecondary; wrapMode: Text.WordWrap }
            Column {
                id: body
                width: parent.width
                spacing: SimpleTheme.px(16)
            }
        }
    }
}
