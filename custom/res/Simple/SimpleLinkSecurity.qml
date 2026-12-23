/****************************************************************************
 * AQGC Simple UI — S66 Settings › Connection › Link security (Figma node 119:39331, 00 Overview §10)
 * How the links to the drone and to online services are protected. Orange = action needed.
 * - Drone control link · MAVLink: MAVLink 2 signing (corePlugin.linkSecurity, src/comm/MAVLinkSigning). The key goes
 *   to the drone only over a USB cable (or a link to this PC, SITL), drone disarmed. Set / change / remove. One key
 *   per drone: the row shows the connected drone's key.
 *   Key list (bug #41553): every key in this app (fingerprint and date only, never the key), the connected drone's
 *   marked. A key is removed with its drone connected over USB (Remove key), so the list has no delete button.
 * - Video stream (RTSP): not encrypted (information, blue).
 * - RTK correction (NTRIP): "Use TLS" switch (setting Custom/ntripUseTls, bug #41553). Off = account sent without
 *   encryption (orange); on = TLS with the caster's certificate checked (green). Only for casters that offer TLS.
 *   Flight zone service (Altitude Angel): HTTPS, certificate checked.
 * - The Doodle Labs radio password / encryption cards were removed with the Doodle Labs radio support
 *   (code review round 6 #13, user decision: delete the Doodle radio).
 ****************************************************************************/
import QtQuick 2.12
import QGroundControl 1.0
import "."

Column {
    id: ls
    signal backRequested()
    spacing: SimpleTheme.px(16)

    readonly property var  _sec:   QGroundControl.corePlugin.linkSecurity
    readonly property var  _pd:    QGroundControl.corePlugin.privacyData
    readonly property var  _tls:   QGroundControl.corePlugin.settings ? QGroundControl.corePlugin.settings.ntripUseTls : null
    readonly property bool _tlsOn: !!_tls && !!_tls.rawValue
    readonly property var  _keys:  _sec ? _sec.keys : []
    readonly property bool _key:   !!_sec && _sec.droneHasKey     // this drone's key (one key per drone, code review 10 #26)
    readonly property bool _anyKey: !!_sec && _sec.hasKey
    readonly property int  _state: _sec ? _sec.activeState : -1
    property string confirm: ""            // "" | "set" | "remove"

    // chip for the drone link: no drone / protected / not protected / key mismatch
    readonly property var _chip: _state === 2 ? { t: qsTr("Protected"), l: "ok" }
                               : _state === 3 ? { t: qsTr("Key mismatch"), l: "danger" }
                               : _state < 0   ? { t: _anyKey ? qsTr("Key set") : qsTr("No key"), l: _anyKey ? "info" : "warn" }
                               : { t: qsTr("Not protected"), l: "warn" }
    readonly property string _blockText: !_sec ? ""
        : _sec.pairBlock === "novehicle" ? qsTr("Connect the drone first.")
        : _sec.pairBlock === "armed"     ? qsTr("Land and turn the motors off first.")
        : _sec.pairBlock === "usb"       ? qsTr("Connect the drone with a USB cable to set the key. Over the radio the key would travel unprotected.")
        : ""
    readonly property var _result: !_sec || _sec.result === "" ? null
        : _sec.result === "ok"        ? { t: qsTr("The drone accepted the key. This link is now protected."), l: "ok" }
        : _sec.result === "refused"   ? { t: qsTr("The drone did not accept the key. Check the firmware supports MAVLink signing and try again over USB."), l: "warn" }
        : _sec.result === "reverted"  ? { t: qsTr("The drone did not accept the new key, so the app went back to the old key."), l: "warn" }
        : _sec.result === "removed"   ? { t: qsTr("The key was removed from the drone and from this app."), l: "info" }
        : _sec.result === "removefailed" ? { t: qsTr("The drone did not confirm the removal and still uses its key, so the app kept it. Try again over USB."), l: "warn" }
        : { t: qsTr("The key was deleted from this app. Paired drones must be paired again."), l: "info" }

    // header: breadcrumb + title + description
    Row {
        spacing: SimpleTheme.px(8)
        SText { text: qsTr("Connection"); size: 24; color: SimpleTheme.textLink
                MouseArea { anchors.fill: parent; anchors.margins: -SimpleTheme.px(12); onClicked: ls.backRequested() } }
        SIcon { name: "chevron"; size: 28; anchors.verticalCenter: parent.verticalCenter }
    }
    SText { text: qsTr("Link security"); size: 40; bold: true }
    SText { width: parent.width; wrapMode: Text.WordWrap; size: 24; color: SimpleTheme.textSecondary
            text: qsTr("How the links to the drone and to online services are protected. Orange = not protected.") }

    // ---- drone control link (MAVLink signing)
    Rectangle {
        width: parent.width; height: mavCol.height + SimpleTheme.px(40)
        radius: SimpleTheme.px(16); color: SimpleTheme.surfaceRaised
        Column {
            id: mavCol
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            anchors.margins: SimpleTheme.px(20); anchors.leftMargin: SimpleTheme.px(28)
            spacing: SimpleTheme.px(14)
            Item {
                width: parent.width; height: Math.max(SimpleTheme.px(80), mavText.height)
                SIcon { id: mavIcon; name: "link"; size: 40; anchors.verticalCenter: parent.verticalCenter }
                Column {
                    id: mavText
                    anchors.left: mavIcon.right; anchors.leftMargin: SimpleTheme.px(22)
                    anchors.right: mavChip.left; anchors.rightMargin: SimpleTheme.px(16)
                    anchors.verticalCenter: parent.verticalCenter
                    SText { width: parent.width; text: qsTr("Drone control link · MAVLink"); size: 30; medium: true }
                    SText { width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textSecondary
                            text: ls._key ? qsTr("Signed with a key shared by this app and the drone · key %1, set %2").arg(ls._sec.fingerprint).arg(ls._sec.keyDate)
                                          : qsTr("No key yet: anyone on the radio network could send commands to the drone.") }
                }
                SStatusChip { id: mavChip; anchors.right: mavBtn.left; anchors.rightMargin: SimpleTheme.px(16); anchors.verticalCenter: parent.verticalCenter
                              text: ls._chip.t; level: ls._chip.l }
                SButton {
                    id: mavBtn
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    kind: ls._key ? "secondary" : "outline"   // "Send the key" below is the run button (bug #41564)
                    text: ls._key ? qsTr("Change key") : qsTr("Set key")
                    enabled_: !!ls._sec && !ls._sec.busy
                    onClicked: ls.confirm = ls.confirm === "" ? "set" : ""
                }
            }
            SText { visible: ls._state === 3; width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textDanger
                    text: qsTr("This drone uses another key and ignores this app's commands. Change or remove its key with the tablet that paired it, or reset the drone's key over USB.") }
            SText { visible: ls._sec && ls._sec.busy; width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textSecondary
                    text: qsTr("Waiting for the drone to answer with the new key…") }
            Rectangle {
                visible: !!ls._result
                width: parent.width; height: resText.height + SimpleTheme.px(24); radius: SimpleTheme.px(12)
                color: ls._result ? SimpleTheme.withAlpha(ls._result.l === "ok" ? SimpleTheme.ok : ls._result.l === "warn" ? SimpleTheme.warn : SimpleTheme.info, 0.18) : "transparent"
                SText { id: resText; anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: SimpleTheme.px(18); anchors.rightMargin: SimpleTheme.px(18)
                        wrapMode: Text.WordWrap; size: 22; text: ls._result ? ls._result.t : "" }
            }
            // set / change / remove (inline, on the ground over USB)
            Column {
                visible: ls.confirm !== ""
                width: parent.width
                spacing: SimpleTheme.px(12)
                Rectangle { width: parent.width; height: 1; color: SimpleTheme.line }
                SText { width: parent.width; wrapMode: Text.WordWrap; size: 24
                        text: ls._key ? qsTr("A new key is sent to this drone and used from now on. Other paired drones keep their own keys.")
                                      : qsTr("A new key is made on this tablet and sent to the drone. From then on the drone only obeys this app (and others with the same key).") }
                SText { visible: ls._blockText !== ""; width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textDanger; text: ls._blockText }
                Row {
                    spacing: SimpleTheme.px(14)
                    SButton { kind: "primary"; text: ls._key ? qsTr("Send a new key") : qsTr("Send the key")
                              enabled_: !!ls._sec && ls._sec.pairBlock === "" && !ls._sec.busy
                              onClicked: { ls.confirm = ""; ls._sec.pair() } }
                    SButton { visible: ls._key; kind: "danger"; text: qsTr("Remove key")
                              enabled_: !!ls._sec && ls._sec.pairBlock === "" && !ls._sec.busy
                              onClicked: { ls.confirm = ""; ls._sec.removeKey() } }
                    SButton { text: qsTr("Cancel"); onClicked: ls.confirm = "" }
                }
            }
            // keys in this app, one per paired drone (bug #41553)
            Column {
                visible: ls._keys.length > 0
                width: parent.width
                spacing: SimpleTheme.px(10)
                Rectangle { width: parent.width; height: 1; color: SimpleTheme.line }
                SText { text: qsTr("KEYS IN THIS APP"); size: 22; medium: true; color: SimpleTheme.textTertiary }
                Repeater {
                    model: ls._keys
                    Item {
                        width: parent.width; height: SimpleTheme.px(48)
                        SIcon { id: keyIcon; name: "lock"; size: 28; anchors.verticalCenter: parent.verticalCenter }
                        SText {
                            anchors.left: keyIcon.right; anchors.leftMargin: SimpleTheme.px(16)
                            anchors.right: keyTag.left; anchors.rightMargin: SimpleTheme.px(12)
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight; size: 24
                            text: (modelData.shared ? qsTr("Shared key %1 (the app's first key)").arg(modelData.fingerprint)
                                                    : qsTr("Drone key %1").arg(modelData.fingerprint))
                                  + (modelData.date !== "" ? " · " + qsTr("set %1").arg(modelData.date) : "")
                        }
                        SStatusChip { id: keyTag; visible: modelData.active; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                      text: qsTr("This drone"); level: "ok" }
                    }
                }
                SText { width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textSecondary
                        text: qsTr("To remove a drone's key, connect that drone with a USB cable and use Remove key.") }
            }
        }
    }

    // information row (no switch): RTSP before NTRIP, Altitude Angel after it (Figma S66 order)
    Component {
        id: infoRowComp
        Rectangle {
            width: ls.width; height: Math.max(SimpleTheme.px(104), infoText.height + SimpleTheme.px(36))
            radius: SimpleTheme.px(16); color: SimpleTheme.surfaceRaised
            SIcon { id: infoIcon; name: modelData.icon; size: 40; anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(28); anchors.verticalCenter: parent.verticalCenter }
            Column {
                id: infoText
                anchors.left: infoIcon.right; anchors.leftMargin: SimpleTheme.px(22)
                anchors.right: infoChip.left; anchors.rightMargin: SimpleTheme.px(16)
                anchors.verticalCenter: parent.verticalCenter
                SText { width: parent.width; text: modelData.t; size: 30; medium: true }
                SText { width: parent.width; wrapMode: Text.WordWrap; text: modelData.s; size: 22; color: SimpleTheme.textSecondary }
            }
            SStatusChip { id: infoChip; anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(28); anchors.verticalCenter: parent.verticalCenter
                          text: modelData.c; level: modelData.l }
        }
    }

    // ---- other links (information)
    Repeater {
        delegate: infoRowComp
        model: [
            { icon: "video", t: qsTr("Video stream · RTSP"), s: ls._pd && ls._pd.secretsEncrypted ? qsTr("Camera video is not encrypted · the camera sign-in is kept encrypted on this device (Video › Camera sign-in)")
                                                       : qsTr("Camera video is not encrypted · the camera sign-in is kept in this app's storage, not encrypted (Video › Camera sign-in)"), c: qsTr("Not encrypted"), l: "info" }
        ]
    }

    // ---- RTK correction (NTRIP): TLS switch (Figma S66, bug #41553)
    Rectangle {
        objectName: "ntripRow"
        width: ls.width; height: Math.max(SimpleTheme.px(104), ntripText.height + SimpleTheme.px(36))
        radius: SimpleTheme.px(16); color: SimpleTheme.surfaceRaised
        SIcon { id: ntripIcon; name: "gps"; size: 40; anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(28); anchors.verticalCenter: parent.verticalCenter }
        Column {
            id: ntripText
            anchors.left: ntripIcon.right; anchors.leftMargin: SimpleTheme.px(22)
            anchors.right: ntripChip.left; anchors.rightMargin: SimpleTheme.px(16)
            anchors.verticalCenter: parent.verticalCenter
            SText { width: parent.width; text: qsTr("RTK correction · NTRIP"); size: 30; medium: true }
            SText { width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textSecondary
                    text: ls._tlsOn ? qsTr("TLS · server certificate checked. If the caster does not offer TLS on this port, RTK cannot log in: turn TLS off.")
                                    : qsTr("User name and password are sent without encryption (NTRIP 1). Turn on TLS if the caster supports it.") }
        }
        SStatusChip { id: ntripChip; anchors.right: tlsLabel.left; anchors.rightMargin: SimpleTheme.px(20); anchors.verticalCenter: parent.verticalCenter
                      text: ls._tlsOn ? qsTr("Protected") : qsTr("Not encrypted"); level: ls._tlsOn ? "ok" : "warn" }
        SText { id: tlsLabel; anchors.right: tlsSwitch.left; anchors.rightMargin: SimpleTheme.px(14); anchors.verticalCenter: parent.verticalCenter
                text: qsTr("Use TLS"); size: 24 }
        SToggle {
            id: tlsSwitch
            objectName: "ntripTls"
            anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(28); anchors.verticalCenter: parent.verticalCenter
            enabled: !!ls._tls
            checked: ls._tlsOn
            onToggled: if (ls._tls) ls._tls.rawValue = checked
        }
    }

    Repeater {
        delegate: infoRowComp
        model: [
            { icon: "map",   t: qsTr("Flight zone service · Altitude Angel"), s: qsTr("HTTPS · server certificate checked"), c: qsTr("Protected"), l: "ok" }
        ]
    }
}
