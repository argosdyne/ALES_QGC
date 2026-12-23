/****************************************************************************
 * AQGC Simple UI — camera sign-in row of Settings › Video (Figma S64b 651:62, code review round 3 #15, 2026-12-06).
 * User name and password of an RTSP camera, kept in the secure store (VideoSettings rtspUser / rtspPassword,
 * fpvUser / fpvPassword). They never go into the stream address: VideoManager hands them to the video source
 * when the stream opens, and only to the host of the address they belong to.
 ****************************************************************************/
import QtQuick 2.12
import QGroundControl 1.0
import "."

Rectangle {
    id: si
    property string title:   qsTr("Camera sign-in")
    property string what:    qsTr("RTSP camera")
    property var    userFact
    property var    passwordFact
    property bool   editing: false
    // Windows keeps secrets with DPAPI, Android 6+ with the Android Keystore (bug #41571); without OS protection (older
    // Android) they are plain in the app settings file: say so (round 4 #14)
    readonly property bool _encrypted: { var pd = QGroundControl.corePlugin.privacyData; return !!pd && pd.secretsEncrypted }
    readonly property bool _set: !!userFact && !!passwordFact
                                 && (String(userFact.rawValue) !== "" || String(passwordFact.rawValue) !== "")

    height: col.height + SimpleTheme.px(40)
    radius: SimpleTheme.px(16); color: SimpleTheme.surfaceRaised

    Column {
        id: col
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
        anchors.margins: SimpleTheme.px(20); anchors.leftMargin: SimpleTheme.px(28)
        spacing: SimpleTheme.px(14)
        Item {
            width: parent.width; height: Math.max(SimpleTheme.px(68), txt.height)
            SIcon { id: icon; name: "lock"; size: 40; anchors.verticalCenter: parent.verticalCenter }
            Column {
                id: txt
                anchors.left: icon.right; anchors.leftMargin: SimpleTheme.px(22)
                anchors.right: chip.left; anchors.rightMargin: SimpleTheme.px(16)
                anchors.verticalCenter: parent.verticalCenter
                SText { width: parent.width; text: si.title; size: 30; medium: true }
                SText { width: parent.width; wrapMode: Text.WordWrap; size: 24; color: SimpleTheme.textSecondary
                        text: si._encrypted ? qsTr("User name and password of the %1 · kept encrypted on this device").arg(si.what)
                                            : qsTr("User name and password of the %1 · kept only in this app's storage (not encrypted)").arg(si.what) }
            }
            SStatusChip { id: chip; anchors.right: btn.left; anchors.rightMargin: SimpleTheme.px(16); anchors.verticalCenter: parent.verticalCenter
                          text: si._set ? qsTr("Set") : qsTr("Not set"); level: si._set ? "ok" : "off" }
            SButton {
                id: btn
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                kind: "secondary"; text: qsTr("Change")
                onClicked: si.editing = !si.editing
            }
        }
        Loader {
            // rebuilt on every open, so the fields start from the stored values
            active: si.editing
            width: parent.width
            height: active && item ? item.implicitHeight : 0   // an inactive Loader keeps its last height otherwise
            sourceComponent: Column {
                width: parent ? parent.width : 0
                spacing: SimpleTheme.px(12)
                Rectangle { width: parent.width; height: 1; color: SimpleTheme.line }
                SText { width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textSecondary
                        text: qsTr("Fill in only when the camera asks for a sign-in. Do not put the name and password in the address (rtsp://…).") }
                Row {
                    spacing: SimpleTheme.px(14)
                    STextField { id: userField; designWidth: 360; label: qsTr("User name"); text: si.userFact ? String(si.userFact.rawValue) : "" }
                    STextField { id: passField; designWidth: 360; label: qsTr("Password"); password: true; text: si.passwordFact ? String(si.passwordFact.rawValue) : "" }
                }
                SText { width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textSecondary
                        text: si._encrypted
                              ? qsTr("Sent to the camera only when the video opens; not shown on screens, in logs or in the settings file. Leave both empty to connect without a sign-in.")
                              : qsTr("Sent to the camera only when the video opens; not shown on screens or in logs. On Android it is kept in the app settings file without encryption. Leave both empty to connect without a sign-in.") }
                Row {
                    spacing: SimpleTheme.px(14)
                    SButton { kind: "primary"; text: qsTr("Save")
                              onClicked: {
                                  si.passwordFact.rawValue = passField.currentText
                                  si.userFact.rawValue = userField.currentText
                                  si.editing = false
                              } }
                    SButton { text: qsTr("Cancel"); onClicked: si.editing = false }
                }
            }
        }
    }
}
