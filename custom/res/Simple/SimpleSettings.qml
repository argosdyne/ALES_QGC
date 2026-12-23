/****************************************************************************
 * AQGC Simple UI — Settings (S09 Safety, S45 General, S48 About; other categories in the next version)
 ****************************************************************************/
import QtQuick 2.12
import QtQuick.Controls 2.4
import QGroundControl 1.0
import QGroundControl.FactSystem 1.0
import QGroundControl.Controls 1.0
import "."

Rectangle {
    id: page
    property var    vs
    property string category: "general"
    // a new category starts at its top (it kept the previous scroll: Payloads opened scrolled down, SITL test 2026-11-20)
    onCategoryChanged: content.contentY = 0
    readonly property bool _adv: QGroundControl.corePlugin.advancedMode
    on_AdvChanged: if (!_adv && ["flyscreen", "video", "plan", "datalogs", "devices", "gamepad"].indexOf(category) >= 0) category = "general"
    property bool   mapDownload: false     // S46 › Download new area (full screen)
    property bool   myZones:     false     // S32 › My flight zones (full screen)
    color: SimpleTheme.bgBase

    MouseArea { anchors.fill: parent }

    readonly property var _app:     QGroundControl.settingsManager.appSettings
    readonly property var _units:   QGroundControl.settingsManager.unitsSettings
    readonly property var _flyView: QGroundControl.settingsManager.flyViewSettings
    readonly property var _custom:  QGroundControl.corePlugin.settings

    // Header
    Rectangle {
        id: header
        width: parent.width; height: SimpleTheme.px(104)
        color: SimpleTheme.surfaceGlass
        Row {
            anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(16); anchors.verticalCenter: parent.verticalCenter
            spacing: SimpleTheme.px(20)
            SButton { designHeight: 80; icon: "back"; text: qsTr("Back"); textSize: 26; onClicked: simpleRoot.showFly() }
            SText { text: qsTr("Settings"); size: 34; bold: true; anchors.verticalCenter: parent.verticalCenter }
        }
    }

    // Categories
    Rectangle {
        id: cats
        anchors.top: header.bottom; anchors.bottom: parent.bottom
        width: SimpleTheme.px(520)
        color: SimpleTheme.surfaceGlass
        // scrolls when the rows are taller than the column (Advanced mode on a 16:9 screen: Devices was cut off, bug #36952)
        Flickable {
            id: catsFlick
            anchors.fill: parent
            anchors.margins: SimpleTheme.px(20)
            contentHeight: catsCol.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollIndicator.vertical: ScrollIndicator { }
            Column {
                id: catsCol
                width: catsFlick.width
                // Advanced mode: 12 rows fit a 1080 px screen as in Figma S94 (66 px rows, 8 px spacing, caption 44 px,
                // no divider; bug #41542)
                spacing: SimpleTheme.px(8)
                Repeater {
                    model: [
                        { key: "general",    icon: "sliders", title: qsTr("General") },
                        { key: "safety",     icon: "home",    title: qsTr("Safety") },
                        { key: "maps",       icon: "map",     title: qsTr("Map & flight zones") },
                        { key: "connection", icon: "link",    title: qsTr("Connection") },
                        { key: "payloads",   icon: "grid",    title: qsTr("Payloads") },
                        { key: "rid",        icon: "rid",     title: qsTr("Remote ID") },
                        { key: "about",      icon: "help",    title: qsTr("About & support") }
                    ]
                    Rectangle {
                        width: parent.width; height: SimpleTheme.px(page._adv ? 66 : 88); radius: SimpleTheme.px(16)
                        readonly property bool _cur: (page.category === modelData.key || (modelData.key === "about" && (page.category === "licenses" || page.category === "privacy")) || (modelData.key === "connection" && page.category === "linksec"))   // v1.2: current place = tint + green text
                        color: _cur ? SimpleTheme.accentTint : "transparent"
                        Row {
                            anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(20); anchors.verticalCenter: parent.verticalCenter
                            spacing: SimpleTheme.px(18)
                            SIcon { name: modelData.icon; color: parent.parent._cur ? SimpleTheme.brandGreen : SimpleTheme.textPrimary; size: 40; anchors.verticalCenter: parent.verticalCenter }
                            SText { text: modelData.title; size: 30; medium: true; color: parent.parent._cur ? SimpleTheme.brandGreen : SimpleTheme.textPrimary; anchors.verticalCenter: parent.verticalCenter }
                        }
                        MouseArea { anchors.fill: parent; onClicked: page.category = modelData.key }
                    }
                }
                Rectangle { visible: !page._adv; width: parent.width; height: 1; color: SimpleTheme.line }
                Rectangle {
                    visible: !QGroundControl.corePlugin.advancedMode
                    width: parent.width; height: SimpleTheme.px(88); radius: SimpleTheme.px(16); color: "transparent"
                    Row {
                        anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(20); anchors.verticalCenter: parent.verticalCenter
                        spacing: SimpleTheme.px(18)
                        SIcon { name: "lock"; size: 40; color: SimpleTheme.textTertiary; anchors.verticalCenter: parent.verticalCenter }
                        SText { text: qsTr("Advanced"); size: 30; medium: true; color: SimpleTheme.textTertiary; anchors.verticalCenter: parent.verticalCenter }
                    }
                    MouseArea { anchors.fill: parent; onClicked: simpleRoot.requestAdvanced("advanced") }
                }
                // Advanced mode: five more categories in the same frame (Figma S64 / S69, option A)
                Row {
                    visible: QGroundControl.corePlugin.advancedMode
                    x: SimpleTheme.px(20); height: SimpleTheme.px(44); spacing: SimpleTheme.px(12)
                    SIcon { name: "layers"; size: 28; color: SimpleTheme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                    SText { text: qsTr("ADVANCED MODE"); size: 20; medium: true; color: SimpleTheme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                }
                Repeater {
                    model: QGroundControl.corePlugin.advancedMode ? [
                        { key: "flyscreen", icon: "drone",    title: qsTr("Fly screen") },
                        { key: "video",     icon: "video",    title: qsTr("Video") },
                        { key: "plan",      icon: "plan",     title: qsTr("Plan") },
                        { key: "datalogs",  icon: "folder",   title: qsTr("Data & logs") },
                        { key: "devices",   icon: "gps",      title: qsTr("Devices") }
                    ] : []
                    Rectangle {
                        width: parent.width; height: SimpleTheme.px(66); radius: SimpleTheme.px(16)
                        readonly property bool _cur: page.category === modelData.key || (modelData.key === "devices" && page.category === "gamepad")   // v1.2: current place = tint + green text
                        color: _cur ? SimpleTheme.accentTint : "transparent"
                        Row {
                            anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(20); anchors.verticalCenter: parent.verticalCenter
                            spacing: SimpleTheme.px(18)
                            SIcon { name: modelData.icon; color: parent.parent._cur ? SimpleTheme.brandGreen : SimpleTheme.textPrimary; size: 36; anchors.verticalCenter: parent.verticalCenter }
                            SText { text: modelData.title; size: 28; medium: true; color: parent.parent._cur ? SimpleTheme.brandGreen : SimpleTheme.textPrimary; anchors.verticalCenter: parent.verticalCenter }
                        }
                        MouseArea { anchors.fill: parent; onClicked: page.category = modelData.key }
                    }
                }
            }
        }
        // More rows below (smaller screens, large text): fade + arrow at the bottom (bug #41542: no scroll hint)
        Rectangle {
            visible: catsFlick.contentHeight > catsFlick.height && !catsFlick.atYEnd
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            height: SimpleTheme.px(72)
            gradient: Gradient {
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 1.0; color: SimpleTheme.surfaceGlass }
            }
            SIcon { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(6)
                    name: "chevron"; rotation: 90; size: 32; color: SimpleTheme.textSecondary }
        }
    }

    // Content
    Flickable {
        id: content
        anchors.left: cats.right; anchors.leftMargin: SimpleTheme.px(60)
        anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(40)
        anchors.top: header.bottom; anchors.topMargin: SimpleTheme.px(40)
        anchors.bottom: parent.bottom
        contentHeight: loader.item ? loader.item.height + SimpleTheme.px(40) : 0
        clip: true
        Loader {
            id: loader
            width: content.width
            sourceComponent: page.category === "general" ? generalComp
                           : page.category === "safety"  ? safetyComp
                           : page.category === "connection" ? connectionComp
                           : page.category === "maps"    ? mapsComp
                           : page.category === "payloads" ? payloadsComp
                           : page.category === "rid"     ? ridComp
                           : page.category === "about"   ? aboutComp
                           : page.category === "licenses" ? licensesComp
                           : page.category === "linksec" ? linkSecComp
                           : page.category === "privacy" ? privacyComp
                           : page.category === "gamepad" ? gamepadComp
                           : ["flyscreen", "video", "plan", "datalogs", "devices"].indexOf(page.category) >= 0 ? advSettingsComp
                           : generalComp
        }
    }

    //------------------------------------------------------------------ General (S45)
    Component {
        id: generalComp
        Column {
            spacing: SimpleTheme.px(16)
            SText { text: qsTr("General"); size: 40; bold: true }
            SText { text: qsTr("Language, units and how the app looks and sounds."); size: 24; color: SimpleTheme.textSecondary }
            SSettingRow {
                title: qsTr("Language"); sub: qsTr("Changes now · Advanced mode screens after a restart")
                SLanguageCombo { }
            }
            SSettingRow {
                id: unitsRow
                property bool _restart: false
                title: qsTr("Units")
                sub: _restart ? qsTr("Restart alesQGC to show the new units everywhere") : qsTr("Height, distance, speed, area and temperature")
                SSegmented {
                    designWidth: 338
                    model: [qsTr("Metric"), qsTr("Imperial")]
                    currentIndex: page._units.horizontalDistanceUnits.rawValue === 1 ? 0 : 1
                    onActivated: if (SimpleTheme.applyUnitSystem(page._units, index === 0)) unitsRow._restart = true
                }
            }
            SSettingRow {
                title: qsTr("Text size"); sub: qsTr("Large makes every label bigger in flight screens")
                SSegmented {
                    designWidth: 338
                    model: [qsTr("Normal"), qsTr("Large")]
                    currentIndex: page._custom.simpleLargeText.rawValue ? 1 : 0
                    onActivated: page._custom.simpleLargeText.rawValue = (index === 1)
                }
            }
            SSettingRow {
                title: qsTr("Voice alerts"); sub: qsTr("Speaks warnings like low battery or signal lost")
                SToggle { checked: !page._app.audioMuted.rawValue; onToggled: page._app.audioMuted.rawValue = !checked }
            }
            // Figma S45 (bug #41551): on = the screen does not dim or lock while the app runs (the old fixed behaviour)
            // Shown where the app can apply it (Android, Windows). With a drone connected the screen always stays on (PR #365
            // review: a screen that times out stops the Android app in flight); "off" applies only with no drone connected.
            SSettingRow {
                objectName: "keepScreenOnRow"
                visible: Qt.platform.os === "android" || Qt.platform.os === "windows"
                title: qsTr("Keep screen on")
                sub: page._custom.simpleKeepScreenOn.rawValue ? qsTr("The screen does not turn off while alesQGC is open")
                                                              : qsTr("Off: the screen can turn off only while no drone is connected")
                SToggle { checked: page._custom.simpleKeepScreenOn.rawValue; onToggled: page._custom.simpleKeepScreenOn.rawValue = checked }
            }
            SSettingRow {
                title: qsTr("Start screen"); sub: qsTr("What you see when the app opens")
                SSegmented {
                    designWidth: 338
                    model: [qsTr("Fly"), qsTr("Plan")]
                    currentIndex: page._custom.simpleStartScreen.rawValue
                    onActivated: page._custom.simpleStartScreen.rawValue = index
                }
            }
        }
    }

    //------------------------------------------------------------------ Safety (S09) — writes FC parameters on the ground only
    Component {
        id: safetyComp
        Column {
            id: safety
            spacing: SimpleTheme.px(16)
            readonly property bool  _canEdit:   vs.connected && !vs.armed
            readonly property bool  _apm:       vs.present && vs.vehicle.apmFirmware
            readonly property string _lockMsg:  !vs.connected ? qsTr("Connect the drone to change this") : qsTr("Change on the ground (motors off)")

            // Created once parameters are ready so it binds to the connected vehicle
            SFactLoader { id: fpcLoader; vehicle: vs.connected ? vs.vehicle : null }      // rebuilt for another drone (round 5 cut V18)
            function _p(name) { var f = fpcLoader.item; return f && f.parameterExists(-1, name) ? f.getParameterFact(-1, name, false) : null }
            readonly property var _rtlAlt:    _apm ? _p("RTL_ALT")       : _p("RTL_RETURN_ALT")
            readonly property var _fenceAlt:  _apm ? _p("FENCE_ALT_MAX") : _p("GF_MAX_VER_DIST")
            readonly property var _fenceRad:  _apm ? _p("FENCE_RADIUS")  : _p("GF_MAX_HOR_DIST")
            readonly property var _battLow:   _apm ? _p("BATT_FS_LOW_ACT") : _p("COM_LOW_BAT_ACT")
            readonly property var _linkLoss:  _apm ? _p("FS_THR_ENABLE") : _p("NAV_RCL_ACT")
            // ArduPilot RTL_ALT is in centimetres
            readonly property real _rtlScale: _apm ? 100 : 1

            // Low battery threshold: ArduPilot BATT_LOW_MAH / BATT_CAPACITY or BATT_LOW_VOLT, PX4 BAT_LOW_THR / BAT_CRIT_THR
            readonly property var _battLowMah:  _apm ? _p("BATT_LOW_MAH")  : null
            readonly property var _battCap:     _apm ? _p("BATT_CAPACITY") : null
            readonly property var _battLowVolt: _apm ? _p("BATT_LOW_VOLT") : null
            readonly property var _batLowThr:   _apm ? null : _p("BAT_LOW_THR")
            readonly property var _batCritThr:  _apm ? null : _p("BAT_CRIT_THR")

            // Plain-language text for the failsafe actions (value, warn = no protective action)
            function battAction(f) {
                if (!f) return { t: "—", warn: false }
                var v = Number(f.rawValue)
                if (_apm) {
                    switch (v) {
                    case 0: return { t: qsTr("Warning only · keeps flying"), warn: true }
                    case 1: return { t: qsTr("Land where it is"), warn: false }
                    case 2: return { t: qsTr("Return home"), warn: false }
                    case 3: return { t: qsTr("Return home by the flown path"), warn: false }
                    case 4: return { t: qsTr("Return by the flown path, or land"), warn: false }
                    case 5: return { t: qsTr("Stop motors (drone falls)"), warn: true }
                    case 6: return { t: qsTr("Go to the mission landing point, or return home"), warn: false }
                    case 7: return { t: qsTr("Stop, then land"), warn: false }
                    }
                } else {
                    switch (v) {
                    case 0: return { t: qsTr("Warning only · keeps flying"), warn: true }
                    case 2: return { t: qsTr("Land where it is"), warn: false }
                    case 3: return { t: qsTr("Return home, land if very low"), warn: false }
                    }
                }
                return { t: f.enumStringValue, warn: false }
            }
            function linkAction(f) {
                if (!f) return { t: "—", warn: false }
                var v = Number(f.rawValue)
                if (_apm) {
                    switch (v) {
                    case 0: return { t: qsTr("Nothing · keeps flying"), warn: true }
                    case 1: return { t: qsTr("Return home"), warn: false }
                    case 2: return { t: qsTr("Finish the mission, otherwise return home"), warn: false }
                    case 3: return { t: qsTr("Land where it is"), warn: false }
                    case 4: return { t: qsTr("Return home by the flown path"), warn: false }
                    case 5: return { t: qsTr("Return by the flown path, or land"), warn: false }
                    case 6: return { t: qsTr("Go to the mission landing point, or return home"), warn: false }
                    case 7: return { t: qsTr("Stop, then land"), warn: false }
                    }
                } else {
                    switch (v) {
                    case 0: return { t: qsTr("Nothing · keeps flying"), warn: true }
                    case 1: return { t: qsTr("Hover in place"), warn: false }
                    case 2: return { t: qsTr("Return home"), warn: false }
                    case 3: return { t: qsTr("Land where it is"), warn: false }
                    case 5: return { t: qsTr("Stop motors (drone falls)"), warn: true }
                    case 6: return { t: qsTr("Lock motors"), warn: true }
                    }
                }
                return { t: f.enumStringValue, warn: false }
            }
            function battThreshold() {
                if (_apm) {
                    if (_battLowMah && _battCap && Number(_battLowMah.rawValue) > 0 && Number(_battCap.rawValue) > 0)
                        return qsTr("Acts when %1 % is left").arg(Math.round(100 * Number(_battLowMah.rawValue) / Number(_battCap.rawValue)))
                    if (_battLowVolt && Number(_battLowVolt.rawValue) > 0)
                        return qsTr("Acts below %1 V").arg(Number(_battLowVolt.rawValue).toFixed(1))
                    return qsTr("No low-battery level set on the drone")
                }
                if (_batLowThr && _batCritThr)
                    return qsTr("Warning at %1 %, action at %2 %").arg(Math.round(100 * Number(_batLowThr.rawValue))).arg(Math.round(100 * Number(_batCritThr.rawValue)))
                return qsTr("Level set on the drone")
            }
            function linkDelay() {
                var f = _apm ? _p("FS_THR_VALUE") : _p("COM_RC_LOSS_T")
                if (!_apm && f) return qsTr("After %1 s without signal").arg(Number(f.rawValue).toFixed(1))
                return qsTr("When the controller signal is lost")
            }

            SText { text: qsTr("Safety"); size: 40; bold: true }
            SText { text: qsTr("What the drone does when something goes wrong. Defaults follow local rules."); size: 24; color: SimpleTheme.textSecondary }

            SSettingRow {
                title: qsTr("Return-home altitude"); sub: qsTr("The drone climbs to this height before flying home")
                locked: !safety._rtlAlt || !vs.connected; lockReason: safety._lockMsg
                SStepper {
                    unit: "m"; step: 5; from: 5; to: Math.floor(vs.maxAltM)       // app maximum or the drone's altitude fence (round 5 #12)
                    value: safety._rtlAlt ? Math.round(safety._rtlAlt.rawValue / safety._rtlScale) : 50
                    onEdited: if (safety._rtlAlt) safety._rtlAlt.rawValue = value * safety._rtlScale   // allowed in flight (state rule C)
                }
            }
            SSettingRow {
                title: qsTr("Maximum altitude"); sub: qsTr("Above take-off point · EU and most countries: 120 m")
                locked: !safety._canEdit; lockReason: safety._lockMsg
                // the drone's FENCE_ALT_MAX when it is connected (ST-11: shown value = FC parameter; payload test 2026-11-20
                // #64 showed the app's 120 m while the drone had 100 m), the app setting otherwise
                SStepper {
                    readonly property real _shown: safety._fenceAlt ? Math.round(Number(safety._fenceAlt.rawValue))
                                                                    : Number(page._flyView.guidedMaximumAltitude.rawValue)
                    unit: "m"; step: 5; from: 10; to: Math.max(120, _shown)
                    value: _shown
                    onEdited: {
                        page._flyView.guidedMaximumAltitude.rawValue = value
                        if (safety._fenceAlt) safety._fenceAlt.rawValue = value
                    }
                }
            }
            SSettingRow {
                title: qsTr("Maximum distance"); sub: qsTr("Geofence radius around the home point")
                locked: !safety._canEdit || !safety._fenceRad; lockReason: safety._lockMsg
                SStepper {
                    unit: "m"; step: 50; from: 50; to: 5000
                    value: safety._fenceRad ? Math.round(safety._fenceRad.rawValue) : 500
                    onEdited: if (safety._fenceRad) safety._fenceRad.rawValue = value
                }
            }
            SSettingRow {
                id: battRow
                readonly property var _a: safety.battAction(safety._battLow)
                title: qsTr("When battery is low"); sub: safety.battThreshold() + (page._adv ? qsTr(" · change in Vehicle setup › Safety") : qsTr(" · change in Advanced mode › Vehicle setup › Safety"))
                clickable: page._adv; onClicked: simpleRoot.showVehicleSetup("safety")
                SText {
                    width: SimpleTheme.px(460); horizontalAlignment: Text.AlignRight; wrapMode: Text.WordWrap
                    text: battRow._a.t; size: 28; bold: true
                    color: battRow._a.warn ? SimpleTheme.warn : SimpleTheme.textPrimary
                }
            }
            SSettingRow {
                id: linkRow
                readonly property var _a: safety.linkAction(safety._linkLoss)
                title: qsTr("When the radio link is lost"); sub: safety.linkDelay() + (page._adv ? qsTr(" · change in Vehicle setup › Safety") : qsTr(" · change in Advanced mode › Vehicle setup › Safety"))
                clickable: page._adv; onClicked: simpleRoot.showVehicleSetup("safety")
                SText {
                    width: SimpleTheme.px(460); horizontalAlignment: Text.AlignRight; wrapMode: Text.WordWrap
                    text: linkRow._a.t; size: 28; bold: true
                    color: linkRow._a.warn ? SimpleTheme.warn : SimpleTheme.textPrimary
                }
            }

            // ---- S21 (Figma v1.2, bug #41550): Go here minimum height, obstacle detection, flight zone alerts.
            // Same settings and sensor commands as before (Guided minimum altitude; S99 Vision LiDAR), shown here too.
            SSettingRow {
                title: qsTr("Minimum travel altitude"); sub: qsTr("Lowest height for Go here and altitude changes (above home)")
                SStepper {
                    unit: "m"; step: 1; from: 1; to: 30
                    value: Math.round(Number(page._flyView.guidedMinimumAltitude.rawValue))
                    onEdited: page._flyView.guidedMinimumAltitude.rawValue = value
                }
            }
            Item {
                id: obst
                width: parent.width; height: obstCol.height
                readonly property var  _mc:  globals.planMasterControllerFlyView ? globals.planMasterControllerFlyView.missionController : null
                readonly property bool _can: vs.connected && !!_mc
                readonly property bool _on:  !!_mc && _mc.visionLidarEnabled === 1
                property real distM: _mc && _mc.vlValue > 0 ? _mc.vlValue / 100 : 15        // classic default 1500 cm
                Component.onCompleted: if (_can) _mc.getVisionLidarState()
                // the page may be built before the drone connects: ask again once it is there (PR #391 review)
                on_CanChanged: if (_can) _mc.getVisionLidarState()
                // forward distance from the drone's distance sensors (DISTANCE_SENSOR, forward); "—" without a reading
                readonly property real _front: vs.present && vs.vehicle.distanceSensors ? Number(vs.vehicle.distanceSensors.rotationNone.rawValue) : NaN
                Column {
                    id: obstCol
                    width: parent.width
                    spacing: SimpleTheme.px(16)
                    SSettingRow {
                        title: qsTr("Obstacle detection"); sub: qsTr("Vision LiDAR: the drone stops before an obstacle")
                        locked: !obst._can; lockReason: qsTr("Connect the drone to change this")
                        SToggle {
                            checked: obst._on
                            onToggled: {
                                if (!obst._can) return
                                if (checked) { obst._mc.setVisionLidar(1); obst._mc.setVisionLidarValue(1); obst._mc.getVisionLidarOBAMode() }
                                else         { obst._mc.setVisionLidarValue(0); obst._mc.setVisionLidar(0) }
                            }
                        }
                    }
                    SSettingRow {
                        title: qsTr("Stop distance"); sub: qsTr("0.2 – 50 m")
                        locked: !obst._can || !obst._on; lockReason: obst._can ? qsTr("Turn on obstacle detection first") : qsTr("Connect the drone to change this")
                        SStepper { value: obst.distM; from: 0.2; to: 50; step: 0.5; decimals: 1; unit: "m"
                                   onEdited: obst._mc.setVisionLidarDistance(Math.round(value * 100)) }
                    }
                    SSettingRow {
                        title: qsTr("Current distance ahead"); sub: qsTr("Live, from the drone's forward distance sensor")
                        Row {
                            spacing: SimpleTheme.px(10)
                            SIcon { anchors.verticalCenter: parent.verticalCenter; name: "locate"; size: 32; visible: isFinite(obst._front)
                                    color: SimpleTheme.ok }
                            SText { anchors.verticalCenter: parent.verticalCenter; size: 32; bold: true
                                    color: isFinite(obst._front) ? SimpleTheme.ok : SimpleTheme.textTertiary
                                    text: isFinite(obst._front) ? SimpleTheme.toV(obst._front).toFixed(1) + " " + SimpleTheme.vUnit() : "—" }
                        }
                    }
                }
            }
            SSettingRow {
                title: qsTr("Flight zone alerts"); sub: qsTr("Warns near restricted zones (GeoAwareness) · from %1").arg(SimpleTheme.hText(Number(page._flyView.alarmDistance.rawValue)))
                SText { text: qsTr("Banner + voice"); size: 28; bold: true }
            }
        }
    }

    //------------------------------------------------------------------ Connection (S22): radio link + RTK correction
    // Radio: Enpulse via CustomQmlInterface.arManager (same calls as Advanced › Enpulse). Band change sets the air unit,
    // then the ground unit, then restarts air and ground (decision 2026-11-15); only on the ground with motors off.
    // RTK: alesQGC NTRIP client (CustomQmlInterface.codevRTCMManager, setting rtcmSource 0 off / 1 NTRIP / 2 serial port).
    Component {
        id: connectionComp
        Column {
            id: conn
            spacing: SimpleTheme.px(16)

            // ---- radio
            readonly property var  _ar:       typeof CustomQmlInterface !== "undefined" ? CustomQmlInterface.arManager : null
            // M2 radio (bug #41002): same card as Enpulse; channel instead of band (M2Manager: scan / setChannel / wps / reboot)
            readonly property var  _m2m:      QGroundControl.corePlugin.m2Manager
            readonly property bool _m2:       !!_m2m
            readonly property bool _paired:   _m2 ? !!_m2m.connected : !!_ar && !!_ar.connected
            readonly property bool _mounted:  _m2 ? !!_m2m.mounted : !!_ar && !!_ar.mounted
            readonly property bool _pairing:  _m2 ? !!_m2m.binding : !!_ar && !!_ar.binding
            readonly property bool _onGround: !vs.armed
            readonly property bool _canRadio: _mounted && !_pairing && _onGround && (_m2 ? !_m2m.scanning : !simpleRoot.enpulseBandChanging)
            readonly property var  _is24:     _ar ? _ar.is24G : undefined
            readonly property string _band:   _is24 === true ? qsTr("2.4 GHz") : _is24 === false ? qsTr("5.8 GHz") : qsTr("Band unknown")
            readonly property real _rssi:     _ar && _ar.rssiA !== undefined && Number(_ar.rssiA) > 0 ? Number(_ar.rssiA) : NaN
            // M2 values: frequency in MHz, signal in dBm (shown negative like the Enpulse line)
            readonly property real _m2Freq:   _m2 && Number(_m2m.freq) > 0 ? Number(_m2m.freq) : NaN
            readonly property real _m2Rssi:   _m2 && Number(_m2m.rssi) !== 0 && !isNaN(Number(_m2m.rssi)) ? -Math.abs(Math.round(Number(_m2m.rssi))) : NaN
            property bool   m2Scanned: false    // a channel search was started on this page
            property int    m2ChanId:  -1       // channel waiting for the confirm
            property int    m2ChanFreq: 0
            property string confirm:  ""        // "" | "band24" | "band58" | "restart" | "pair" | "channel" (M2)
            property string radioMsg: ""        // shown after an action, cleared by a timer
            // the four steps run in SimpleRoot: this page is destroyed when the category changes, and a sequence cut
            // after the air unit left the two radios on different bands (code review round 4, cut finding)
            function applyBand(to24) {
                simpleRoot.enpulseBandChange(_ar, to24)
                radioMsg = to24 ? qsTr("Changing both radios to 2.4 GHz. The link drops and comes back in about a minute.")
                                : qsTr("Changing both radios to 5.8 GHz. The link drops and comes back in about a minute.")
                msgTimer.restart()
            }
            Timer { id: msgTimer; interval: 90000; onTriggered: conn.radioMsg = "" }

            // ---- RTK correction
            readonly property var  _srcFact:  page._custom.rtcmSource
            readonly property int  _srcType:  _srcFact ? Number(_srcFact.rawValue) : 0
            readonly property var  _src:      _srcType === 1 && typeof CustomQmlInterface !== "undefined" ? CustomQmlInterface.codevRTCMManager.rtcmSource : null
            // serial port source (S93, Advanced mode): SerialPortRTCMSource opens the port by itself every 3 s
            readonly property var  _ser:      _srcType === 2 && typeof CustomQmlInterface !== "undefined" ? CustomQmlInterface.codevRTCMManager.rtcmSource : null
            readonly property bool _receiving: !!_ser && !!_ser.streaming
            property int  srcChoice: _srcType === 2 ? 1 : 0       // 0 NTRIP, 1 serial port (kept while correction is off)
            function serialOn(on) {
                if (!_onGround) return                             // code review 7 #13
                if (on) {
                    if (_src) _src.logOut()                        // always: also stops a retrying client (round 10 #33)
                    want = false
                    _srcFact.rawValue = 2                          // creates the serial source synchronously
                    var s = CustomQmlInterface.codevRTCMManager.rtcmSource
                    var ports = QGroundControl.linkManager.serialPorts
                    if (s && s.port.valueString === "" && ports.length) s.port.value = ports[0]
                } else {
                    _srcFact.rawValue = 0
                }
            }
            function chooseSource(i) {
                if (!_onGround) return                             // code review 7 #13
                if (i === srcChoice) return
                if (_srcType === 2) _srcFact.rawValue = 0          // switching turns correction off
                else rtkOff()
                srcChoice = i
            }
            readonly property bool _loggedIn: !!_src && !!_src.isLogIn
            readonly property bool _loggingIn: !!_src && !!_src.isLogIning
            readonly property string _mp:     !_src ? "" : (_src.mountpointManual.rawValue ? _src.mountpointManualValue.valueString : _src.mountpoint.valueString)
            readonly property bool _complete: !!_src && _src.host.valueString !== "" && _mp !== "" && _src.user.valueString !== "" && _src.passwd.valueString !== ""
            property bool   _tried:  false
            property string rtkMsg:  ""
            property bool   rtkErr:  false
            property bool   needFill: false     // tried to turn on with empty fields; hint until they are filled
            // The user's choice: on = keep the NTRIP client logged in. The client retries every 5 s after a failure.
            property bool   want:    false
            Component.onCompleted: want = _loggedIn || _loggingIn

            function rtkOn() {
                if (!_onGround) return                             // code review 7 #13
                if (_srcType !== 1) _srcFact.rawValue = 1          // creates the NTRIP client synchronously
                var s = CustomQmlInterface.codevRTCMManager.rtcmSource
                if (!s) return
                if (!_complete) { rtkErr = false; needFill = true; rtkMsg = ""; want = false; return }
                rtkMsg = ""; rtkErr = false; needFill = false; _tried = true; want = true
                s.logIn()
            }
            function rtkOff() {
                if (!_onGround) return                             // code review 7 #13
                _tried = false; rtkMsg = ""; rtkErr = false; want = false
                // always log out, whatever the state: a client that failed is neither logged in nor logging in, but
                // keeps retrying every 5 s with the stored account and would send corrections when the caster comes
                // back while S22 says Off (round 10 backlog #33). logOut() stops the retry timer.
                if (_src) _src.logOut()
            }
            function setField(fact, value) {
                if (!_onGround) return                             // code review 7 #13
                fact.value = value
                if (_loggedIn) { _src.logOut(); reLogin.restart() }   // apply the change: log in again
            }
            Timer { id: reLogin; interval: 600; onTriggered: if (conn._src && conn._complete) { conn._tried = true; conn._src.logIn() } }
            Connections {
                target: conn._src
                ignoreUnknownSignals: true
                function onIsLogIningChanged() {
                    if (conn._src && !conn._src.isLogIning && !conn._src.isLogIn && conn._tried && conn.want) {
                        conn.rtkMsg = qsTr("Could not log in. Check server, port, mountpoint, user and password. Trying again every 5 s.")
                        conn.rtkErr = true
                    }
                }
                function onIsLogInChanged() {
                    if (conn._src && conn._src.isLogIn) { conn.rtkMsg = ""; conn.rtkErr = false }
                }
            }

            SText { text: qsTr("Connection"); size: 40; bold: true }
            SText { text: qsTr("Radio link and RTK correction. Payload settings are under Payloads."); size: 24; color: SimpleTheme.textSecondary }

            // ------------------------------------------------ Radio link card
            Rectangle {
                width: parent.width
                height: radioCol.height + SimpleTheme.px(48)
                radius: SimpleTheme.px(16)
                color: SimpleTheme.surfaceRaised
                Column {
                    id: radioCol
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    anchors.margins: SimpleTheme.px(24); anchors.leftMargin: SimpleTheme.px(28)
                    spacing: SimpleTheme.px(14)
                    Item {
                        width: parent.width; height: SimpleTheme.px(52)
                        SText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: conn._m2 ? qsTr("Radio link · M2") : qsTr("Radio link · Enpulse")
                            size: 30; medium: true
                        }
                        Rectangle {
                            readonly property color _c: conn._pairing ? SimpleTheme.info : !conn._mounted ? SimpleTheme.surfaceControl : conn._paired ? SimpleTheme.ok : SimpleTheme.warn
                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                            height: SimpleTheme.px(48); radius: SimpleTheme.px(12)
                            width: radioPill.implicitWidth + SimpleTheme.px(28)
                            color: _c
                            SText {
                                id: radioPill; anchors.centerIn: parent; size: 24; medium: true
                                color: conn._mounted && conn._paired && !conn._pairing ? SimpleTheme.bgBase : SimpleTheme.textPrimary
                                text: conn._pairing ? qsTr("Pairing…") : !conn._mounted ? qsTr("No radio") : conn._paired ? qsTr("Connected") : qsTr("Not paired")
                            }
                        }
                    }
                    SText {
                        width: parent.width; wrapMode: Text.WordWrap; size: 24; color: SimpleTheme.textSecondary
                        text: !conn._mounted ? qsTr("No radio found. Check that the controller is on and its radio is connected.")
                            : conn._pairing ? qsTr("Pairing… Keep the drone close and turned on.")
                            : conn._m2 ? (isNaN(conn._m2Freq) ? qsTr("Channel unknown") : qsTr("%1 MHz").arg(Math.round(conn._m2Freq)))
                                         + (isNaN(conn._m2Rssi) ? "" : " · " + qsTr("signal %1 dB").arg(conn._m2Rssi))
                                         + " · " + (conn._paired ? qsTr("drone radio paired") : qsTr("drone radio not paired"))
                            : conn._band + (isNaN(conn._rssi) ? "" : " · " + qsTr("signal %1 dB").arg(-Math.round(conn._rssi)))
                              + " · " + (conn._paired ? qsTr("drone radio paired") : qsTr("drone radio not paired"))
                    }
                    // M2: channel search and choice (bug #41002). The list is the controller radio's scan
                    // (quality 0-100 per channel); the current channel is marked.
                    Flow {
                        width: parent.width
                        spacing: SimpleTheme.px(14)
                        visible: conn._m2 && conn.confirm === ""
                        Item {
                            width: chanLabel.implicitWidth + SimpleTheme.px(14); height: SimpleTheme.px(72)
                            SText { id: chanLabel; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Channel"); size: 26; color: SimpleTheme.textSecondary }
                        }
                        SButton {
                            designHeight: 72; textSize: 26
                            text: conn._m2 && conn._m2m.scanning ? qsTr("Searching channels…") : qsTr("Search channels")
                            enabled_: conn._canRadio
                            onClicked: if (enabled_) { conn.m2Scanned = true; conn._m2m.scan() }
                        }
                        SButton { designHeight: 72; textSize: 26; text: qsTr("Pair new radio"); enabled_: conn._canRadio; onClicked: if (enabled_) conn.confirm = "pair" }
                        SButton { designHeight: 72; textSize: 26; text: qsTr("Restart radio");  enabled_: conn._canRadio; onClicked: if (enabled_) conn.confirm = "restart" }
                    }
                    Flow {
                        width: parent.width
                        spacing: SimpleTheme.px(12)
                        visible: conn._m2 && conn.confirm === "" && conn.m2Scanned && !conn._m2m.scanning
                        SText {
                            visible: conn._m2 && conn._m2m.scanedChannels.count === 0
                            text: qsTr("No channels found. Search again.")
                            size: 24; color: SimpleTheme.warn
                        }
                        Repeater {
                            model: conn._m2 ? conn._m2m.scanedChannels : 0
                            SButton {
                                readonly property bool _cur: conn._m2m.freqIndex === index
                                designHeight: 72; textSize: 24
                                kind: _cur ? "selected" : "secondary"
                                text: qsTr("%1 MHz").arg(object.freq) + " · " + qsTr("quality %1 %").arg(object.quality)
                                enabled_: conn._canRadio || _cur      // the current channel stays bright
                                onClicked: if (!_cur && conn._canRadio) { conn.m2ChanId = object.id; conn.m2ChanFreq = object.freq; conn.confirm = "channel" }
                            }
                        }
                    }
                    Flow {
                        width: parent.width
                        spacing: SimpleTheme.px(14)
                        visible: !conn._m2 && conn.confirm === ""
                        Item {
                            width: bandLabel.implicitWidth + SimpleTheme.px(14); height: SimpleTheme.px(72)
                            SText { id: bandLabel; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Band"); size: 26; color: SimpleTheme.textSecondary }
                        }
                        SSegmented {
                            designWidth: 300
                            opacity: conn._canRadio && conn._paired ? 1 : 0.4
                            enabled: conn._canRadio && conn._paired
                            model: [qsTr("2.4 GHz"), qsTr("5.8 GHz")]
                            currentIndex: conn._is24 === true ? 0 : conn._is24 === false ? 1 : -1
                            onActivated: {
                                var want24 = index === 0
                                if (conn._is24 !== want24) conn.confirm = want24 ? "band24" : "band58"
                                // keep showing the radio's real band until the change is confirmed and applied
                                currentIndex = Qt.binding(function() { return conn._is24 === true ? 0 : conn._is24 === false ? 1 : -1 })
                            }
                        }
                        SButton { designHeight: 72; textSize: 26; text: qsTr("Pair new radio"); enabled_: conn._canRadio; onClicked: if (enabled_) conn.confirm = "pair" }
                        SButton { designHeight: 72; textSize: 26; text: qsTr("Restart radio");  enabled_: conn._canRadio; onClicked: if (enabled_) conn.confirm = "restart" }
                    }
                    // Confirm in place (destructive radio actions drop the link)
                    Rectangle {
                        visible: conn.confirm !== ""
                        width: parent.width; height: confirmCol.height + SimpleTheme.px(36)
                        radius: SimpleTheme.px(16)
                        color: SimpleTheme.tint(SimpleTheme.warn)
                        Column {
                            id: confirmCol
                            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: SimpleTheme.px(18)
                            spacing: SimpleTheme.px(14)
                            SText {
                                width: parent.width; wrapMode: Text.WordWrap; size: 26
                                text: conn.confirm === "band24" ? qsTr("Change both radios to 2.4 GHz? The drone and controller restart their radios. The link is lost for about a minute.")
                                    : conn.confirm === "band58" ? qsTr("Change both radios to 5.8 GHz? The drone and controller restart their radios. The link is lost for about a minute.")
                                    : conn.confirm === "pair"   ? qsTr("Pair a new radio? The current pairing ends. Put the drone's radio in pairing mode within 1 minute.")
                                    : conn.confirm === "channel" ? qsTr("Change the radio channel to %1 MHz? The link drops until the drone's radio follows.").arg(conn.m2ChanFreq)
                                    : conn._m2 ? qsTr("Restart the controller radio? The link is lost until it has started again.")
                                    : qsTr("Restart the controller radio? The link is lost for about a minute.")
                            }
                            Row {
                                spacing: SimpleTheme.px(14)
                                SButton { designHeight: 72; textSize: 26; text: qsTr("Cancel"); onClicked: conn.confirm = "" }
                                SButton {
                                    designHeight: 72; textSize: 26; kind: "primary"
                                    enabled_: conn._canRadio
                                    text: conn.confirm === "pair" ? qsTr("Pair") : conn.confirm === "restart" ? qsTr("Restart")
                                        : conn.confirm === "channel" ? qsTr("Change channel") : qsTr("Change band")
                                    onClicked: {
                                        if (!enabled_) return
                                        var c = conn.confirm; conn.confirm = ""
                                        if (conn._m2) {
                                            if (c === "channel") { conn._m2m.setChannel(conn.m2ChanId); conn.radioMsg = qsTr("Changing the radio channel. The link comes back when the drone's radio follows."); msgTimer.restart() }
                                            else if (c === "pair") { conn._m2m.pair(); conn.radioMsg = "" }
                                            else if (c === "restart") { conn._m2m.reboot(false); conn.radioMsg = qsTr("Restarting the controller radio. The link comes back after the restart."); msgTimer.restart() }
                                            return
                                        }
                                        if (c === "band24" || c === "band58") conn.applyBand(c === "band24")
                                        else if (c === "pair") { conn._ar.pair(); conn.radioMsg = ""; }
                                        else { conn._ar.restartDevice(); conn.radioMsg = qsTr("Restarting the controller radio. The link comes back in about a minute."); msgTimer.restart() }
                                    }
                                }
                            }
                        }
                    }
                    SText {
                        visible: conn.radioMsg !== "" || (!conn._onGround && conn._mounted)
                        width: parent.width; wrapMode: Text.WordWrap; size: 22
                        color: conn.radioMsg !== "" ? SimpleTheme.textSecondary : SimpleTheme.warn
                        text: conn.radioMsg !== "" ? conn.radioMsg : qsTr("Change radio settings on the ground (motors off)")
                    }
                }
            }

            // ------------------------------------------------ RTK correction card
            Rectangle {
                width: parent.width
                height: rtkCol.height + SimpleTheme.px(48)
                radius: SimpleTheme.px(16)
                color: SimpleTheme.surfaceRaised
                Column {
                    id: rtkCol
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    anchors.margins: SimpleTheme.px(24); anchors.leftMargin: SimpleTheme.px(28)
                    spacing: SimpleTheme.px(16)
                    Item {
                        width: parent.width; height: SimpleTheme.px(52)
                        SText { anchors.verticalCenter: parent.verticalCenter; size: 30; medium: true
                                text: conn.srcChoice === 1 ? qsTr("RTK correction · Serial port") : qsTr("RTK correction · NTRIP") }
                        Rectangle {
                            // drone GPS fix counts only while our correction is on (NTRIP wanted / logged in, or the
                            // serial source): with correction off a fix from elsewhere read as "NTRIP works" (bug #41570)
                            readonly property bool _corrOn: conn.want || conn._loggedIn || conn._loggingIn || !!conn._ser
                            readonly property int _lock: _corrOn ? vs.gpsLock : 0
                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                            height: SimpleTheme.px(48); radius: SimpleTheme.px(12)
                            width: rtkPill.implicitWidth + SimpleTheme.px(28)
                            readonly property bool _retry: (conn.want && !conn._loggedIn && !conn._loggingIn) || (!!conn._ser && !conn._receiving)
                            color: _lock >= 6 ? SimpleTheme.ok : _lock === 5 ? SimpleTheme.warn : _retry ? SimpleTheme.warn
                                 : conn._loggingIn || conn._loggedIn ? SimpleTheme.info : SimpleTheme.surfaceControl
                            SText {
                                id: rtkPill; anchors.centerIn: parent; size: 24; medium: true
                                color: parent._lock >= 5 || parent._retry ? SimpleTheme.bgBase : SimpleTheme.textPrimary
                                text: parent._lock >= 6 ? qsTr("RTK fixed") : parent._lock === 5 ? qsTr("RTK float")
                                    : conn._loggingIn ? qsTr("Logging in…") : conn._loggedIn ? qsTr("Correction on · no RTK yet")
                                    : conn._receiving ? qsTr("Receiving · no RTK yet") : conn._ser ? qsTr("No data from the port")
                                    : parent._retry ? qsTr("Retrying…") : qsTr("Off")
                            }
                        }
                    }
                    // Source: NTRIP server | Serial port (Advanced mode only, Figma S93)
                    Row {
                        visible: page._adv
                        spacing: SimpleTheme.px(16)
                        SText { text: qsTr("Source"); size: 24; color: SimpleTheme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                        SSegmented {
                            designWidth: 420
                            model: [qsTr("NTRIP server"), qsTr("Serial port")]
                            currentIndex: conn.srcChoice
                            opacity: conn._onGround ? 1 : 0.4
                            enabled: conn._onGround
                            onActivated: { conn.chooseSource(index); currentIndex = Qt.binding(function() { return conn.srcChoice }) }
                        }
                    }
                    SText {
                        visible: conn.srcChoice === 1 && !page._adv
                        width: parent.width; wrapMode: Text.WordWrap; size: 24; color: SimpleTheme.textSecondary
                        text: qsTr("Correction comes from a GNSS receiver on a serial port. Turn on Advanced mode to change this.")
                    }
                    Row {
                        visible: conn.srcChoice === 1 && page._adv
                        spacing: SimpleTheme.px(20)
                        Column {
                            spacing: SimpleTheme.px(4)
                            SText { text: qsTr("Port"); size: 22; medium: true; color: SimpleTheme.textSecondary }
                            SComboBox {
                                designWidth: 520
                                readonly property var ports: {
                                    var l = QGroundControl.linkManager.serialPorts.slice()
                                    if (conn._ser && conn._ser.port.valueString !== "" && l.indexOf(conn._ser.port.valueString) < 0) l.push(conn._ser.port.valueString)
                                    return l
                                }
                                // names as the system shows them (COM4 · description), same order as serialPorts
                                readonly property var names: {
                                    var d = QGroundControl.linkManager.serialPortStrings, n = []
                                    for (var i = 0; i < ports.length; i++) n.push(i < d.length && d[i] !== "" ? d[i] : String(ports[i]))
                                    return n
                                }
                                enabled: !!conn._ser && ports.length > 0 && conn._onGround
                                opacity: enabled ? 1 : 0.5
                                model: ports.length ? names : [qsTr("No serial port found")]
                                currentIndex: conn._ser ? Math.max(0, ports.indexOf(conn._ser.port.valueString)) : 0
                                onActivated: if (conn._ser && index < ports.length) conn._ser.port.value = ports[index]
                            }
                        }
                        Column {
                            spacing: SimpleTheme.px(4)
                            SText { text: qsTr("Speed (baud)"); size: 22; medium: true; color: SimpleTheme.textSecondary }
                            SComboBox {
                                readonly property var bauds: ["4800", "9600", "19200", "38400", "57600", "115200"]
                                designWidth: 240
                                enabled: !!conn._ser && conn._onGround
                                opacity: enabled ? 1 : 0.5
                                model: bauds
                                currentIndex: conn._ser ? Math.max(0, bauds.indexOf(conn._ser.baud.valueString)) : 5
                                onActivated: if (conn._ser) conn._ser.baud.value = parseInt(bauds[index])
                            }
                        }
                    }
                    Row {
                        visible: conn.srcChoice === 1 && page._adv
                        spacing: SimpleTheme.px(20)
                        SToggle {
                            id: serToggle
                            anchors.verticalCenter: parent.verticalCenter
                            checked: !!conn._ser
                            enabled: conn._onGround; opacity: enabled ? 1 : 0.4
                            onToggled: { conn.serialOn(checked) }
                        }
                        SText { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Use RTK correction"); size: 26 }
                    }
                    SText {
                        visible: conn.srcChoice === 1 && page._adv
                        width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textSecondary
                        text: !conn._ser ? qsTr("Turn this on to choose the port. Correction data from the GNSS receiver is sent to the drone.")
                                         : qsTr("Correction data comes from a GNSS receiver on this port and is sent to the drone.")
                    }
                    Flow {
                        visible: conn.srcChoice === 0
                        width: parent.width
                        spacing: SimpleTheme.px(14)
                        STextField {
                            designWidth: 360; label: qsTr("Server"); placeholder: "ntrip.example.net"
                            enabled_: !!conn._src && conn._onGround; text: conn._src ? conn._src.host.valueString : ""
                            onEdited: conn.setField(conn._src.host, text)
                        }
                        STextField {
                            designWidth: 120; label: qsTr("Port"); numeric: true; placeholder: "2101"
                            enabled_: !!conn._src && conn._onGround; text: conn._src ? conn._src.port.valueString : ""
                            onEdited: conn.setField(conn._src.port, text)
                        }
                        STextField {
                            designWidth: 220; label: qsTr("Mountpoint")
                            enabled_: !!conn._src && conn._onGround; text: conn._mp
                            onEdited: { if (!conn._onGround) return; conn._src.mountpointManual.value = true; conn.setField(conn._src.mountpointManualValue, text) }
                        }
                        STextField {
                            designWidth: 180; label: qsTr("User")
                            enabled_: !!conn._src && conn._onGround; text: conn._src ? conn._src.user.valueString : ""
                            onEdited: conn.setField(conn._src.user, text)
                        }
                        STextField {
                            designWidth: 180; label: qsTr("Password"); password: true
                            enabled_: !!conn._src && conn._onGround; text: conn._src ? conn._src.passwd.valueString : ""
                            onEdited: conn.setField(conn._src.passwd, text)
                        }
                    }
                    Row {
                        visible: conn.srcChoice === 0
                        spacing: SimpleTheme.px(20)
                        SToggle {
                            id: rtkToggle
                            anchors.verticalCenter: parent.verticalCenter
                            checked: conn.want
                            enabled: conn._onGround; opacity: enabled ? 1 : 0.4
                            onToggled: {
                                if (checked) conn.rtkOn(); else conn.rtkOff()
                            }
                        }
                        SText { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Use RTK correction"); size: 26 }
                    }
                    SText {
                        visible: conn.srcChoice === 0 && (conn.rtkMsg !== "" || !conn._src || (conn.needFill && !conn._complete))
                        width: parent.width; wrapMode: Text.WordWrap; size: 22
                        color: conn.rtkErr ? SimpleTheme.textDanger : SimpleTheme.textSecondary
                        text: conn.rtkMsg !== "" ? conn.rtkMsg
                            : !conn._src ? qsTr("Turn on RTK correction to enter the NTRIP server.")
                            : qsTr("Fill in server, mountpoint, user and password, then turn this on.")
                    }
                    // every RTK control stops the correction stream for a moment (log out / in, port reopened): RTK fixed
                    // would fall to float in flight, so they change only on the ground (code review 7 #13)
                    SText {
                        visible: !conn._onGround
                        width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.warn
                        text: qsTr("Change on the ground (motors off)")
                    }
                }
            }

            // ------------------------------------------------ Payloads moved
            SSettingRow {
                title: qsTr("Payloads")
                sub: qsTr("Camera and payload network settings moved to Settings › Payloads (detected payloads connect automatically)")
                clickable: true
                onClicked: page.category = "payloads"
                SIcon { name: "chevron"; size: 40; opacity: 0.7 }
            }

            // ------------------------------------------------ S22 Link security card → S66
            SSettingRow {
                readonly property var _sec: QGroundControl.corePlugin.linkSecurity
                readonly property int _st: _sec ? _sec.activeState : -1
                title: qsTr("Link security")
                sub: !_sec ? "" : _st === 2 ? qsTr("Drone link protected — open Link security")
                   : _st === 3 ? qsTr("Key mismatch: this app and the drone use different keys — open Link security")
                   : _sec.hasKey ? qsTr("A key is set · this drone link is not protected yet — open Link security")
                   : qsTr("Drone link not protected (no key) — open Link security")
                clickable: true
                onClicked: page.category = "linksec"
                SIcon { name: "chevron"; size: 40; opacity: 0.7 }
            }

            // ------------------------------------------------ S93 Manual connections (Advanced mode, replaces Comm Links)
            Loader {
                width: parent.width
                active: page._adv
                visible: active
                sourceComponent: Component { SimpleManualLinks {} }
            }
        }
    }

    //------------------------------------------------------------------ S95 USB gamepad (Advanced mode › Devices)
    Component {
        id: gamepadComp
        SimpleGamepad { onBackRequested: page.category = "devices" }
    }

    //------------------------------------------------------------------ S66 Link security
    Component {
        id: linkSecComp
        SimpleLinkSecurity { onBackRequested: page.category = "connection" }
    }

    //------------------------------------------------------------------ Remote ID (S47)
    // QGC RemoteIDManager + remoteIDSettings (same calls as Advanced › Remote ID). Decisions 2026-11-15: regions EU and US
    // only (Korea hidden until its format is supported); the EU operator number is entered in full with the 3 secret
    // characters, checked, and only the public 16 are saved; emergency is a manual switch. Save turns Remote ID on.
    Component {
        id: ridComp
        Column {
            id: rid
            spacing: SimpleTheme.px(16)
            readonly property var  _set:     QGroundControl.settingsManager.remoteIDSettings
            readonly property var  _veh:     QGroundControl.multiVehicleManager.activeVehicle
            readonly property var  _mgr:     _veh ? _veh.remoteIDManager : (QGroundControl.multiVehicleManager.offlineEditingVehicle ? QGroundControl.multiVehicleManager.offlineEditingVehicle.remoteIDManager : null)
            readonly property bool _enabled: !!_set.enable.rawValue
            readonly property bool _comms:   !!_veh && !!_veh.remoteIDManager && _veh.remoteIDManager.commsGood
            readonly property bool _armOk:   _comms && _veh.remoteIDManager.armStatusGood
            readonly property bool _emerg:   !!_veh && !!_veh.remoteIDManager && _veh.remoteIDManager.emergencyDeclared

            // Draft (applied on Save)
            property int    dRegion:   Number(_set.region.rawValue)          // 0 FAA (US), 1 EU
            property int    dLocation: Number(_set.locationType.rawValue)    // 1 tablet GPS (live), 2 fixed
            property string dLat:      _set.latitudeFixed.valueString
            property string dLon:      _set.longitudeFixed.valueString
            property string dAlt:      _set.altitudeFixed.valueString
            property bool   idEdited:  false
            property string savedMsg:  ""
            readonly property string _storedId: _set.operatorID.rawValue.toString()

            // EU operator number check (EN 4709-002: country code, 12 characters, check character, dash, 3 secret)
            function euIdProblem(t) {
                if (t === "") return qsTr("Required in the EU")
                var dash = t.indexOf("-") >= 0
                if (!((t.length === 20 && dash) || (t.length === 19 && !dash)))
                    return qsTr("Enter the full number: 16 characters, a dash and the 3 secret characters (for example FIN87astrdge12k8-xyz). Only the first 16 are saved.")
                if (!/^[A-Z]{3}/.test(t)) return qsTr("The number starts with the 3-letter country code in capitals, for example FIN")
                return ""   // checksum is checked by RemoteIDManager (operatorIDValid)
            }
            readonly property string idText:   idField.currentText
            // The typed number is checked here without saving: checkOperatorID() saves operatorIDValid, and calling it on
            // every key press left "not valid" stored when the pilot left without saving, so from the next start the
            // drone broadcast no operator number while the take-off check stayed green (code review round 5, cut V31).
            readonly property bool   _idTypedValid: _mgr ? _mgr.isEUOperatorIDValid(idText) : _set.operatorIDValid.rawValue
            readonly property bool   _idSaved: !idEdited && idText === _storedId && _storedId !== ""
            readonly property string idError:  dRegion !== 1 ? ""
                                             : _idSaved ? (_set.operatorIDValid.rawValue ? "" : qsTr("The saved number did not pass the check. Enter it again."))
                                             : euIdProblem(idText) !== "" ? euIdProblem(idText)
                                             : _idTypedValid ? "" : qsTr("The check character does not match. Check the number for typos.")
            readonly property bool fixedOk: dLocation !== 2 || (dLat !== "" && dLon !== "" && Math.abs(Number(dLat)) <= 90 && Math.abs(Number(dLon)) <= 180 && !(Number(dLat) === 0 && Number(dLon) === 0))
            readonly property bool canSave: idError === "" && fixedOk
            // Save and "Turn off" change what the drone broadcasts: ground only (code review round 5 #1, same class)
            readonly property bool _armed: !!_veh && _veh.armed

            function save() {
                if (!canSave) return
                _set.region.rawValue = dRegion
                _set.locationType.rawValue = dRegion === 0 ? 1 : dLocation          // US: tablet GPS only
                if (dRegion === 1 && dLocation === 2) {
                    _set.latitudeFixed.rawValue = Number(dLat); _set.longitudeFixed.rawValue = Number(dLon); _set.altitudeFixed.rawValue = Number(dAlt === "" ? 0 : dAlt)
                }
                if (idEdited || idText !== _storedId) {
                    if (_mgr) _mgr.checkOperatorID(idText)
                    _set.operatorID.rawValue = idText
                }
                _set.sendOperatorID.rawValue = dRegion === 0 && idText !== ""   // EU always sends it
                if (_mgr) _mgr.setOperatorID()                                   // EU: keeps only the public 16 characters
                _set.enable.rawValue = true
                idEdited = false
                idField.text = Qt.binding(function() { return rid._storedId })
                idField.reset()                                                  // never keep the secret characters on screen
                savedMsg = qsTr("Saved. This app now sends Remote ID data to the drone.")
                savedTimer.restart()
            }
            Timer { id: savedTimer; interval: 6000; onTriggered: rid.savedMsg = "" }

            SText { text: qsTr("Remote ID"); size: 40; bold: true }
            SText { width: parent.width; wrapMode: Text.WordWrap; text: qsTr("Required in the EU and many other countries. The drone broadcasts this while flying."); size: 24; color: SimpleTheme.textSecondary }

            // Module status
            SSettingRow {
                title: qsTr("Remote ID module")
                sub: !rid._veh ? qsTr("Connect the drone to check the module")
                   : !rid._comms ? qsTr("No module found on the drone")
                   : !rid._armOk ? rid._veh.remoteIDManager.armStatusError
                   : (rid._set.basicID.valueString !== "" ? qsTr("Detected · ID %1").arg(rid._set.basicID.valueString) : qsTr("Detected"))
                     + (rid._enabled ? "" : " · " + qsTr("this app is not sending data yet, save below"))
                Rectangle {
                    readonly property color _c: !rid._veh ? SimpleTheme.surfaceControl : !rid._comms ? SimpleTheme.danger : rid._armOk && rid._enabled ? SimpleTheme.ok : SimpleTheme.warn
                    height: SimpleTheme.px(48); radius: SimpleTheme.px(12)
                    width: ridPill.implicitWidth + SimpleTheme.px(28)
                    color: _c
                    SText {
                        id: ridPill; anchors.centerIn: parent; size: 24; medium: true
                        color: rid._veh && rid._comms && (rid._armOk ? rid._enabled : true) ? SimpleTheme.bgBase : SimpleTheme.textPrimary
                        text: !rid._veh ? qsTr("Not connected") : !rid._comms ? qsTr("Not detected") : !rid._armOk ? qsTr("Not ready") : rid._enabled ? qsTr("Broadcasting") : qsTr("Off")
                    }
                }
            }

            // Operator registration number
            Rectangle {
                width: parent.width; height: opCol.height + SimpleTheme.px(44)
                radius: SimpleTheme.px(16); color: SimpleTheme.surfaceRaised
                Column {
                    id: opCol
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    anchors.margins: SimpleTheme.px(22); anchors.leftMargin: SimpleTheme.px(28)
                    spacing: SimpleTheme.px(12)
                    SText { text: qsTr("Operator registration number"); size: 30; medium: true }
                    SText {
                        width: parent.width; wrapMode: Text.WordWrap; size: 24; color: SimpleTheme.textSecondary
                        text: rid.dRegion === 1 ? qsTr("From your national aviation authority. Type the full number with the 3 secret characters; only the first 16 are saved.")
                                                : qsTr("Optional in the US. Sent with the Remote ID data when filled in.")
                    }
                    STextField {
                        id: idField
                        designWidth: 620; maximumLength: 20
                        placeholder: rid.dRegion === 1 ? "FIN87astrdge12k8-xyz" : ""
                        text: rid._storedId
                        error: rid.idError !== "" && (rid.idEdited || rid._idSaved)
                        onCurrentTextChanged: {
                            if (currentText !== rid._storedId)
                                rid.idEdited = true                     // checked live (rid._idTypedValid), saved only by Save
                        }
                    }
                    SText {
                        visible: idField.error
                        width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textDanger
                        text: rid.idError
                    }
                    SText {
                        visible: rid._idSaved && rid.idError === "" && rid.dRegion === 1
                        size: 22; color: SimpleTheme.ok
                        text: qsTr("Saved and checked · secret characters are not stored")
                    }
                }
            }

            SSettingRow {
                title: qsTr("Region rules"); sub: qsTr("Sets the message format the drone sends")
                SSegmented {
                    designWidth: 300
                    model: [qsTr("EU"), qsTr("US")]
                    currentIndex: rid.dRegion === 1 ? 0 : 1
                    onActivated: {
                        rid.dRegion = index === 0 ? 1 : 0
                        if (rid.dRegion === 0) rid.dLocation = 1
                        currentIndex = Qt.binding(function() { return rid.dRegion === 1 ? 0 : 1 })
                    }
                }
            }
            SSettingRow {
                title: qsTr("Pilot location"); sub: rid.dRegion === 0 ? qsTr("The US rules use the tablet's live position") : qsTr("Where your position is taken from")
                SSegmented {
                    designWidth: 360
                    opacity: rid.dRegion === 0 ? 0.4 : 1
                    enabled: rid.dRegion === 1
                    model: [qsTr("Tablet GPS"), qsTr("Fixed point")]
                    currentIndex: rid.dLocation === 2 ? 1 : 0
                    onActivated: {
                        rid.dLocation = index === 1 ? 2 : 1
                        currentIndex = Qt.binding(function() { return rid.dLocation === 2 ? 1 : 0 })
                    }
                }
            }
            Flow {
                visible: rid.dRegion === 1 && rid.dLocation === 2
                width: parent.width
                spacing: SimpleTheme.px(14)
                STextField { designWidth: 260; label: qsTr("Latitude");  decimal: true; text: rid.dLat; error: !rid.fixedOk; onEdited: rid.dLat = text }
                STextField { designWidth: 260; label: qsTr("Longitude"); decimal: true; text: rid.dLon; error: !rid.fixedOk; onEdited: rid.dLon = text }
                STextField { designWidth: 200; label: qsTr("Altitude (m)"); decimal: true; text: rid.dAlt; onEdited: rid.dAlt = text }
            }
            SSettingRow {
                title: qsTr("Emergency status")
                sub: !rid._veh ? qsTr("Connect the drone to use this")
                   : rid._emerg ? qsTr("Others see 'emergency' now. Turn off when the emergency is over.")
                   : qsTr("Turn on in an emergency. Others see 'emergency' until you turn it off.")
                locked: !rid._veh || !rid._enabled; lockReason: !rid._veh ? qsTr("Connect the drone to use this") : qsTr("Save Remote ID settings first")
                SToggle {
                    id: emergToggle
                    checked: rid._emerg
                    onToggled: {
                        if (rid._veh) rid._veh.remoteIDManager.setEmergency(checked)
                    }
                }
            }
            Row {
                spacing: SimpleTheme.px(20)
                SButton { kind: "primary"; text: qsTr("Save"); enabled_: rid.canSave && !rid._armed; onClicked: if (enabled_) rid.save() }
                // Not in Figma: way back for places/drones without Remote ID (Save turns it on and it then gates take-off)
                SButton {
                    visible: rid._enabled; kind: "ghost"; text: qsTr("Turn off Remote ID")
                    enabled_: !rid._armed
                    onClicked: {
                        if (!enabled_) return
                        rid._set.enable.rawValue = false
                        if (rid._emerg) rid._veh.remoteIDManager.setEmergency(false)
                        rid.savedMsg = qsTr("Remote ID is off. This app no longer sends Remote ID data.")
                        savedTimer.restart()
                    }
                }
                SText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: rid.savedMsg !== "" || !rid.canSave || rid._armed
                    size: 24
                    color: rid.savedMsg !== "" ? SimpleTheme.ok : rid._armed ? SimpleTheme.warn : SimpleTheme.textSecondary
                    text: rid.savedMsg !== "" ? rid.savedMsg : rid._armed ? qsTr("Locked while the motors are on") : !rid.fixedOk ? qsTr("Enter a valid fixed point to save") : qsTr("Fix the operator number to save")
                }
            }
        }
    }

    //------------------------------------------------------------------ About & support (S48, basic)
    Component {
        id: aboutComp
        Column {
            spacing: SimpleTheme.px(16)
            SText { text: qsTr("About & support"); size: 40; bold: true }
            SText { text: qsTr("Versions and help from ARGOSDYNE."); size: 24; color: SimpleTheme.textSecondary }
            // Figma S48 (bug #41552, user 2026-12-23): update check = the company downloads page; manual = the company
            // home page; support = the company e-mail (no WhatsApp number yet: hidden); no drone serial (the FC sends
            // only a board id); "Send flight log" later (needs Android sharing).
            SSettingRow {
                objectName: "aboutApp"
                title: qsTr("alesQGC app"); sub: QGroundControl.qgcVersion
                SButton { designHeight: 72; textSize: 26; icon: "download"; text: qsTr("Check for updates")
                          onClicked: Qt.openUrlExternally("https://www.argosdyne.com/ko/downloads") }
            }
            SSettingRow {
                objectName: "aboutDrone"
                title: qsTr("Drone")
                // company firmware: product name from the banner (AQUILA-3F) and its version (Z01.08.00)
                sub: !vs.present ? qsTr("Not connected")
                   : vs.productName !== "" ? qsTr("%1 · firmware %2").arg(vs.productName).arg(vs.fwText)
                   : vs.vehicle.vehicleTypeString + " · " + vs.fwText
            }
            SSettingRow {
                objectName: "aboutPayload"
                // MAVLink cameras report their model and firmware (CAMERA_INFORMATION); other payloads report no version
                readonly property var _mgr: vs.present ? vs.vehicle.cameraManager : null
                readonly property var _cam: _mgr && _mgr.cameras.count > 0 ? _mgr.cameras.get(_mgr.currentCamera) : null
                readonly property string _model: _cam ? String(_cam.modelName || "").trim() : ""
                readonly property string _fw: _cam ? String(_cam.firmwareVersion || "").trim() : ""
                title: qsTr("Payload")
                sub: !vs.present ? qsTr("Not connected")
                   : _model === "" ? qsTr("No payload reports its version")
                   : _fw !== "" ? qsTr("%1 camera %2").arg(_model).arg(_fw) : qsTr("%1 camera").arg(_model)
            }
            SText { text: qsTr("HELP"); size: 24; medium: true; color: SimpleTheme.textTertiary }
            SSettingRow {
                objectName: "aboutManual"
                title: qsTr("User manual"); sub: qsTr("On the ARGOSDYNE website")
                SButton { designHeight: 72; textSize: 26; icon: "folder"; text: qsTr("Open")
                          onClicked: Qt.openUrlExternally("https://www.argosdyne.com") }
            }
            SSettingRow {
                objectName: "aboutSupport"
                title: qsTr("Contact support"); sub: qsTr("E-mail · Mon–Fri 09:00–18:00 KST")
                SButton { designHeight: 72; textSize: 26; text: qsTr("E-mail")
                          onClicked: Qt.openUrlExternally("mailto:info@argosdyne.com") }
            }
            // S48 last row → S65 (security, privacy, delete my data, security log, legal & licenses)
            SSettingRow {
                title: qsTr("Security, privacy & legal"); sub: qsTr("Data on this tablet, delete my data, security log, open-source licenses")
                clickable: true; objectName: "privacyRow"
                onClicked: page.category = "privacy"
                SIcon { name: "chevron"; size: 40; opacity: 0.7 }
            }
        }
    }

    //------------------------------------------------------------------ ADVANCED MODE categories (S64, S69)
    Component {
        id: advSettingsComp
        SimpleAdvancedSettings { category: page.category; onOpenCategory: page.category = key }
    }

    //------------------------------------------------------------------ S65 Security & privacy (+ S67, security log)
    Component {
        id: privacyComp
        SimpleSecurityPrivacy { onBackRequested: page.category = "about"; onLicensesRequested: page.category = "licenses" }
    }

    //------------------------------------------------------------------ Legal & licenses (S48 › licenses)
    // Notices are bundled in custom.qrc under /simple/licenses/ (offline); the list is licenses/index.json.
    // Windows installs the same texts in <install dir>\licenses. See custom/res/Simple/licenses/README.md.
    Component {
        id: licensesComp
        Column {
            id: licPage
            property var items: []
            spacing: SimpleTheme.px(16)
            Component.onCompleted: {
                var xhr = new XMLHttpRequest()
                xhr.onreadystatechange = function() {
                    if (xhr.readyState === XMLHttpRequest.DONE) {
                        try { licPage.items = JSON.parse(xhr.responseText) } catch (e) { licPage.items = [] }
                    }
                }
                xhr.open("GET", "qrc:/simple/licenses/index.json")
                xhr.send()
            }
            SButton { designHeight: 80; kind: "ghost"; icon: "back"; text: qsTr("Security & privacy"); textSize: 26; onClicked: page.category = "privacy" }
            SText { text: qsTr("Legal & licenses"); size: 40; bold: true }
            SText { width: parent.width; wrapMode: Text.WordWrap; text: qsTr("alesQGC uses this open-source software. Tap an item to show the full license."); size: 24; color: SimpleTheme.textSecondary }
            Repeater {
                model: licPage.items
                Rectangle {
                    id: lic
                    property bool   open: false
                    property string body: ""
                    width: parent.width
                    height: licCol.height + SimpleTheme.px(36)
                    radius: SimpleTheme.px(16)
                    color: SimpleTheme.surfaceRaised
                    Column {
                        id: licCol
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                        anchors.margins: SimpleTheme.px(18); anchors.leftMargin: SimpleTheme.px(28)
                        spacing: SimpleTheme.px(12)
                        Item {
                            width: parent.width; height: Math.max(SimpleTheme.px(80), head.implicitHeight)
                            Column {
                                id: head
                                anchors.left: parent.left; anchors.right: chev.left; anchors.verticalCenter: parent.verticalCenter
                                SText { width: parent.width; text: modelData.name; size: 30; medium: true }
                                SText { width: parent.width; text: (modelData.version ? modelData.version + " · " : "") + modelData.license; size: 24; color: SimpleTheme.textSecondary }
                                SText { width: parent.width; text: modelData.used; size: 22; color: SimpleTheme.textTertiary; visible: text !== "" }
                            }
                            SIcon { id: chev; name: "chevron"; size: 40; opacity: 0.7; rotation: lic.open ? 90 : 0
                                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    lic.open = !lic.open
                                    if (lic.open && lic.body === "") {
                                        var xhr = new XMLHttpRequest()
                                        xhr.onreadystatechange = function() {
                                            if (xhr.readyState === XMLHttpRequest.DONE) lic.body = xhr.responseText
                                        }
                                        xhr.open("GET", "qrc:/simple/licenses/" + modelData.file)
                                        xhr.send()
                                    }
                                }
                            }
                        }
                        SText {
                            visible: lic.open
                            width: parent.width - SimpleTheme.px(10)
                            wrapMode: Text.Wrap; elide: Text.ElideNone
                            verticalAlignment: Text.AlignTop
                            textFormat: Text.PlainText
                            text: lic.body; size: 20; color: SimpleTheme.textSecondary
                        }
                    }
                }
            }
        }
    }

    //------------------------------------------------------------------ Payloads (S52–S55): see SimplePayloadSettings.qml
    Component {
        id: payloadsComp
        SimplePayloadSettings { vs: page.vs }
    }

    //------------------------------------------------------------------ Map & flight zones (S46)
    // Map style: flightMapSettings provider/type (types from mapEngineManager.mapTypeList). Offline maps: QGC map cache
    // (mapEngineManager.tileSets). Flight zone data: see the section below (decision 2026-11-15).
    Component {
        id: mapsComp
        Column {
            id: maps
            spacing: SimpleTheme.px(16)
            readonly property var _fm:  QGroundControl.settingsManager.flightMapSettings
            readonly property var _mgr: QGroundControl.mapEngineManager
            // QGC adds a terrain set "<name> Elevation" to every download: hide it and delete it with its map
            function userSet(o) { return !!o && !o.defaultSet && o.mapTypeStr !== QGroundControl.elevationProviderName }
            function deleteSet(ts) {
                var companion = ts.name + " Elevation", m = _mgr.tileSets, extra = []
                for (var i = 0; i < m.count; i++) { var o = m.get(i); if (o && o.name === companion && o.mapTypeStr === QGroundControl.elevationProviderName) extra.push(o) }
                _mgr.deleteTileSet(ts)
                for (var j = 0; j < extra.length; j++) _mgr.deleteTileSet(extra[j])
            }
            Component.onCompleted: _mgr.loadTileSets()

            SText { text: qsTr("Map & flight zones"); size: 40; bold: true }
            SText { text: qsTr("Map style, maps saved for offline use and flight zone data."); size: 24; color: SimpleTheme.textSecondary }

            // Map source (Figma v1.2 S46 / S46c, user 2026-12-03): Google · Bing · VWorld; Advanced mode also lists
            // every other provider. Shared logic in SimpleMapSource.
            SSettingRow {
                title: qsTr("Map source")
                sub: qsTr("VWorld covers Korea only and needs an API key")
                SSegmented {
                    designWidth: 145 * SimpleMapSource.mainProviders.length
                    model: SimpleMapSource.mainProviders
                    currentIndex: SimpleMapSource.mainProviders.indexOf(SimpleMapSource.provider)
                    onActivated: {
                        SimpleMapSource.setProvider(SimpleMapSource.mainProviders[index])
                        currentIndex = Qt.binding(function() { return SimpleMapSource.mainProviders.indexOf(SimpleMapSource.provider) })
                    }
                }
            }
            SSettingRow {
                title: qsTr("Map style")
                sub: SimpleMapSource.styleIndex < 0 ? qsTr("Current: %1 %2").arg(SimpleMapSource.provider).arg(SimpleMapSource.mapType) : ""
                SSegmented {
                    designWidth: 420
                    model: [qsTr("Satellite"), qsTr("Street"), qsTr("Hybrid")]
                    disabledItems: SimpleMapSource.missingStyles
                    currentIndex: SimpleMapSource.styleIndex
                    onActivated: {
                        SimpleMapSource.setStyle(index)
                        currentIndex = Qt.binding(function() { return SimpleMapSource.styleIndex })
                    }
                }
            }
            // VWorld key: secure store (appSettings.vworldToken, never in the ini); no key = no tiles
            SSettingRow {
                visible: SimpleMapSource.provider === "VWorld"
                warn: SimpleMapSource.vworldKeyMissing
                title: qsTr("VWorld API key")
                sub: SimpleMapSource.vworldKeyMissing ? qsTr("Enter a key to show VWorld maps · kept on this device only")
                                                      : qsTr("Kept on this device only")
                STextField {
                    designWidth: 420; label: qsTr("API key"); password: true
                    text: SimpleMapSource._app.vworldToken.rawValue
                    onEdited: SimpleMapSource._app.vworldToken.rawValue = text.trim()
                }
            }
            // Advanced: every map provider and type of the engine
            SSettingRow {
                visible: QGroundControl.corePlugin.advancedMode
                title: qsTr("Other map sources (Advanced)")
                sub: qsTr("Mapbox, Statkart, Japan-GSI, LINZ, custom URL …")
                Row {
                    spacing: SimpleTheme.px(12)
                    SComboBox {
                        designWidth: 280
                        model: SimpleMapSource.allProviders
                        currentIndex: SimpleMapSource.allProviders.indexOf(SimpleMapSource.provider)
                        onActivated: {
                            SimpleMapSource.setProvider(SimpleMapSource.allProviders[index])
                            currentIndex = Qt.binding(function() { return SimpleMapSource.allProviders.indexOf(SimpleMapSource.provider) })
                        }
                    }
                    SComboBox {
                        designWidth: 320
                        model: SimpleMapSource.types
                        currentIndex: SimpleMapSource.types.indexOf(SimpleMapSource.mapType)
                        onActivated: {
                            SimpleMapSource.setType(SimpleMapSource.types[index])
                            currentIndex = Qt.binding(function() { return SimpleMapSource.types.indexOf(SimpleMapSource.mapType) })
                        }
                    }
                }
            }
            // Advanced: keys / URL of the provider chosen above (secure store, like the VWorld key)
            SSettingRow {
                visible: QGroundControl.corePlugin.advancedMode && SimpleMapSource.provider === "Mapbox"
                title: qsTr("Mapbox access token")
                sub: qsTr("Kept on this device only")
                STextField {
                    designWidth: 420; label: qsTr("Token"); password: true
                    text: SimpleMapSource._app.mapboxToken.rawValue
                    onEdited: SimpleMapSource._app.mapboxToken.rawValue = text.trim()
                }
            }
            SSettingRow {
                visible: QGroundControl.corePlugin.advancedMode && SimpleMapSource.provider === "Mapbox"
                title: qsTr("Mapbox account and style")
                sub: qsTr("For the Mapbox Custom map type")
                Row {
                    spacing: SimpleTheme.px(12)
                    STextField { designWidth: 260; label: qsTr("Account"); text: SimpleMapSource._app.mapboxAccount.rawValue; onEdited: SimpleMapSource._app.mapboxAccount.rawValue = text.trim() }
                    STextField { designWidth: 260; label: qsTr("Style ID"); text: SimpleMapSource._app.mapboxStyle.rawValue; onEdited: SimpleMapSource._app.mapboxStyle.rawValue = text.trim() }
                }
            }
            SSettingRow {
                visible: QGroundControl.corePlugin.advancedMode && SimpleMapSource.provider === "CustomURL"
                title: qsTr("Custom map URL")
                sub: qsTr("Tile URL with {x}, {y} and {z}")
                STextField {
                    designWidth: 560; label: qsTr("URL")
                    text: SimpleMapSource._app.customURL.rawValue
                    onEdited: SimpleMapSource._app.customURL.rawValue = text.trim()
                }
            }

            // ---- offline maps
            Item {
                width: parent.width; height: SimpleTheme.px(80)
                SText { anchors.verticalCenter: parent.verticalCenter; text: qsTr("OFFLINE MAPS"); size: 24; medium: true; color: SimpleTheme.textTertiary }
                SButton {
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    designHeight: 72; textSize: 26; icon: "plus"; text: qsTr("Download new area")
                    onClicked: page.mapDownload = true
                }
            }
            SText {
                visible: maps._userSets === 0
                width: parent.width; wrapMode: Text.WordWrap; size: 24; color: SimpleTheme.textSecondary
                text: qsTr("No maps saved for offline use yet. Download an area before flying where there is no internet.")
            }
            readonly property int _userSets: {
                var n = 0, m = _mgr.tileSets
                for (var i = 0; i < m.count; i++) { if (maps.userSet(m.get(i))) n++ }
                return n
            }
            Repeater {
                model: maps._mgr.tileSets
                Rectangle {
                    id: setRow
                    readonly property var  ts: object
                    readonly property int  pct: ts && ts.totalTileCount > 0 ? Math.min(100, Math.round(100 * ts.savedTileCount / ts.totalTileCount)) : 0
                    property bool confirmDel: false
                    visible: maps.userSet(ts)
                    width: parent.width
                    height: visible ? Math.max(SimpleTheme.px(100), setCol.height + SimpleTheme.px(32)) : 0
                    radius: SimpleTheme.px(16)
                    color: confirmDel ? SimpleTheme.tint(SimpleTheme.danger) : SimpleTheme.surfaceRaised
                    SIcon {
                        id: setIcon
                        anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(24); anchors.verticalCenter: parent.verticalCenter
                        name: setRow.ts && setRow.ts.downloading ? "download" : "map"; size: 40
                        color: setRow.ts && setRow.ts.downloading ? SimpleTheme.textLink : SimpleTheme.textPrimary
                    }
                    Column {
                        id: setCol
                        anchors.left: setIcon.right; anchors.leftMargin: SimpleTheme.px(20)
                        anchors.right: setBtns.left; anchors.rightMargin: SimpleTheme.px(16)
                        anchors.verticalCenter: parent.verticalCenter
                        SText { width: parent.width; text: setRow.ts ? setRow.ts.name : ""; size: 30; medium: true }
                        SText {
                            width: parent.width; wrapMode: Text.WordWrap; size: 24
                            color: setRow.confirmDel ? SimpleTheme.textDanger : setRow.ts && setRow.ts.downloading ? SimpleTheme.textLink : SimpleTheme.textSecondary
                            text: !setRow.ts ? ""
                                : setRow.confirmDel ? qsTr("Delete this map? This cannot be undone.")
                                : setRow.ts.deleting ? qsTr("Deleting…")
                                : setRow.ts.complete ? (Qt.formatDate(setRow.ts.creationDate, "yyyy-MM-dd") !== ""   // new sets get their date on the next load
                                                        ? qsTr("%1 · saved %2").arg(setRow.ts.savedTileSizeStr).arg(Qt.formatDate(setRow.ts.creationDate, "yyyy-MM-dd"))
                                                        : setRow.ts.savedTileSizeStr)
                                : setRow.ts.downloading ? qsTr("Downloading… %1 %").arg(setRow.pct)
                                : setRow.ts.errorCount > 0 ? qsTr("Stopped at %1 % · %2 tiles could not be downloaded").arg(setRow.pct).arg(setRow.ts.errorCountStr)
                                : qsTr("Paused at %1 %").arg(setRow.pct)
                        }
                    }
                    Row {
                        id: setBtns
                        anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(16); anchors.verticalCenter: parent.verticalCenter
                        spacing: SimpleTheme.px(12)
                        visible: !!setRow.ts && !setRow.ts.deleting
                        SButton { visible: !setRow.confirmDel && !!setRow.ts && setRow.ts.downloading; designHeight: 72; textSize: 26; text: qsTr("Cancel"); onClicked: setRow.ts.cancelDownloadTask() }
                        SButton { visible: !setRow.confirmDel && !!setRow.ts && !setRow.ts.downloading && !setRow.ts.complete; designHeight: 72; textSize: 26; text: qsTr("Resume"); onClicked: setRow.ts.resumeDownloadTask() }
                        SButton { visible: !setRow.confirmDel && !!setRow.ts && !setRow.ts.downloading; designHeight: 72; textSize: 26; kind: "danger"; icon: "trash"; text: qsTr("Delete"); onClicked: setRow.confirmDel = true }
                        SButton { visible: setRow.confirmDel; designHeight: 72; textSize: 26; text: qsTr("Keep"); onClicked: setRow.confirmDel = false }
                        SButton { visible: setRow.confirmDel; designHeight: 72; textSize: 26; kind: "danger"; icon: "trash"; text: qsTr("Delete"); onClicked: { setRow.confirmDel = false; maps.deleteSet(setRow.ts) } }
                    }
                }
            }

            // ---- flight zone data (decision 2026-11-15): GeoJSON file (ED-318 / Altitude Angel style) or Altitude Angel
            // online, through the existing FlightZoneManager. Changes are locked while the motors run (Figma G-01b rule).
            Item {
                id: zones
                width: parent.width; height: zoneCol.height
                readonly property var  _mgr:     mainWindow.flightZoneManager
                readonly property var  _fly:     QGroundControl.settingsManager.flyViewSettings
                readonly property bool _online:  _fly.dataType.rawValue === 1
                readonly property string _file:  String(_fly.filePath.rawValue)
                readonly property string _name:  baseName(_file).replace(/\.(geo)?json$/i, "")
                readonly property int  _count:   _mgr ? _mgr.polygons.count + _mgr.circles.count - _mgr.myZoneList.length : 0   // official zones only
                readonly property bool _armed:   !!page.vs && !!page.vs.vehicle && page.vs.vehicle.armed
                property string error: ""
                property string errorFile: ""
                property bool   confirmDel: false
                property int    _rev: 0             // re-read the file date after import / delete
                readonly property var  _date: { _rev; _count; return _mgr ? _mgr.zoneFileTime() : null }
                readonly property bool _hasFile: !_online && _file !== "" && !!_date && !isNaN(_date.getTime())
                function baseName(f) { f = String(f); return f.substring(Math.max(f.lastIndexOf("/"), f.lastIndexOf("\\")) + 1) }
                function chooseFile() { zoneFileDialog.openForLoad() }
                function setSource(online) { if (online !== _online) { _fly.dataType.rawValue = online ? 1 : 0; _mgr.reload(); _rev++ } }

                QGCFileDialog {
                    id: zoneFileDialog
                    title: qsTr("Choose a flight zone file")
                    folder: QGroundControl.settingsManager.appSettings.geoZoneSavePath
                    nameFilters: [qsTr("Zone files") + " (*.geojson *.json)"]   // pattern outside qsTr: ja used full-width brackets (cut V3-b)
                    selectExisting: true
                    onAcceptedForLoad: {
                        zones.error = zones._mgr.importZoneFile(file)
                        zones.errorFile = zones.baseName(file)
                        zones._rev++
                        close()
                    }
                }

                Column {
                    id: zoneCol
                    width: parent.width
                    spacing: SimpleTheme.px(16)
                    SText { text: qsTr("FLIGHT ZONE DATA"); size: 24; medium: true; color: SimpleTheme.textTertiary; topPadding: SimpleTheme.px(8) }
                    SSettingRow {
                        title: qsTr("Zone source")
                        sub: zones._online ? qsTr("Zones for the visible map area, downloaded while you move the map")
                                           : qsTr("A GeoJSON file (ED-318 or Altitude Angel format) saved in the app")
                        locked: zones._armed; lockReason: qsTr("Locked while the motors are running")
                        SSegmented {
                            designWidth: 420
                            model: [qsTr("File"), qsTr("Online")]
                            currentIndex: zones._online ? 1 : 0
                            onActivated: { zones.setSource(index === 1); currentIndex = Qt.binding(function() { return zones._online ? 1 : 0 }) }
                        }
                    }
                    // file in use
                    SSettingRow {
                        visible: zones._hasFile
                        title: zones._name
                        sub: qsTr("Updated %1 · %2 zones · %3").arg(zones._hasFile ? Qt.formatDate(zones._date, "yyyy-MM-dd") : "—").arg(zones._count)
                             .arg(mainWindow.simpleShowFlightZones ? qsTr("shown on map") : qsTr("hidden on map (Layers)"))
                        locked: zones._armed; lockReason: qsTr("Locked while the motors are running")
                        Row {
                            spacing: SimpleTheme.px(12)
                            SButton { visible: !zones.confirmDel; designHeight: 72; textSize: 26; icon: "folder"; text: qsTr("Replace"); onClicked: zones.chooseFile() }
                            SButton { visible: !zones.confirmDel; designHeight: 72; textSize: 26; kind: "danger"; icon: "trash"; text: qsTr("Delete"); onClicked: zones.confirmDel = true }
                            SButton { visible: zones.confirmDel; designHeight: 72; textSize: 26; text: qsTr("Keep"); onClicked: zones.confirmDel = false }
                            SButton { visible: zones.confirmDel; designHeight: 72; textSize: 26; kind: "danger"; icon: "trash"; text: qsTr("Delete")
                                      onClicked: { zones.confirmDel = false; zones._mgr.deleteZoneData(); zones._rev++ } }
                        }
                    }
                    // no file yet
                    SSettingRow {
                        visible: !zones._online && !zones._hasFile
                        title: qsTr("No flight zone file")
                        sub: qsTr("Import the zone file of the country where you fly. Zones are shown on the map and the app warns near them.")
                        locked: zones._armed; lockReason: qsTr("Locked while the motors are running")
                        SButton { designHeight: 72; textSize: 26; icon: "folder"; text: qsTr("Choose file"); onClicked: zones.chooseFile() }
                    }
                    // import failed (Figma S46: red row, the reason, nothing changed)
                    Rectangle {
                        visible: zones.error !== ""
                        width: parent.width; height: errCol.height + SimpleTheme.px(36)
                        radius: SimpleTheme.px(16); color: SimpleTheme.tint(SimpleTheme.danger)
                        border.width: SimpleTheme.px(2); border.color: SimpleTheme.danger
                        SIcon { x: SimpleTheme.px(24); anchors.verticalCenter: parent.verticalCenter; name: "warn"; size: 40; color: SimpleTheme.textDanger }
                        Column {
                            id: errCol
                            x: SimpleTheme.px(88); anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - SimpleTheme.px(88) - errBtn.width - SimpleTheme.px(44)
                            SText { text: qsTr("Import failed"); size: 28; medium: true }
                            SText { width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textDanger
                                    text: qsTr("%1: %2 Nothing was changed.").arg(zones.errorFile).arg(zones.error) }
                        }
                        SButton { id: errBtn; anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(20); anchors.verticalCenter: parent.verticalCenter
                                  designHeight: 72; textSize: 26; icon: "folder"; text: qsTr("Choose file"); enabled_: !zones._armed; onClicked: zones.chooseFile() }
                    }
                    // loading problem (file or online), e.g. no internet or the API key was refused
                    SText {
                        visible: !!zones._mgr && zones._mgr.zoneError !== ""
                        width: parent.width; wrapMode: Text.WordWrap; size: 24; color: SimpleTheme.textDanger
                        text: zones._mgr ? zones._mgr.zoneError : ""
                    }
                    // online
                    SSettingRow {
                        visible: zones._online
                        title: qsTr("Altitude Angel")
                        // own key (secure store) or the company key built into tagged CI builds (never shown)
                        readonly property bool _ownKey: String(zones._fly.onlineLicenseKey.rawValue) !== ""
                        sub: _ownKey ? qsTr("%1 zones in the visible map area · needs internet · your API key").arg(zones._count)
                           : zones._fly.builtInAltitudeAngelKey ? qsTr("%1 zones in the visible map area · needs internet · company key").arg(zones._count)
                           : qsTr("Enter an Altitude Angel API key to load the zones")
                        locked: zones._armed; lockReason: qsTr("Locked while the motors are running")
                        Row {
                            spacing: SimpleTheme.px(12)
                            STextField {
                                designWidth: 360; label: qsTr("API key"); password: true
                                placeholder: zones._fly.builtInAltitudeAngelKey ? qsTr("Company key") : ""
                                text: zones._fly.onlineLicenseKey.rawValue
                                onEdited: { zones._fly.onlineLicenseKey.rawValue = text; zones._mgr.reload() }
                            }
                            SButton { designHeight: 72; textSize: 26; text: qsTr("Reload"); onClicked: zones._mgr.reload() }
                        }
                    }
                    SSettingRow {
                        readonly property var _mine: zones._mgr ? zones._mgr.myZoneList : []
                        readonly property int _noEntry: { var n = 0; for (var i = 0; i < _mine.length; i++) if (_mine[i].noEntry) n++; return n }
                        title: qsTr("My zones")
                        sub: _mine.length === 0 ? qsTr("Zones you draw: do not enter or warn only")
                                                : qsTr("%1 zones you drew · %2 do not enter, %3 warn only").arg(_mine.length).arg(_noEntry).arg(_mine.length - _noEntry)
                        SButton { designHeight: 72; textSize: 26; icon: "pin"; text: qsTr("Edit on map"); onClicked: page.myZones = true }
                    }
                    // the classic GeoAwareness alarm distance (checklist class 16): how near a zone the in-flight warning starts
                    SSettingRow {
                        objectName: "zoneWarnDistance"
                        title: qsTr("Zone warning distance")
                        sub: qsTr("Warns when the drone comes closer than this to a flight restriction zone or one of your zones (at least 40 m)")
                        SStepper {
                            unit: "m"; step: 10; from: 40; to: 500
                            value: Math.max(40, Math.round(Number(zones._fly.alarmDistance.rawValue)))
                            onEdited: zones._fly.alarmDistance.rawValue = value
                        }
                    }
                }
            }
        }
    }

    // S46 › Download new area (full screen over the settings page)
    Loader {
        anchors.fill: parent
        z: 100
        active: page.mapDownload
        sourceComponent: Component { SimpleMapDownload { onCloseRequested: page.mapDownload = false } }
    }
    // S32 › My flight zones (full screen over the settings page)
    Loader {
        anchors.fill: parent
        z: 100
        active: page.myZones
        sourceComponent: Component { SimpleMyZones { vs: page.vs; onCloseRequested: page.myZones = false } }
    }
}
