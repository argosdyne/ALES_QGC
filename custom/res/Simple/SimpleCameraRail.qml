/****************************************************************************
 * AQGC Simple UI — v1.2 camera panel (Figma v1.2 S04 / S04-1): 264 px on the right under the status strip.
 * Collapsed: camera name, Photo / Video, shutter, Gimbal align, Settings, "Zoom · camera settings".
 * Expanded (S04-1): zoom − factor +, lens (streams), auto photos, exposure, grid lines, SD card, Collapse.
 * The settings logic is the S43 sheet's (settingsHelper = SimpleCameraSheet): one place for camera rules.
 ****************************************************************************/
import QtQuick 2.12
import QGroundControl 1.0
import QGroundControl.Vehicle 1.0
import "."

Rectangle {
    id: rail
    property var vehicle: null
    property bool blocked: false        // S49 waiting for video: photo and record are greyed
    property bool settingsOpen: false   // S43 camera settings sheet is open
    property bool expanded: false       // S04-1
    property var  settingsHelper: null  // SimpleCameraSheet (setAuto, stepEv, evFact, autoIndex)
    property real maxHeight: SimpleTheme.px(968)
    signal settingsClicked()
    readonly property var  _mgr:    vehicle ? vehicle.cameraManager : null
    readonly property var  _cam:    _mgr && _mgr.cameras.count > 0 ? _mgr.cameras.get(_mgr.currentCamera) : null
    readonly property bool _video:  _cam ? _cam.cameraMode === 1 : false
    readonly property bool _rec:    _cam ? _cam.videoStatus === 1 : false
    // SD card (bug #9553 / #316, Figma 99 Components "ui/CameraRail · state: No SD card"): same rule as the classic
    // photo/video control: a camera that reports storage shoots only with a ready card with free space. The camera
    // control refuses photo / record start without a card, so the panel says why instead of doing nothing.
    readonly property string _sdProblem: {
        if (!_cam || _cam.storageStatus === QGCCameraControl.STORAGE_NOT_SUPPORTED) return ""
        if (_cam.storageStatus === QGCCameraControl.STORAGE_EMPTY)       return qsTr("No SD card")
        if (_cam.storageStatus === QGCCameraControl.STORAGE_UNFORMATTED) return qsTr("SD card not formatted")
        if (_cam.storageStatus === QGCCameraControl.STORAGE_READY && _cam.storageFree === 0) return qsTr("SD card full")
        return ""
    }
    readonly property bool _canShoot: _sdProblem === ""
    // Photo feedback (Tuleap bug #27537): the shutter shows a red square while the camera reports a capture
    // (single or interval). Cameras that do not report it still flash for a moment after the tap.
    readonly property bool _capturing: !!_cam && !_video && (_cam.photoStatus === QGCCameraControl.PHOTO_CAPTURE_IN_PROGRESS
                                                            || _cam.photoStatus === QGCCameraControl.PHOTO_CAPTURE_INTERVAL_IN_PROGRESS)
    readonly property bool _interval: !!_cam && !_video && (_cam.photoStatus === QGCCameraControl.PHOTO_CAPTURE_INTERVAL_IDLE
                                                            || _cam.photoStatus === QGCCameraControl.PHOTO_CAPTURE_INTERVAL_IN_PROGRESS)
    property bool _flash: false
    Timer { id: flashTimer; interval: 400; onTriggered: rail._flash = false }
    // Gimbal align (Tuleap bug #27594): same order as the classic refresh icon (#315): R3 also resets the zoom
    function alignGimbal() {
        if (_cam && typeof _cam.resetGimbalAndZoom === "function") { _cam.resetGimbalAndZoom(); _cam.centerGimbal() }
        else if (_cam && typeof _cam.centerGimbal === "function") _cam.centerGimbal()
        else if (vehicle && vehicle.gimbalController) vehicle.gimbalController.centerGimbal()
        alignAnim.restart()
    }

    readonly property real _pad:   SimpleTheme.px(22)
    readonly property real _tileW: (width - 2 * _pad - SimpleTheme.px(6)) / 2

    width:  SimpleTheme.px(264)
    height: Math.min(content.height + SimpleTheme.px(16), maxHeight)
    radius: SimpleTheme.px(16)
    color:  SimpleTheme.withAlpha(SimpleTheme.surfaceGlass, 0.88)
    border.width: 1; border.color: SimpleTheme.lineSoft
    clip: true

    MouseArea { anchors.fill: parent }

    Flickable {
        anchors.fill: parent
        contentHeight: content.height + SimpleTheme.px(16)
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: content
            x: rail._pad; y: SimpleTheme.px(8)
            width: rail.width - 2 * rail._pad
            spacing: SimpleTheme.px(10)

            // header: camera name
            Item {
                width: parent.width; height: SimpleTheme.px(44)
                Row {
                    anchors.centerIn: parent
                    spacing: SimpleTheme.px(8)
                    SIcon { name: "camera"; size: 26; color: SimpleTheme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                    SText { text: rail._cam ? rail._cam.modelName : qsTr("Camera"); size: 20; bold: true
                            width: Math.min(implicitWidth, SimpleTheme.px(180)); elide: Text.ElideRight }
                }
            }
            Column {
                width: parent.width
                spacing: SimpleTheme.px(10)
                opacity: rail._cam && !rail.blocked ? 1 : 0.4

                // Photo / Video (selected = tint + green border)
                Row {
                    spacing: SimpleTheme.px(6)
                    Repeater {
                        model: [ { icon: "camera", text: qsTr("Photo") }, { icon: "video", text: qsTr("Video") } ]
                        Rectangle {
                            readonly property bool _sel: (index === 1) === rail._video
                            width: rail._tileW; height: SimpleTheme.px(96); radius: SimpleTheme.px(12)
                            color: _sel ? SimpleTheme.accentTint : SimpleTheme.surfaceRaised
                            border.width: _sel ? SimpleTheme.px(2) : 0; border.color: SimpleTheme.brandGreen
                            Column {
                                anchors.centerIn: parent
                                spacing: SimpleTheme.px(4)
                                SIcon { anchors.horizontalCenter: parent.horizontalCenter; name: modelData.icon; size: 36 }
                                SText { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.text; size: 18; bold: parent.parent._sel }
                            }
                            MouseArea {
                                anchors.fill: parent
                                enabled: !!rail._cam && !rail.blocked && (index === 1) !== rail._video
                                onClicked: rail._cam.toggleMode()
                            }
                        }
                    }
                }
                // Shutter
                Item {
                    width: parent.width; height: SimpleTheme.px(128)
                    Rectangle {
                        anchors.centerIn: parent
                        width: SimpleTheme.px(120); height: width; radius: width / 2
                        color: "transparent"
                        border.width: SimpleTheme.px(6); border.color: SimpleTheme.textPrimary
                        opacity: rail._canShoot || rail._rec ? 1 : 0.4      // stopping a recording is always allowed
                        Rectangle {
                            readonly property bool _busy: rail._rec || rail._capturing || rail._interval || rail._flash
                            anchors.centerIn: parent
                            width: _busy ? SimpleTheme.px(44) : SimpleTheme.px(94)
                            height: width
                            radius: _busy ? SimpleTheme.px(8) : width / 2
                            color: rail._video || _busy ? SimpleTheme.recording : SimpleTheme.textPrimary
                            Behavior on width { NumberAnimation { duration: 120 } }
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: !!rail._cam && !rail.blocked
                            onClicked: {
                                if (rail._rec) { rail._cam.stopVideo(); return }
                                if (rail._interval) { rail._cam.stopTakePhoto(); return }     // auto photos (S43): tap stops them
                                if (!rail._canShoot) { sdBlink.restart(); return }
                                if (!rail._video) { rail._cam.takePhoto(); rail._flash = true; flashTimer.restart() }
                                else rail._cam.startVideo()
                            }
                        }
                    }
                }
                SText {
                    id: sdLabel
                    visible: rail._sdProblem !== ""
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: rail._sdProblem
                    size: 18; medium: true; color: SimpleTheme.warn
                    SequentialAnimation {
                        id: sdBlink
                        loops: 2
                        NumberAnimation { target: sdLabel; property: "opacity"; to: 0.2; duration: 150 }
                        NumberAnimation { target: sdLabel; property: "opacity"; to: 1;   duration: 150 }
                    }
                }
            }
            // Gimbal align · Settings (S43 sheet)
            Row {
                spacing: SimpleTheme.px(6)
                Rectangle {
                    objectName: "gimbalAlign"
                    width: rail._tileW; height: SimpleTheme.px(96); radius: SimpleTheme.px(12)
                    color: gimbalMouse.pressed ? SimpleTheme.surfaceControl : SimpleTheme.surfaceRaised
                    opacity: gimbalMouse.enabled ? 1 : 0.4
                    Column {
                        anchors.centerIn: parent
                        spacing: SimpleTheme.px(2)
                        SIcon { anchors.horizontalCenter: parent.horizontalCenter; name: "gimbal"; size: 34
                                RotationAnimation on rotation { id: alignAnim; running: false; from: 0; to: 360; duration: 500 } }
                        SText { anchors.horizontalCenter: parent.horizontalCenter; text: qsTr("Align"); size: 18 }
                        SText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: !!rail.vehicle && rail.vehicle.gimbalData
                            text: visible ? Math.round(rail.vehicle.gimbalPitch) + "° · " + Math.round(rail.vehicle.gimbalYaw) + "°" : ""
                            size: 16; color: SimpleTheme.textTertiary
                        }
                    }
                    MouseArea { id: gimbalMouse; anchors.fill: parent; enabled: !!rail._cam || !!(rail.vehicle && rail.vehicle.gimbalData); onClicked: rail.alignGimbal() }
                }
                Rectangle {
                    objectName: "cameraSettings"
                    width: rail._tileW; height: SimpleTheme.px(96); radius: SimpleTheme.px(12)
                    color: rail.settingsOpen ? SimpleTheme.accentTint : setMouse.pressed ? SimpleTheme.surfaceControl : SimpleTheme.surfaceRaised
                    border.width: rail.settingsOpen ? SimpleTheme.px(2) : 0; border.color: SimpleTheme.brandGreen
                    Column {
                        anchors.centerIn: parent
                        spacing: SimpleTheme.px(4)
                        SIcon { anchors.horizontalCenter: parent.horizontalCenter; name: "sliders"; size: 34
                                color: rail.settingsOpen ? SimpleTheme.brandGreen : SimpleTheme.textPrimary }
                        SText { anchors.horizontalCenter: parent.horizontalCenter; text: qsTr("Settings"); size: 18
                                color: rail.settingsOpen ? SimpleTheme.brandGreen : SimpleTheme.textPrimary }
                    }
                    MouseArea { id: setMouse; anchors.fill: parent; onClicked: rail.settingsClicked() }
                }
            }

            //------------------------------------------------------------ S04-1 expanded
            Column {
                visible: rail.expanded
                width: parent.width
                spacing: SimpleTheme.px(10)
                readonly property var _h: rail.settingsHelper

                // Zoom: hold − / + , tap the factor to step 1× → 2× → 5× → 10×
                Rectangle {
                    visible: !!rail._cam && rail._cam.hasZoom
                    width: parent.width; height: SimpleTheme.px(84); radius: SimpleTheme.px(12)
                    color: SimpleTheme.surfaceRaised
                    SRoundIconButton { designWidth: 64; designHeight: 64; radius: SimpleTheme.px(12); iconSize: 30; icon: "minus"
                        anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(10); anchors.verticalCenter: parent.verticalCenter
                        MouseArea { anchors.fill: parent; onPressed: rail._cam.startZoom(-1); onReleased: rail._cam.stopZoom(); onCanceled: rail._cam.stopZoom() } }
                    SText {
                        anchors.centerIn: parent
                        text: rail._cam ? Number(rail._cam.zoomLevel).toFixed(1) + "×" : ""; size: 28; bold: true
                        MouseArea {
                            anchors.fill: parent; anchors.margins: -SimpleTheme.px(12)
                            onClicked: {
                                var steps = [1, 2, 5, 10], z = Number(rail._cam.zoomLevel), next = 1
                                for (var i = 0; i < steps.length; i++) if (steps[i] > z + 0.05) { next = steps[i]; break }
                                rail._cam.zoomLevel = next
                            }
                        }
                    }
                    SRoundIconButton { designWidth: 64; designHeight: 64; radius: SimpleTheme.px(12); iconSize: 30; icon: "plus"
                        anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(10); anchors.verticalCenter: parent.verticalCenter
                        MouseArea { anchors.fill: parent; onPressed: rail._cam.startZoom(1); onReleased: rail._cam.stopZoom(); onCanceled: rail._cam.stopZoom() } }
                }
                SText { visible: !!rail._cam; text: qsTr("Camera settings"); size: 18; bold: true; color: SimpleTheme.textSecondary }
                // Lens (streams of the camera: wide / zoom / thermal)
                Column {
                    visible: !!rail._cam && rail._cam.streamLabels.length > 1
                    width: parent.width; spacing: SimpleTheme.px(6)
                    SText { text: qsTr("Camera"); size: 16; color: SimpleTheme.textTertiary }
                    SSegmented { designWidth: 220; height: SimpleTheme.px(56); textSize: 18; model: rail._cam ? rail._cam.streamLabels : []
                                 currentIndex: rail._cam ? rail._cam.currentStream : 0; onActivated: rail._cam.currentStream = index }
                }
                // Auto photos (photo mode only)
                Column {
                    visible: !!rail._cam && !rail._video && !!parent._h
                    width: parent.width; spacing: SimpleTheme.px(6)
                    SText { text: qsTr("Auto photos"); size: 16; color: SimpleTheme.textTertiary }
                    SSegmented { designWidth: 220; height: SimpleTheme.px(56); textSize: 18; model: [qsTr("Off"), qsTr("2 s"), qsTr("5 s")]
                                 currentIndex: parent.parent._h ? parent.parent._h.autoIndex : 0; onActivated: parent.parent._h.setAuto(index) }
                }
                // Exposure (EV): name above, − value + below (the row is too narrow for a long name beside the buttons)
                Column {
                    readonly property var _h: parent._h
                    visible: !!_h && !!_h.evFact && !_h._thermal
                    width: parent.width; spacing: SimpleTheme.px(6)
                    SText { text: qsTr("EV"); size: 16; color: SimpleTheme.textTertiary }
                    Rectangle {
                        width: parent.width; height: SimpleTheme.px(64); radius: SimpleTheme.px(12); color: SimpleTheme.surfaceRaised
                        SRoundIconButton { designWidth: 52; designHeight: 52; radius: SimpleTheme.px(8); iconSize: 26; icon: "minus"
                            anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(6); anchors.verticalCenter: parent.verticalCenter
                            onClicked: parent.parent._h.stepEv(-1) }
                        SText { anchors.centerIn: parent; width: SimpleTheme.px(96); horizontalAlignment: Text.AlignHCenter
                                size: 20; bold: true; fitMin: 0.7; text: parent.parent._h && parent.parent._h.evFact ? parent.parent._h.evFact.enumStringValue : "—" }
                        SRoundIconButton { designWidth: 52; designHeight: 52; radius: SimpleTheme.px(8); iconSize: 26; icon: "plus"
                            anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(6); anchors.verticalCenter: parent.verticalCenter
                            onClicked: parent.parent._h.stepEv(1) }
                    }
                }
                // Grid lines
                Item {
                    readonly property var _grid: QGroundControl.settingsManager.videoSettings.gridLines
                    width: parent.width; height: SimpleTheme.px(56)
                    SText { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Grid lines"); size: 18; color: SimpleTheme.textSecondary }
                    SToggle { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                              checked: !!parent._grid.rawValue; onToggled: parent._grid.rawValue = checked }
                }
                // SD card
                Row {
                    visible: !!rail._cam && rail._cam.storageTotal > 0
                    spacing: SimpleTheme.px(8)
                    SText { text: qsTr("SD card"); size: 18; color: SimpleTheme.textSecondary }
                    SText { text: qsTr("%1 free").arg(rail._cam ? rail._cam.storageFreeStr : ""); size: 18; bold: true }
                }
            }

            // "Zoom · camera settings" / "Collapse"
            Rectangle {
                objectName: "cameraExpand"
                width: parent.width; height: SimpleTheme.px(44); radius: SimpleTheme.px(8)
                color: expMouse.pressed ? SimpleTheme.surfaceControl : SimpleTheme.surfaceRaised
                Row {
                    anchors.centerIn: parent
                    spacing: SimpleTheme.px(8)
                    SIcon { name: "chevron"; size: 22; rotation: rail.expanded ? -90 : 90; anchors.verticalCenter: parent.verticalCenter }
                    SText { text: rail.expanded ? qsTr("Collapse") : qsTr("Zoom · camera settings"); size: 18; medium: true
                            width: Math.min(implicitWidth, SimpleTheme.px(180)); fitMin: 0.8 }
                }
                MouseArea { id: expMouse; anchors.fill: parent; onClicked: rail.expanded = !rail.expanded }
            }
        }
    }
}
