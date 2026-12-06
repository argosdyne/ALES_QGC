/****************************************************************************
 * AQGC Simple UI — v1.2 status strip (Figma v1.2 S04 384:28019, 96 px):
 * logo · drone name + link · flight state · Back · flight mode │ battery · GPS · link · Remote ID │ Payloads · Messages
 * The status values have no chip background (v1.2): the icon carries the status colour, hairlines separate them.
 ****************************************************************************/
import QtQuick 2.12
import QGroundControl 1.0
import "."

Rectangle {
    id: bar
    property var vs
    property bool canGoBack:    false   // something to go back from (an open panel, the video as main view)
    property int  payloadCount: 0
    property bool payloadsOpen: false
    property bool modeOpen:     false   // S28 sheet open: the mode button is the selected place (tint + border)
    signal menuClicked()                // kept for callers; the menu button is in the navigation rail now
    signal statusClicked()
    signal backClicked()
    signal modeClicked()
    signal chipClicked(string which)
    signal payloadsClicked()
    signal messagesClicked()

    height: SimpleTheme.px(SimpleTheme.topBarHeight)
    color:  SimpleTheme.surfaceGlass

    readonly property var    _veh: vs.vehicle
    readonly property string _statusText: {
        switch (vs.state) {
        case "disconnected":    return qsTr("Not connected")
        case "lost":            return qsTr("Signal lost")
        case "returning":       return vs.landing ? qsTr("Landing") : qsTr("Returning home")
        case "flying":          return vs.paused ? qsTr("Paused · hovering") : vs.missionActive ? qsTr("Flying · mission") : vs.tethered ? qsTr("Flying · tethered") : qsTr("Flying")
        default:                return vs.readyToTakeOff ? qsTr("Ready to fly") : vs.takeoffBlockers > 1 ? qsTr("%1 items to fix").arg(vs.takeoffBlockers) : qsTr("1 item to fix")
        }
    }
    // v1.2: the state is coloured text with a dot on a raised block (no filled pill)
    readonly property color _statusColor: {
        switch (vs.state) {
        case "disconnected":    return SimpleTheme.textTertiary
        case "lost":            return SimpleTheme.textDanger
        case "returning":       return SimpleTheme.warn
        case "flying":          return vs.paused ? SimpleTheme.warn : SimpleTheme.info
        default:                return vs.readyToTakeOff ? SimpleTheme.brandGreen : SimpleTheme.warn
        }
    }
    // Drone name: company drones run ArduCopter with the company reference (SimpleReference); others show their type
    // _veh is checked itself: while the vehicle goes away vs.present can still be true for one evaluation (TypeError seen 2026-12-04)
    readonly property string _droneName: !vs.present || !_veh ? qsTr("No drone")
                                       : _veh.apmFirmware && _veh.multiRotor ? SimpleReference.product
                                       : _veh.vehicleTypeString
    readonly property string _linkLine: !vs.present || !_veh ? qsTr("Not connected")
                                      : vs.lost ? qsTr("Connection lost")
                                      : _veh.vehicleLinkManager.primaryLinkName !== "" ? qsTr("Connected · %1").arg(_veh.vehicleLinkManager.primaryLinkName)
                                      : qsTr("Connected")

    function _levelColor(level) {
        return level === "danger" ? SimpleTheme.danger : level === "warn" ? SimpleTheme.warn : level === "off" ? SimpleTheme.textTertiary : SimpleTheme.ok
    }

    MouseArea { anchors.fill: parent }   // do not pass clicks to the map

    Row {
        anchors.left: parent.left
        anchors.leftMargin: SimpleTheme.px(16)
        anchors.verticalCenter: parent.verticalCenter
        spacing: SimpleTheme.px(16)

        Image {
            anchors.verticalCenter: parent.verticalCenter
            width: SimpleTheme.px(60); height: width
            sourceSize.width: width; sourceSize.height: height
            source: "qrc:/simple/logo.png"
            fillMode: Image.PreserveAspectFit; mipmap: true
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, SimpleTheme.px(240))
            SText { text: bar._droneName; size: 28; bold: true; width: Math.min(implicitWidth, SimpleTheme.px(240)); elide: Text.ElideRight }
            SText { text: bar._linkLine; size: 18; width: Math.min(implicitWidth, SimpleTheme.px(240)); elide: Text.ElideRight
                    color: vs.connected ? SimpleTheme.brandGreen : vs.lost ? SimpleTheme.textDanger : SimpleTheme.textSecondary }
        }
        // flight state (tap on the ground = pre-flight check)
        Rectangle {
            objectName: "flightState"
            anchors.verticalCenter: parent.verticalCenter
            height: SimpleTheme.px(74)
            width:  statusRow.implicitWidth + SimpleTheme.px(40)
            radius: SimpleTheme.px(8)
            color:  SimpleTheme.surfaceRaised
            Row {
                id: statusRow
                anchors.centerIn: parent
                spacing: SimpleTheme.px(10)
                Rectangle { width: SimpleTheme.px(14); height: width; radius: width / 2; color: bar._statusColor; anchors.verticalCenter: parent.verticalCenter }
                SText { text: bar._statusText; size: 28; bold: true; color: bar._statusColor }
            }
            MouseArea { anchors.fill: parent; onClicked: bar.statusClicked() }
        }
        // Back (v1.2): closes what is open on top of the fly screen; dimmed when there is nothing to go back from
        Rectangle {
            objectName: "backButton"
            anchors.verticalCenter: parent.verticalCenter
            height: SimpleTheme.px(74)
            width:  backRow.implicitWidth + SimpleTheme.px(40)
            radius: SimpleTheme.px(8)
            color:  SimpleTheme.surfaceRaised
            opacity: bar.canGoBack ? 1 : 0.4
            Row {
                id: backRow
                anchors.centerIn: parent
                spacing: SimpleTheme.px(8)
                SIcon { name: "back"; size: 32; anchors.verticalCenter: parent.verticalCenter }
                SText { text: qsTr("Back"); size: 26; bold: true }
            }
            MouseArea { anchors.fill: parent; enabled: bar.canGoBack; onClicked: bar.backClicked() }
        }
        // flight mode (+ S78 Advanced badge)
        Rectangle {
            visible: vs.present
            anchors.verticalCenter: parent.verticalCenter
            height: SimpleTheme.px(74)
            width:  modeRow.implicitWidth + SimpleTheme.px(36)
            radius: SimpleTheme.px(8)
            color:  bar.modeOpen ? SimpleTheme.accentTint : SimpleTheme.surfaceRaised
            border.width: bar.modeOpen ? SimpleTheme.px(2) : 0; border.color: SimpleTheme.brandGreen
            Row {
                id: modeRow
                anchors.centerIn: parent
                spacing: SimpleTheme.px(12)
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    SText { text: qsTr("FLIGHT MODE"); size: 18; color: SimpleTheme.textTertiary }
                    SText { text: vs.mode; size: 26; bold: true }
                }
                Rectangle {
                    visible: QGroundControl.corePlugin.advancedMode
                    anchors.verticalCenter: parent.verticalCenter
                    width: advBadge.width + SimpleTheme.px(20); height: SimpleTheme.px(34); radius: height / 2
                    color: SimpleTheme.accentTint; border.width: SimpleTheme.px(2); border.color: SimpleTheme.brandGreen
                    SText { id: advBadge; anchors.centerIn: parent; text: qsTr("Advanced"); size: 18; bold: true }
                }
                SIcon { name: "chevron"; size: 28; color: SimpleTheme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
            }
            MouseArea { anchors.fill: parent; onClicked: bar.modeClicked() }
        }
    }

    Row {
        anchors.right: parent.right
        anchors.rightMargin: SimpleTheme.px(16)
        anchors.verticalCenter: parent.verticalCenter
        spacing: SimpleTheme.px(16)

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: SimpleTheme.px(24)
            Repeater {
                // S11: in the tether profile the battery item shows the ground power (the drone battery is the backup)
                model: [
                    { key: "battery", icon: vs.tethered ? "tether" : "battery", level: vs.tethered ? vs.tetherLevel : vs.batteryLevel,
                      value: vs.tethered ? vs.tetherText : isNaN(vs.batteryPct) ? "—" : Math.round(vs.batteryPct) + "%",
                      label: vs.tethered ? qsTr("Ground unit") : vs.batteryTime !== "" ? "≈ " + vs.batteryTime : qsTr("Battery") },
                    { key: "gps", icon: "gps", level: vs.gpsLevel, value: vs.present ? String(vs.gpsCount) : "—",
                      label: vs.present ? vs.gpsQuality : qsTr("GPS") },
                    { key: "link", icon: "signal", level: vs.linkLevel, value: vs.linkText, label: qsTr("Link") },
                    { key: "rid", icon: "rid", level: vs.ridLevel,
                      value: !vs.ridAvailable ? qsTr("Off") : vs.ridGood ? qsTr("On") : qsTr("Check"), label: qsTr("Remote ID") },
                    // S121 (classic FENCE ON / OFF)
                    { key: "fence", icon: "fence", level: vs.fenceLevel, value: vs.fenceText, label: qsTr("Fence") }
                ]
                Item {
                    objectName: "status_" + modelData.key
                    anchors.verticalCenter: parent.verticalCenter
                    width: itemRow.implicitWidth + (index > 0 ? SimpleTheme.px(26) : 0)
                    height: SimpleTheme.px(80)
                    // hairline before every item but the first
                    Rectangle { visible: index > 0; x: 0; anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(1, SimpleTheme.px(2)); height: SimpleTheme.px(46); color: SimpleTheme.textPrimary; opacity: 0.85 }
                    Row {
                        id: itemRow
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        spacing: SimpleTheme.px(10)
                        SIcon { name: modelData.icon; size: 34; color: bar._levelColor(modelData.level); anchors.verticalCenter: parent.verticalCenter }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            SText { text: modelData.value; size: 28; bold: true
                                    color: modelData.level === "danger" ? SimpleTheme.textDanger : modelData.level === "warn" ? SimpleTheme.warn : SimpleTheme.textPrimary }
                            SText { text: modelData.label; size: 18; color: SimpleTheme.textTertiary }
                        }
                    }
                    // S66: a paired fleet (key set) and this drone link not protected
                    Rectangle {
                        readonly property var _sec: QGroundControl.corePlugin.linkSecurity
                        visible: modelData.key === "link" && vs.present && !!_sec && _sec.hasKey && _sec.activeState !== 2
                        width: SimpleTheme.px(14); height: width; radius: width / 2; color: SimpleTheme.warn
                        anchors.right: parent.right; anchors.top: parent.top; anchors.topMargin: SimpleTheme.px(8)
                    }
                    MouseArea { anchors.fill: parent; onClicked: bar.chipClicked(modelData.key) }
                }
            }
        }
        // S10 Payloads (dimmed when nothing is connected)
        Rectangle {
            objectName: "payloadsButton"
            visible: vs.present
            anchors.verticalCenter: parent.verticalCenter
            width: SimpleTheme.px(82); height: width; radius: SimpleTheme.px(12)
            color: bar.payloadsOpen ? SimpleTheme.accentTint : SimpleTheme.surfaceRaised
            border.width: bar.payloadsOpen ? SimpleTheme.px(2) : 0; border.color: SimpleTheme.brandGreen
            opacity: bar.payloadCount > 0 ? 1 : 0.4
            SIcon { anchors.centerIn: parent; name: "payload"; size: 56; color: bar.payloadsOpen ? SimpleTheme.brandGreen : SimpleTheme.textPrimary }
            MouseArea { anchors.fill: parent; enabled: bar.payloadCount > 0; onClicked: bar.payloadsClicked() }
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: SimpleTheme.px(82); height: width; radius: SimpleTheme.px(12)
            color: SimpleTheme.surfaceRaised
            SIcon { anchors.centerIn: parent; name: "bell"; size: 36 }
            Rectangle {
                visible: !!bar._veh && bar._veh.newMessageCount > 0
                anchors.right: parent.right; anchors.top: parent.top; anchors.margins: SimpleTheme.px(4)
                width: Math.max(SimpleTheme.px(28), badgeText.implicitWidth + SimpleTheme.px(12)); height: SimpleTheme.px(28); radius: height / 2
                readonly property bool _err: !!bar._veh && bar._veh.messageTypeError
                color: SimpleTheme.tint(_err ? SimpleTheme.danger : SimpleTheme.warn)
                SText { id: badgeText; anchors.centerIn: parent; text: bar._veh ? bar._veh.newMessageCount : ""; size: 18; bold: true
                        color: parent._err ? SimpleTheme.textDanger : SimpleTheme.warn }
            }
            MouseArea { anchors.fill: parent; onClicked: bar.messagesClicked() }
        }
    }
}
