/****************************************************************************
 * AQGC Simple UI — S78 Fly › More actions (Advanced mode, Figma 129:39962, 2026-11-17).
 * Arm motors (on the ground only, no take-off: service / tests), Emergency stop (hold 3 s, motors off at once — the
 * drone falls; S120 Deploy parachute under it when the drone has one), Change speed, Set home here, Messages (raw
 * flight controller text). Every action goes through the
 * classic GuidedActionsController (executeAction), as in the classic fly view.
 * S96 (Figma 169:45516, 2026-11-18): Custom actions from the file set in Settings › Fly screen (CustomActionManager,
 * same as the classic action list); each button asks once, then CustomAction.sendTo(vehicle).
 ****************************************************************************/
import QtQuick 2.12
import QtPositioning 5.12
import QGroundControl 1.0
import QGroundControl.Controllers 1.0
import "."

SPanel {
    id: more
    property var vs
    property var guided: null
    property var homeCheck: null        // function(coordinate) -> [{ text, action }]: the S35 home checks (zones, fence)
    property var homeBlock: []          // reasons shown after a refused "Set home"
    signal parachuteDeployed()
    readonly property var _veh: vs ? vs.vehicle : null
    title: qsTr("More actions")
    width: SimpleTheme.px(600)                          // Figma v1.2 S78 panel: 600 wide
    property real maxHeight: SimpleTheme.px(880)       // the fly screen keeps it between the mission card and the HUD
    height: Math.min(maxHeight, SimpleTheme.px(880), col.height + SimpleTheme.px(130))
    // the panel is never shorter than this: the emergency stop row and the parachute card under it stay in view when it
    // opens (title and margins 130; PR #349 review: a fixed 420 px hid them with the parachute card on)
    readonly property real minHeight: Math.max(estopRow.y + estopRow.height, chuteCard.y + chuteCard.height) + SimpleTheme.px(130)
    property string open: ""            // "" | arm | speed | home | custom | messages
    property int    customAsk: -1       // custom action waiting for "Send"
    property real   speed: 5
    // opens at the top: it kept the scroll of the last visit (bug #41540)
    onVisibleChanged: { open = ""; customAsk = -1; estopAttempted = false; if (visible) moreFlick.contentY = 0 }
    property bool estopAttempted: false     // round 10 backlog #0: the drone's answer is shown under the row

    CustomActionManager { id: customManager }
    readonly property bool hasCustom: !!QGroundControl.settingsManager.flyViewSettings.enableCustomActions.rawValue && customManager.hasActions

    function act(code, data, value) { if (guided) guided.executeAction(code, data === undefined ? null : data, value === undefined ? 0 : value, false) }

    Flickable {
        id: moreFlick
        anchors.fill: parent
        clip: true
        contentHeight: col.height
        Column {
            id: col
            width: parent.width
            spacing: SimpleTheme.px(8)

            // v1.2 S78 (bug #41540 follow-up, user 2026-12-09 "colours and shape as Figma"): rows with icon, title,
            // one line and a chevron; a tap opens the row's controls under it. Arm / emergency stop are hold rows.
            // Arm motors (ground only): hold 1.5 s
            SActionRow {
                width: col.width
                icon: "power"; title: qsTr("Arm motors"); subtitle: qsTr("On the ground only · motors spin at idle")
                accent: SimpleTheme.warn; holdMs: 1500
                enabled_: !!more._veh && !more._veh.armed && !!more.guided && more.guided.showArm
                onActivated: more.act(more.guided.actionArm)
            }
            // Emergency stop: hold the row 3 s
            SActionRow {
                id: estopRow
                objectName: "emergencyStop"
                width: col.width
                iconSquare: true; title: qsTr("Emergency stop"); titleColor: SimpleTheme.textDanger
                subtitle: qsTr("Motors go off at once — the drone falls")
                accent: SimpleTheme.danger; holdMs: 3000; holdText: qsTr("Hold 3 s")
                enabled_: !!more._veh && more._veh.armed && !(more.vs && more.vs.lost)     // round 8 #5
                          && !(more.estopAttempted && more.vs.estopState === 1)                // waiting for the drone
                onActivated: { more.estopAttempted = true; more.act(more.guided.actionEmergencyStop) }
            }
            SText {
                objectName: "emergencyStopStatus"
                visible: more.estopAttempted && !!more.vs && more.vs.estopState !== 0
                x: SimpleTheme.px(20); width: col.width - SimpleTheme.px(40); wrapMode: Text.WordWrap; size: 22; medium: true
                color: !more.vs ? SimpleTheme.textSecondary : more.vs.estopState === 2 ? SimpleTheme.textSecondary
                     : more.vs.estopState === 1 ? SimpleTheme.warn : SimpleTheme.textDanger
                text: more.vs ? more.vs.estopText(more.vs.estopState) : ""
            }
            // S120 (round 6 #9): parachute, for a drone with CHUTE_ENABLED (card when on, one line when off). Under the
            // emergency stop row, so that row stays at the top with the parachute card on (PR #349 review)
            SParachuteCard {
                id: chuteCard
                width: col.width; height: implicitHeight
                vehicle: more._veh
                canDeploy: !!more.vs && !!more._veh && more._veh.armed && more.vs.flying && !more.vs.lost
                onDeployed: more.parachuteDeployed()
            }
            // Change speed
            SActionRow {
                id: speedRow
                readonly property bool can: !!more.guided && more.guided.showChangeSpeed
                readonly property real maxSpeed: more._veh && more._veh.haveMRSpeedLimits ? more._veh.maximumHorizontalSpeedMultirotor() : 15
                width: col.width
                icon: "speed"; title: qsTr("Change speed")
                subtitle: can ? qsTr("Horizontal speed for this flight") : qsTr("In flight, not during a mission")
                enabled_: can
                expanded: more.open === "speed" && can
                onClicked: more.open = more.open === "speed" ? "" : "speed"
                Row {
                    spacing: SimpleTheme.px(14)
                    SStepper { value: Math.min(more.speed, speedRow.maxSpeed); from: 0.5; to: speedRow.maxSpeed; step: 0.5; decimals: 1; unit: "m/s"; onEdited: more.speed = value }
                    SButton { kind: "primary"; designHeight: 76; text: qsTr("Apply")
                              onClicked: more.act(more.guided.actionChangeSpeed, null, QGroundControl.unitsConversion.metersSecondToAppSettingsSpeedUnits(Math.min(more.speed, speedRow.maxSpeed))) }
                }
            }
            // Set home here: the row opens the confirm step
            SActionRow {
                id: homeRow
                readonly property bool can: !!more.guided && more.guided.showSetHome && !!more._veh && more._veh.coordinate.isValid
                width: col.width
                icon: "home"; title: qsTr("Set home here"); subtitle: qsTr("Return home goes to the drone's position now")
                enabled_: can
                expanded: more.open === "home" && can
                onClicked: { more.homeBlock = []; more.open = more.open === "home" ? "" : "home" }
                Repeater {
                    model: more.homeBlock
                    SText { objectName: "moreHomeReason"; width: homeRow.width - SimpleTheme.px(40); wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textDanger
                            text: modelData.text + (modelData.action ? " " + modelData.action : "") }
                }
                Row {
                    spacing: SimpleTheme.px(12)
                    SButton { objectName: "moreSetHome"; designHeight: 72; textSize: 24; kind: "primary"; text: qsTr("Set home")
                              enabled_: homeRow.can
                              onClicked: {
                                  if (!enabled_) return
                                  // the S35 checks at the drone's position now (prohibited / no-entry zone, fence);
                                  // the altitude fence is checked by the core with the ground height
                                  var c = more._veh.coordinate
                                  var here = QtPositioning.coordinate(c.latitude, c.longitude, c.altitude)
                                  var block = more.homeCheck ? more.homeCheck(here) : []
                                  more.homeBlock = block
                                  if (block.length > 0) return
                                  more.act(more.guided.actionSetHome, here); more.open = ""
                              } }
                    SButton { designHeight: 72; textSize: 24; text: qsTr("Cancel"); onClicked: { more.homeBlock = []; more.open = "" } }
                }
            }
            // Custom actions (S96)
            SActionRow {
                visible: more.hasCustom
                width: col.width
                icon: "sliders"; title: qsTr("Custom actions")
                subtitle: qsTr("From the actions file · %n button(s)", "", customManager.actions.count)
                expanded: more.open === "custom"
                onClicked: { more.customAsk = -1; more.open = more.open === "custom" ? "" : "custom" }
                Flow {
                    width: parent.width
                    spacing: SimpleTheme.px(12)
                    Repeater {
                        model: customManager.actions
                        SButton {
                            designHeight: 64; textSize: 22
                            text: object.label
                            enabled_: !!more._veh
                            kind: more.customAsk === index ? "selected" : "secondary"
                            onClicked: if (enabled_) more.customAsk = index
                        }
                    }
                }
                Rectangle {
                    visible: more.customAsk >= 0
                    width: parent.width; height: askCol.height + SimpleTheme.px(24); radius: SimpleTheme.px(12)
                    color: SimpleTheme.tint(SimpleTheme.warn)
                    Column {
                        id: askCol
                        x: SimpleTheme.px(16); y: SimpleTheme.px(12); width: parent.width - SimpleTheme.px(32)
                        spacing: SimpleTheme.px(10)
                        SText { width: parent.width; wrapMode: Text.WordWrap; size: 22; medium: true
                                text: more.customAsk >= 0 && more.customAsk < customManager.actions.count
                                      ? qsTr("Send “%1” to the drone now?").arg(customManager.actions.get(more.customAsk).label) : "" }
                        Row {
                            spacing: SimpleTheme.px(12)
                            SButton { designHeight: 60; textSize: 22; text: qsTr("Cancel"); onClicked: more.customAsk = -1 }
                            SButton { designHeight: 60; textSize: 22; kind: "primary"; text: qsTr("Send"); enabled_: !!more._veh
                                      onClicked: {
                                          if (!enabled_ || more.customAsk < 0) return
                                          customManager.actions.get(more.customAsk).sendTo(more._veh)
                                          more.customAsk = -1
                                      } }
                        }
                    }
                }
            }
            // Messages (raw)
            SActionRow {
                width: col.width
                icon: "bell"; title: qsTr("Messages (raw)"); subtitle: qsTr("Flight controller messages as sent")
                expanded: more.open === "messages"
                onClicked: more.open = more.open === "messages" ? "" : "messages"
                Rectangle {
                    width: parent.width; height: SimpleTheme.px(360); radius: SimpleTheme.px(12); color: SimpleTheme.bgBase
                    Flickable {
                        anchors.fill: parent; anchors.margins: SimpleTheme.px(12)
                        clip: true; contentHeight: rawText.height
                        Text {
                            id: rawText
                            width: parent.width
                            textFormat: Text.RichText
                            wrapMode: Text.WrapAnywhere
                            color: SimpleTheme.textSecondary
                            font.family: "Roboto Mono"; font.pixelSize: SimpleTheme.fs(18)
                            text: more._veh ? more._veh.formattedMessages : ""
                        }
                    }
                }
            }
        }
    }
}
