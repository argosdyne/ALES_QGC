/****************************************************************************
 * AQGC Simple UI — S06 menu drawer + S44 Advanced panel (Figma 36:34086, 2026-11-17)
 * Advanced mode (no PIN, kept over restarts) keeps the Simple screens and adds the Advanced panel. Every item opens a
 * Simple screen (S58–S90); the temporary "Classic alesQGC screens" item was removed on 2026-11-18 (step 8).
 ****************************************************************************/
import QtQuick 2.12
import QGroundControl 1.0
import "."

Item {
    id: drawer
    property var vs
    property bool opened: false
    property bool advancedOpen: false       // S44 panel next to the menu
    property bool profileOpen: false
    readonly property bool _adv: QGroundControl.corePlugin.advancedMode
    readonly property var  _profileNames: [qsTr("Inspection / Surveillance"), qsTr("Mapping"), qsTr("Tether"), qsTr("Cleaning")]
    // with Advanced mode on the S44 panel opens with the menu (Figma S06 / S44; it was closed on every close, bug #41525)
    function open()  { opened = true; advancedOpen = _adv }
    function close() { opened = false; advancedOpen = false; profileOpen = false }
    visible: opened
    // v1.2 (S06): on the fly screen the menu opens next to the navigation rail, under the status strip; only the map is
    // dimmed, so the rail (✕, flight actions) and the status strip stay usable. Other pages: full height at the left.
    readonly property bool besideRail: simpleRoot.page === "fly"
    readonly property real _x: besideRail ? SimpleTheme.px(SimpleTheme.railWidth) : 0
    readonly property real _y: besideRail ? SimpleTheme.px(SimpleTheme.topBarHeight) : 0

    Rectangle {
        x: drawer._x; y: drawer._y
        width: parent.width - x; height: parent.height - y
        color: SimpleTheme.dim
        MouseArea { anchors.fill: parent; onClicked: drawer.close() }
    }

    Rectangle {
        id: panel
        x: drawer._x; y: drawer._y
        width:  SimpleTheme.px(drawer.besideRail ? 560 : 620)
        height: parent.height - y
        border.width: drawer.besideRail ? 1 : 0; border.color: SimpleTheme.lineSoft
        color:  SimpleTheme.surfaceGlass
        MouseArea { anchors.fill: parent }

        Column {
            anchors.fill: parent
            anchors.margins: SimpleTheme.px(28)
            spacing: SimpleTheme.px(8)

            // Vehicle header
            Row {
                spacing: SimpleTheme.px(18)
                height: SimpleTheme.px(90)
                SIcon { name: "drone"; size: 56; color: vs.connected ? SimpleTheme.ok : SimpleTheme.textTertiary; anchors.verticalCenter: parent.verticalCenter }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    SText { text: vs.present ? (vs.vehicle.vehicleTypeString + " · " + vs.vehicle.id) : qsTr("No drone"); size: 32; bold: true }
                    SText { text: vs.connected ? qsTr("Connected") : vs.lost ? qsTr("Connection lost") : qsTr("Not connected"); size: 24; color: vs.connected ? SimpleTheme.ok : SimpleTheme.textSecondary }
                }
            }

            Repeater {
                model: [
                    { key: "fly",      icon: "map",      title: qsTr("Fly"),              sub: qsTr("Map, camera and flight controls"),           enabled: true },
                    { key: "plan",     icon: "plan",     title: qsTr("Plan a mission"),   sub: qsTr("Area mapping, waypoint flight"), enabled: true },
                    { key: "saved",    icon: "folder",   title: qsTr("Saved missions"),   sub: qsTr("Open, import, rename, delete"),  enabled: true },
                    { key: "maps",     icon: "download", title: qsTr("Offline maps"),     sub: qsTr("Download maps before you go"),            enabled: true },
                    { key: "settings", icon: "sliders",  title: qsTr("Settings"),         sub: qsTr("Safety, units, language"),                   enabled: true },
                    { key: "help",     icon: "help",     title: qsTr("Help & support"),   sub: qsTr("Versions, manual, contact"),                 enabled: true }
                ]
                Rectangle {
                    // v1.2 current place: green tint + border, green icon and title
                    readonly property bool _cur: (modelData.key === "fly" && simpleRoot.page === "fly") || (modelData.key === "plan" && simpleRoot.page === "plan")
                                                 || (modelData.key === "settings" && simpleRoot.page === "settings")
                    width: parent.width; height: SimpleTheme.px(96); radius: SimpleTheme.px(12)
                    color: _cur ? SimpleTheme.accentTint : "transparent"
                    border.width: _cur ? SimpleTheme.px(2) : 0; border.color: SimpleTheme.brandGreen
                    opacity: modelData.enabled ? 1 : 0.4
                    Row {
                        anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(20); anchors.verticalCenter: parent.verticalCenter
                        spacing: SimpleTheme.px(20)
                        SIcon { name: modelData.icon; size: 44; anchors.verticalCenter: parent.verticalCenter; color: parent.parent._cur ? SimpleTheme.brandGreen : SimpleTheme.textPrimary }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            SText { text: modelData.title; size: 30; medium: true; color: parent.parent.parent._cur ? SimpleTheme.brandGreen : SimpleTheme.textPrimary }
                            SText { text: modelData.sub; size: 22; color: SimpleTheme.textSecondary; width: panel.width - SimpleTheme.px(160); elide: Text.ElideRight }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: modelData.enabled
                        onClicked: {
                            drawer.close()
                            if (modelData.key === "fly")            simpleRoot.showFly()
                            else if (modelData.key === "plan")      simpleRoot.showPlan()
                            else if (modelData.key === "saved")     simpleRoot.showSaved()              // S24 saved missions
                            else if (modelData.key === "maps")      simpleRoot.showSettings("maps")     // S46 offline maps
                            else if (modelData.key === "settings")  simpleRoot.showSettings("general")
                            else if (modelData.key === "help")      simpleRoot.showSettings("about")
                        }
                    }
                }
            }

            Rectangle { width: parent.width; height: 1; color: SimpleTheme.line }

            // Advanced mode (no PIN, Figma S06 / S44): the switch turns it on and opens the Advanced panel
            Rectangle {
                objectName: "advancedRow"
                width: parent.width; height: SimpleTheme.px(96); radius: SimpleTheme.px(12)
                color: drawer._adv ? SimpleTheme.accentTint : SimpleTheme.surfaceRaised
                border.width: drawer._adv ? SimpleTheme.px(2) : 0; border.color: SimpleTheme.brandGreen
                MouseArea {
                    anchors.fill: parent
                    onClicked: { QGroundControl.corePlugin.advancedMode = true; drawer.advancedOpen = true }
                }
                Row {
                    anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(20); anchors.verticalCenter: parent.verticalCenter
                    spacing: SimpleTheme.px(20)
                    SIcon { name: "layers"; size: 44; anchors.verticalCenter: parent.verticalCenter }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        SText { text: qsTr("Advanced mode"); size: 30; medium: true }
                        SText { text: drawer._adv ? qsTr("On · tools for setup and service") : qsTr("Setup, parameters, tools")
                                size: 22; color: SimpleTheme.textSecondary; width: SimpleTheme.px(340); elide: Text.ElideRight }
                    }
                }
                SToggle {
                    id: advToggle
                    objectName: "advancedToggle"
                    anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(20); anchors.verticalCenter: parent.verticalCenter
                    checked: drawer._adv
                    onToggled: {
                        QGroundControl.corePlugin.advancedMode = checked
                        drawer.advancedOpen = checked
                    }
                }
            }
        }
        SText {
            anchors.left: parent.left; anchors.bottom: parent.bottom; anchors.margins: SimpleTheme.px(28)
            text: "alesQGC " + QGroundControl.qgcVersion + "  ·  ARGOSDYNE"
            size: 22; color: SimpleTheme.textTertiary
        }
    }

    //------------------------------------------------------------------ S44 Advanced panel
    SPanel {
        id: advPanel
        objectName: "advancedPanel"
        visible: drawer.advancedOpen && drawer._adv
        // ✕ hides the panel, the menu stays (Figma S44, bug #41561)
        onCloseRequested: drawer.advancedOpen = false
        x: panel.x + panel.width + SimpleTheme.px(28)
        y: panel.y + SimpleTheme.px(26)
        width: SimpleTheme.px(634)
        // SPanel's body already has the padding (24 top / bottom, 28 left / right): the column sits at 0, 0 of the body.
        // It had its own 24 / 24 on top, so the last button touched the bottom edge and the rows ran past the right edge.
        height: advCol.height + SimpleTheme.px(48)

        Column {
            id: advCol
            width: parent.width
            spacing: SimpleTheme.px(12)

            Row {
                spacing: SimpleTheme.px(16)
                SIcon { name: "layers"; size: 44; color: SimpleTheme.ok; anchors.verticalCenter: parent.verticalCenter }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    SText { text: qsTr("Advanced"); size: 34; bold: true }
                    SText { text: qsTr("Setup, service and expert tools"); size: 22; color: SimpleTheme.textSecondary }
                }
            }
            Repeater {
                model: [
                    { key: "setup",      icon: "drone",   t: qsTr("Vehicle setup"),  s: qsTr("Frame, sensors, radio, flight modes, power"), warn: false },
                    { key: "parameters", icon: "sliders", t: qsTr("Parameters"),     s: qsTr("All flight controller parameters"), warn: true },
                    { key: "analyze",    icon: "folder",  t: qsTr("Analyze tools"),  s: qsTr("Log download, vibration, developer tools"), warn: false },
                    { key: "settings",   icon: "sliders", t: qsTr("More settings"),  s: qsTr("Fly screen, video, plan, data & logs, devices"), warn: false },
                    { key: "profile",    icon: "grid",    t: qsTr("Product profile"), warn: false,
                      s: qsTr("%1 · change").arg(drawer._profileNames[Math.max(0, Math.min(3, Number(QGroundControl.corePlugin.settings.simpleProductProfile.rawValue)))]) }
                ]
                Rectangle {
                    objectName: "adv_" + modelData.key
                    width: advCol.width; height: Math.max(SimpleTheme.px(100), advText.height + SimpleTheme.px(24)); radius: SimpleTheme.px(16)
                    color: advMouse.pressed ? Qt.darker(SimpleTheme.surfaceRaised, 1.25) : SimpleTheme.surfaceRaised
                    MouseArea {
                        id: advMouse
                        anchors.fill: parent
                        onClicked: {
                            if (modelData.key === "profile") { drawer.profileOpen = !drawer.profileOpen; return }
                            drawer.close()
                            if (modelData.key === "analyze")    { simpleRoot.showAnalyze(); return }      // S61–S63
                            if (modelData.key === "parameters") { simpleRoot.showParameters(); return }   // S60
                            if (modelData.key === "setup")      { simpleRoot.showVehicleSetup(); return }   // S58
                            if (modelData.key === "settings")   { simpleRoot.showSettings("flyscreen"); return } // S64 ADVANCED MODE categories
                        }
                    }
                    SIcon { id: advIcon; name: modelData.icon; size: 40; anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(22); anchors.verticalCenter: parent.verticalCenter }
                    Column {
                        id: advText
                        anchors.left: advIcon.right; anchors.leftMargin: SimpleTheme.px(20)
                        anchors.right: advChev.left; anchors.rightMargin: SimpleTheme.px(12)
                        anchors.verticalCenter: parent.verticalCenter
                        SText { width: parent.width; text: modelData.t; size: 30; medium: true }
                        SText { width: parent.width; text: modelData.s; size: 22; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                                color: modelData.warn ? SimpleTheme.warn : SimpleTheme.textSecondary }
                    }
                    SIcon { id: advChev; name: "chevron"; size: 36; opacity: 0.7
                            anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(18); anchors.verticalCenter: parent.verticalCenter
                            rotation: modelData.key === "profile" && drawer.profileOpen ? 90 : 0 }
                }
            }
            // Product profile choice (on the ground; Tether = S11 fly screen)
            Flow {
                visible: drawer.profileOpen
                width: advCol.width
                spacing: SimpleTheme.px(10)
                Repeater {
                    model: drawer._profileNames
                    SButton {
                        designHeight: 72; textSize: 24
                        kind: Number(QGroundControl.corePlugin.settings.simpleProductProfile.rawValue) === index ? "selected" : "secondary"
                        text: modelData
                        enabled_: !drawer.vs.armed
                        onClicked: QGroundControl.corePlugin.settings.simpleProductProfile.rawValue = index
                    }
                }
            }
            SButton {
                objectName: "returnToSimple"
                width: advCol.width
                text: qsTr("Return to Simple")
                onClicked: { QGroundControl.corePlugin.advancedMode = false; drawer.advancedOpen = false }
            }
        }
    }
}
