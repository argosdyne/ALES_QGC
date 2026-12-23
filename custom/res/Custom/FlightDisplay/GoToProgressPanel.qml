import QtQuick                  2.12
import QtQuick.Layouts          1.12
import QtPositioning            5.3

import QGroundControl               1.0
import QGroundControl.Controls      1.0
import QGroundControl.Palette       1.0
import QGroundControl.ScreenTools   1.0

// G-04: telemetry and state for an already dispatched GoTo command.
Item {
    id: root

    property var mapControl
    property var vehicle
    property int altitudeMode: QGroundControl.AltitudeModeRelative

    readonly property real margin: ScreenTools.defaultFontPixelHeight / 2
    readonly property var units: QGroundControl.unitsConversion
    readonly property var targetCoordinate: mapControl ? mapControl.gotoProgressCoordinate : QtPositioning.coordinate()
    readonly property bool targetValid: targetCoordinate && targetCoordinate.isValid
    readonly property bool linkLost: vehicle && vehicle.vehicleLinkManager && vehicle.vehicleLinkManager.communicationLost
    readonly property real remainingDistance: vehicle && vehicle.coordinate.isValid && targetValid ?
                                                vehicle.coordinate.distanceTo(targetCoordinate) : NaN
    readonly property real currentAltitude: vehicle ? Number((altitudeMode === QGroundControl.AltitudeModeAbsolute ?
                                                               vehicle.altitudeAMSL : vehicle.altitudeRelative).rawValue) : NaN
    readonly property real groundSpeed: vehicle ? Number(vehicle.groundSpeed.rawValue) : NaN
    readonly property bool paused: mapControl && mapControl.gotoProgressPaused
    readonly property string termination: mapControl ? mapControl.gotoProgressTermination : ""
    readonly property bool terminating: termination.length > 0
    // The target altitude is AMSL (gotoProgressCoordinate), so compare with the AMSL altitude.
    readonly property real remainingVertical: vehicle && targetValid && isFinite(targetCoordinate.altitude) ?
                                              targetCoordinate.altitude - Number(vehicle.altitudeAMSL.rawValue) : 0
    // Same ETA model as the confirmation step, from the remaining distance and the current
    // speed, so it starts at the confirmed ETA and counts down.
    readonly property real etaSeconds: !paused && !terminating && mapControl && isFinite(remainingDistance) ?
                                      mapControl.gotoEtaSeconds(remainingDistance, remainingVertical, groundSpeed) : NaN
    // Keep the arrival decision and the circle drawn on the map in sync.
    readonly property real arrivalRadiusMeters: mapControl && isFinite(mapControl.gotoArrivalRadiusMeters) ?
                                               mapControl.gotoArrivalRadiusMeters : 2
    readonly property bool atTarget: isFinite(remainingDistance) && remainingDistance <= arrivalRadiusMeters
    readonly property bool hoverCandidate: !paused && !terminating && atTarget && vehicle && vehicle.flightMode === vehicle.gotoFlightMode &&
                                           isFinite(groundSpeed) && groundSpeed <= 0.3
    readonly property bool arrived: mapControl && mapControl.gotoArrivalConfirmed
    readonly property real nearestObstacleMeters: obstacleDistanceMeters()
    readonly property bool obstacleDetected: isFinite(nearestObstacleMeters) && nearestObstacleMeters <= 3
    // G-04: "pending" until the vehicle's ACK, "failed" without it (resend choice).
    readonly property string commandState: mapControl ? mapControl.gotoCommandState : ""
    readonly property bool commandPending: commandState === "pending"
    readonly property bool commandFailed: commandState === "failed"
    // GoTo ended before arrival by a flight mode change (toolbar, RC, failsafe)
    // or an RTL/Land command: CANCELLED result, closed after 5 s or with ✕.
    readonly property bool cancelled: mapControl && mapControl.gotoCancelled
    readonly property string cancelMode: mapControl ? mapControl.gotoCancelMode : ""
    readonly property string cancelSource: mapControl ? mapControl.gotoCancelSource : ""
    readonly property bool cancelModeIsRtl: vehicle && (cancelMode === vehicle.rtlFlightMode || cancelMode === vehicle.smartRTLFlightMode)
    readonly property bool cancelModeIsLand: vehicle && cancelMode === vehicle.landFlightMode
    readonly property bool cancelModeHolds: ["Loiter", "PosHold", "Position Hold", "Position", "Brake", "Hold"].indexOf(cancelMode) >= 0
    // Which message the toast above the panel shows. "accepted" and "arrived"
    // are shown for 5 s, then hidden; the others stay while they apply.
    readonly property string toastKind: cancelled ? "cancelled" : commandFailed ? "failed" :
                                        commandPending ? "pending" : arrived ? "arrived" : "accepted"
    property bool toastExpired: false
    readonly property string cancelToastText: qsTr("GoTo cancelled – flight mode changed to %1").arg(cancelMode)
    readonly property string cancelDetailText: {
        var how = cancelSource === "toolbar" ? qsTr("The flight mode was changed to %1 from the toolbar.").arg(cancelMode) :
                  cancelSource === "command" && cancelModeIsRtl ? qsTr("GoTo was ended by the Return command.") :
                  cancelSource === "command" && cancelModeIsLand ? qsTr("GoTo was ended by the Land command.") :
                  qsTr("The flight mode was changed to %1.").arg(cancelMode)
        var what = cancelModeIsRtl ? qsTr("The vehicle returns to launch.") :
                   cancelModeIsLand ? qsTr("The vehicle lands.") :
                   cancelModeHolds ? qsTr("The vehicle holds position.") :
                   qsTr("The vehicle flies in %1 mode.").arg(cancelMode)
        return how + " " + what
    }
    readonly property string status: termination === "rtl" ? qsTr("RTL command sent") :
                                     commandPending ? qsTr("Sending") :
                                     commandFailed ? qsTr("Not accepted") :
                                     termination === "land" ? qsTr("Landing command sent") :
                                     termination === "takeControl" ? qsTr("Control handed over") :
                                     arrived ? qsTr("Arrived") : paused ? qsTr("Paused") :
                                     (obstacleDetected && (!isFinite(groundSpeed) || groundSpeed <= 0.3) ? qsTr("Stopped by Obstacle") :
                                      (obstacleDetected && vehicle.objectAvoidance.enabled ? qsTr("Avoiding") : qsTr("Moving")))
    readonly property color statusColor: commandFailed && !terminating ? qgcPal.colorRed :
                                         status === qsTr("Arrived") ? qgcPal.colorGreen :
                                         status === qsTr("Paused") || terminating ? qgcPal.colorOrange :
                                         status === qsTr("Moving") ? qgcPal.colorBlue : qgcPal.colorOrange
    readonly property string obstacleResponse: vehicle && vehicle.objectAvoidance &&
                                                vehicle.objectAvoidance.available && vehicle.objectAvoidance.enabled ?
                                                qsTr("Level 1") : qsTr("Unavailable")

    readonly property var startCoordinate: mapControl ? mapControl.gotoProgressStartCoordinate : QtPositioning.coordinate()
    property int obstacleEventCount: 0
    property bool _obstacleWasDetected: false
    readonly property real tripDistance: startCoordinate && startCoordinate.isValid && targetValid ?
                                        startCoordinate.distanceTo(targetCoordinate) : NaN
    // Trip time from GoTo dispatch to arrival, kept by the map so reloading this panel does not reset it.
    property double _now: Date.now()
    property double _hoverCandidateSince: 0
    readonly property real elapsedSeconds: {
        var start = mapControl ? mapControl.gotoTripStartedAt : 0
        if (!(start > 0)) {
            return NaN
        }
        var end = arrived && mapControl.gotoArrivedAt > 0 ? mapControl.gotoArrivedAt : _now
        return Math.max(0, (end - start) / 1000)
    }
    // Preserve the last telemetry received before a link loss. Do not keep showing
    // live-looking values after the vehicle has stopped reporting.
    property real lastKnownRemainingDistance: NaN
    property real lastKnownAltitude: NaN
    property real lastKnownGroundSpeed: NaN
    property string lastKnownFlightMode: ""
    property double linkLostAt: 0
    property int linkLostSeconds: 0
    // All value labels use this same column, so their right edge never moves.
    readonly property real valueColumnWidth: ScreenTools.defaultFontPixelWidth * 9

    QGCPalette { id: qgcPal }

    Timer {
        interval: 2000
        repeat: false
        running: root.hoverCandidate && !root.arrived
        onTriggered: {
            if (root.hoverCandidate) {
                root.mapControl.confirmGotoArrival(root._hoverCandidateSince)
            }
        }
    }

    onHoverCandidateChanged: _hoverCandidateSince = hoverCandidate ? Date.now() : 0

    function restartToastTimeout() {
        toastExpired = false
        if (toastKind === "accepted" || toastKind === "arrived") {
            toastTimeout.restart()
        } else {
            toastTimeout.stop()
        }
    }

    onToastKindChanged: restartToastTimeout()

    Timer {
        id: toastTimeout
        interval: 5000
        repeat: false
        onTriggered: root.toastExpired = true
    }

    Timer {
        interval: 1000
        repeat: true
        running: !root.arrived
        triggeredOnStart: true
        onTriggered: root._now = Date.now()
    }

    Component.onCompleted: {
        restartToastTimeout()
        _hoverCandidateSince = hoverCandidate ? Date.now() : 0
        if (linkLost) {
            captureLastKnownTelemetry()
        }
        _obstacleWasDetected = obstacleDetected
        if (_obstacleWasDetected && vehicle && vehicle.objectAvoidance.enabled) {
            obstacleEventCount = 1
        }
    }

    onObstacleDetectedChanged: {
        if (obstacleDetected && !_obstacleWasDetected && vehicle && vehicle.objectAvoidance.enabled) {
            obstacleEventCount++
        }
        _obstacleWasDetected = obstacleDetected
    }

    onLinkLostChanged: {
        if (linkLost) {
            captureLastKnownTelemetry()
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.linkLost
        triggeredOnStart: true
        onTriggered: root.linkLostSeconds = root.linkLostAt > 0 ? Math.max(0, Math.floor((Date.now() - root.linkLostAt) / 1000)) : 0
    }

    function obstacleDistanceMeters() {
        if (!vehicle || !vehicle.objectAvoidance || !vehicle.objectAvoidance.available) {
            return NaN
        }
        var minimum = Number.POSITIVE_INFINITY
        var maximum = Number(vehicle.objectAvoidance.maxDistance)
        var distances = vehicle.objectAvoidance.distances
        for (var i = 0; i < distances.length; i++) {
            var distance = Number(distances[i])
            if (isFinite(distance) && distance >= 0 && distance < maximum) {
                minimum = Math.min(minimum, distance / 100.0)
            }
        }
        return minimum === Number.POSITIVE_INFINITY ? NaN : minimum
    }

    function formatCoordinate(coordinate) {
        var decimals = mapControl ? mapControl.gotoCoordinateDecimals : 6
        return coordinate.latitude.toFixed(decimals) + ", " + coordinate.longitude.toFixed(decimals)
    }

    function displayDistance(distance) {
        return isFinite(distance) ? Number(units.metersToAppSettingsHorizontalDistanceUnits(distance)).toFixed(0) + " " +
                                    units.appSettingsHorizontalDistanceUnitsString : "--"
    }

    function displayAltitude(altitude) {
        return isFinite(altitude) ? Number(units.metersToAppSettingsVerticalDistanceUnits(altitude)).toFixed(1) + " " +
                                    units.appSettingsVerticalDistanceUnitsString : "--"
    }

    function displayEta(seconds) {
        return mapControl ? mapControl.gotoEtaText(seconds) : "--:--"
    }

    function captureLastKnownTelemetry() {
        lastKnownRemainingDistance = remainingDistance
        lastKnownAltitude = currentAltitude
        lastKnownGroundSpeed = groundSpeed
        lastKnownFlightMode = vehicle ? vehicle.flightMode : ""
        linkLostAt = Date.now()
        linkLostSeconds = 0
    }

    function displayLastReceived(seconds) {
        return seconds < 60 ? qsTr("%1 s ago").arg(seconds) :
                              qsTr("%1 min ago").arg(Math.floor(seconds / 60))
    }

    implicitWidth: ScreenTools.defaultFontPixelWidth * 20
    implicitHeight: toastSlot.height + margin + panel.implicitHeight

    Rectangle {
        id: toast
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: toastSlot.height
        color: qgcPal.missionItemEditor
        // "GoTo command accepted" and the arrival message hide after 5 s; the
        // other messages stay while they apply. Hidden while the link is lost.
        visible: !root.linkLost && !root.toastExpired
        opacity: visible ? 1 : 0

        Behavior on opacity { NumberAnimation { duration: 180 } }

        // Message on the first row; the Resend/Cancel choice gets its own row
        // below it, so the buttons never squeeze the text or overflow the toast.
        ColumnLayout {
            id: toastContent
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: root.margin
            spacing: root.margin

            RowLayout {
                Layout.fillWidth: true
                spacing: root.margin

                Rectangle {
                    Layout.preferredWidth: ScreenTools.defaultFontPixelHeight * 1.5
                    Layout.preferredHeight: width
                    Layout.alignment: Qt.AlignVCenter
                    radius: width / 2
                    color: root.cancelled ? qgcPal.colorGrey :
                           root.commandFailed ? qgcPal.colorRed :
                           root.commandPending ? qgcPal.colorGrey :
                           root.arrived ? qgcPal.colorGreen : qgcPal.colorBlue
                }
                // "GoTo command accepted" only once the vehicle ACKed it (G-04).
                QGCLabel {
                    Layout.fillWidth: true
                    text: root.cancelled ? root.cancelToastText :
                          root.commandFailed ? root.mapControl.gotoCommandFailure :
                          root.commandPending ? qsTr("Sending GoTo command...") :
                          root.arrived ? qsTr("GoTo: arrived at target,\nhovering") : qsTr("GoTo command accepted")
                    color: qgcPal.primaryButtonText
                    wrapMode: Text.WordWrap
                }
            }

            // Resend choice on failure; never resent automatically. Hidden once
            // the GoTo is ending (RTL/Land/takeover), so a resend cannot
            // override a failsafe.
            RowLayout {
                Layout.fillWidth: true
                visible: root.commandFailed && !root.terminating && !root.cancelled
                spacing: root.margin

                QGCButton {
                    Layout.fillWidth: true
                    text: qsTr("Resend")
                    primary: true
                    onClicked: root.mapControl.resendGotoCommand()
                }
                QGCButton {
                    Layout.fillWidth: true
                    text: qsTr("Cancel")
                    onClicked: root.mapControl.cancelGotoCommand()
                }
            }
        }
    }

    Item {
        id: toastSlot
        anchors.left: parent.left
        anchors.right: parent.right
        // At least three lines, taller when the Resend/Cancel row is shown. The
        // space is kept while the toast is hidden (timed out or link lost), so
        // the panel below never moves.
        height: Math.max(ScreenTools.defaultFontPixelHeight * 3, toastContent.implicitHeight + root.margin * 2)
    }

    Rectangle {
        id: panel
        anchors.top: toastSlot.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        implicitHeight: (root.linkLost ? linkLostContent.implicitHeight :
                         root.cancelled ? cancelledContent.implicitHeight :
                         root.arrived ? arrivedContent.implicitHeight : panelContent.implicitHeight) + root.margin * 2
        color: qgcPal.windowShadeDark
        radius: ScreenTools.defaultFontPixelWidth / 3
        DeadMouseArea { anchors.fill: parent }

        ColumnLayout {
            id: panelContent
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.margin
            spacing: root.margin
            visible: !root.arrived && !root.linkLost && !root.cancelled

            RowLayout {
                Layout.fillWidth: true

                QGCLabel {
                    text: qsTr("GoTo")
                    font.pointSize: ScreenTools.mediumFontPointSize
                    color: qgcPal.primaryButtonText
                }
                Item { Layout.fillWidth: true }
                Rectangle {
                    Layout.preferredWidth: statusPill.implicitWidth + root.margin * 2
                    Layout.preferredHeight: statusPill.implicitHeight + root.margin / 2
                    radius: height / 2
                    color: root.statusColor
                    QGCLabel {
                        id: statusPill
                        anchors.centerIn: parent
                        text: root.status.toUpperCase()
                        color: qgcPal.primaryButtonText
                        font.bold: true
                        font.pointSize: ScreenTools.smallFontPointSize
                    }
                }
            }

            QGCLabel {
                Layout.fillWidth: true
                // The vehicle's real flight mode (Guided once the GoTo is accepted).
                text: vehicle ? vehicle.flightMode : qsTr("Vehicle unavailable")
                color: qgcPal.buttonText
                opacity: 0.65
                font.pointSize: ScreenTools.smallFontPointSize
            }
            Rectangle { Layout.fillWidth: true; height: 1; color: qgcPal.text; opacity: 0.18 }

            QGCLabel {
                text: qsTr("PROGRESS")
                color: qgcPal.buttonText
                opacity: 0.65
                font.bold: true
                font.pointSize: ScreenTools.smallFontPointSize
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: root.margin
                rowSpacing: root.margin / 3

                QGCLabel { Layout.fillWidth: true; text: qsTr("Remaining"); color: qgcPal.buttonText; opacity: 0.65 }
                QGCLabel { Layout.preferredWidth: root.valueColumnWidth; Layout.minimumWidth: root.valueColumnWidth; Layout.maximumWidth: root.valueColumnWidth; horizontalAlignment: Text.AlignRight; text: root.displayDistance(root.remainingDistance); font.bold: true }
                Rectangle {
                    Layout.columnSpan: 2
                    Layout.fillWidth: true
                    height: ScreenTools.defaultFontPixelHeight / 3
                    color: qgcPal.text
                    opacity: 0.8
                    Rectangle {
                        width: parent.width * (isFinite(root.remainingDistance) && isFinite(root.tripDistance) && root.tripDistance > 0 ?
                                                   Math.max(0, Math.min(1, 1 - root.remainingDistance / root.tripDistance)) : 0)
                        height: parent.height
                        color: qgcPal.colorBlue
                    }
                }
                QGCLabel { Layout.fillWidth: true; text: qsTr("ETA"); color: qgcPal.buttonText; opacity: 0.65 }
                QGCLabel { Layout.preferredWidth: root.valueColumnWidth; Layout.minimumWidth: root.valueColumnWidth; Layout.maximumWidth: root.valueColumnWidth; horizontalAlignment: Text.AlignRight; text: root.displayEta(root.etaSeconds); font.bold: true }
                QGCLabel { Layout.fillWidth: true; text: qsTr("Ground speed"); color: qgcPal.buttonText; opacity: 0.65 }
                QGCLabel { Layout.preferredWidth: root.valueColumnWidth; Layout.minimumWidth: root.valueColumnWidth; Layout.maximumWidth: root.valueColumnWidth; horizontalAlignment: Text.AlignRight; text: isFinite(root.groundSpeed) ? root.groundSpeed.toFixed(1) + " m/s" : "--"; font.bold: true }
                QGCLabel {
                    Layout.fillWidth: true
                    text: qsTr("Altitude (%1)").arg(QGroundControl.altitudeModeShortDescription(root.altitudeMode))
                    color: qgcPal.buttonText
                    opacity: 0.65
                }
                QGCLabel { Layout.preferredWidth: root.valueColumnWidth; Layout.minimumWidth: root.valueColumnWidth; Layout.maximumWidth: root.valueColumnWidth; horizontalAlignment: Text.AlignRight; text: root.displayAltitude(root.currentAltitude); font.bold: true }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: qgcPal.text; opacity: 0.18 }
            QGCLabel {
                text: qsTr("TARGET")
                color: qgcPal.buttonText
                opacity: 0.65
                font.bold: true
                font.pointSize: ScreenTools.smallFontPointSize
            }
            QGCLabel {
                Layout.fillWidth: true
                text: root.targetValid ? root.formatCoordinate(root.targetCoordinate) : "--"
                elide: Text.ElideRight
            }
            RowLayout {
                Layout.fillWidth: true
                QGCLabel { text: qsTr("Obstacle response"); color: qgcPal.buttonText; opacity: 0.65 }
                Item { Layout.fillWidth: true }
                QGCLabel {
                    Layout.preferredWidth: root.valueColumnWidth
                    Layout.minimumWidth: root.valueColumnWidth
                    Layout.maximumWidth: root.valueColumnWidth
                    horizontalAlignment: Text.AlignRight
                    text: root.obstacleResponse
                    color: root.obstacleResponse === qsTr("Unavailable") ? qgcPal.warningText : qgcPal.colorGreen
                    font.bold: true
                }
            }
            QGCLabel {
                Layout.fillWidth: true
                text: root.arrived ? qsTr("Arrival confirmed. The vehicle is hovering at the target.") :
                      root.paused ? qsTr("Paused. Use Continue GoTo to resume from the current position.") :
                      qsTr("Tap the map to change the target (confirm again).")
                color: qgcPal.buttonText
                opacity: 0.65
                wrapMode: Text.WordWrap
                font.pointSize: ScreenTools.smallFontPointSize
            }
        }

        ColumnLayout {
            id: arrivedContent
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.margin
            spacing: root.margin
            visible: root.arrived && !root.linkLost && !root.cancelled

            RowLayout {
                Layout.fillWidth: true
                QGCLabel {
                    text: qsTr("GoTo")
                    font.pointSize: ScreenTools.mediumFontPointSize
                    color: qgcPal.primaryButtonText
                }
                Item { Layout.fillWidth: true }
                Rectangle {
                    Layout.preferredWidth: arrivedPill.implicitWidth + root.margin * 2
                    Layout.preferredHeight: arrivedPill.implicitHeight + root.margin / 2
                    radius: height / 2
                    color: qgcPal.colorGreen
                    QGCLabel {
                        id: arrivedPill
                        anchors.centerIn: parent
                        text: qsTr("ARRIVED")
                        color: qgcPal.primaryButtonText
                        font.bold: true
                        font.pointSize: ScreenTools.smallFontPointSize
                    }
                }
                // Close the arrival result (the vehicle keeps hovering at the target).
                QGCColoredImage {
                    Layout.preferredWidth: ScreenTools.defaultFontPixelHeight
                    Layout.preferredHeight: ScreenTools.defaultFontPixelHeight
                    Layout.leftMargin: root.margin / 2
                    Layout.alignment: Qt.AlignVCenter
                    sourceSize.height: height
                    source: "/res/XDelete.svg"
                    fillMode: Image.PreserveAspectFit
                    color: qgcPal.primaryButtonText

                    QGCMouseArea {
                        fillItem: parent
                        onClicked: root.mapControl.clearGotoProgress()
                    }
                }
            }
            QGCLabel {
                Layout.fillWidth: true
                text: vehicle ? vehicle.flightMode : ""
                color: qgcPal.buttonText
                opacity: 0.65
                font.pointSize: ScreenTools.smallFontPointSize
            }
            Rectangle { Layout.fillWidth: true; height: 1; color: qgcPal.text; opacity: 0.18 }
            QGCLabel {
                text: qsTr("RESULT")
                color: qgcPal.buttonText
                opacity: 0.65
                font.bold: true
                font.pointSize: ScreenTools.smallFontPointSize
            }
            QGCLabel {
                Layout.fillWidth: true
                text: root.targetValid ? root.formatCoordinate(root.targetCoordinate) : "--"
                elide: Text.ElideRight
            }
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: root.margin
                rowSpacing: root.margin / 3
                QGCLabel { Layout.fillWidth: true; text: qsTr("Altitude (%1)").arg(QGroundControl.altitudeModeShortDescription(root.altitudeMode)); color: qgcPal.buttonText; opacity: 0.65 }
                QGCLabel { Layout.preferredWidth: root.valueColumnWidth; Layout.minimumWidth: root.valueColumnWidth; Layout.maximumWidth: root.valueColumnWidth; horizontalAlignment: Text.AlignRight; text: root.displayAltitude(root.currentAltitude); font.bold: true }
                QGCLabel { Layout.fillWidth: true; text: qsTr("Trip"); color: qgcPal.buttonText; opacity: 0.65 }
                QGCLabel { Layout.preferredWidth: root.valueColumnWidth; Layout.minimumWidth: root.valueColumnWidth; Layout.maximumWidth: root.valueColumnWidth; horizontalAlignment: Text.AlignRight; text: root.displayDistance(root.tripDistance) + " · " + root.displayEta(root.elapsedSeconds); font.bold: true }
                QGCLabel { Layout.fillWidth: true; text: qsTr("Obstacle events"); color: qgcPal.buttonText; opacity: 0.65 }
                QGCLabel {
                    Layout.preferredWidth: root.valueColumnWidth
                    Layout.minimumWidth: root.valueColumnWidth
                    Layout.maximumWidth: root.valueColumnWidth
                    horizontalAlignment: Text.AlignRight
                    text: root.obstacleEventCount > 0 ? qsTr("%1 (avoided)").arg(root.obstacleEventCount) : qsTr("None")
                    color: root.obstacleEventCount > 0 ? qgcPal.colorOrange : qgcPal.buttonText
                    font.bold: true
                }
            }
            QGCLabel {
                Layout.fillWidth: true
                text: qsTr("The vehicle holds position. Tap the map to choose the next target.")
                color: qgcPal.buttonText
                opacity: 0.65
                wrapMode: Text.WordWrap
                font.pointSize: ScreenTools.smallFontPointSize
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: root.margin
                QGCButton {
                    Layout.fillWidth: true
                    text: qsTr("Return")
                    onClicked: globals.guidedControllerFlyView.confirmAction(globals.guidedControllerFlyView.actionRTL)
                }
                QGCButton {
                    Layout.fillWidth: true
                    text: qsTr("Land")
                    onClicked: globals.guidedControllerFlyView.confirmAction(globals.guidedControllerFlyView.actionLand)
                }
            }
        }

        ColumnLayout {
            id: cancelledContent
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.margin
            spacing: root.margin
            visible: root.cancelled && !root.linkLost

            RowLayout {
                Layout.fillWidth: true
                spacing: root.margin

                QGCLabel {
                    text: qsTr("GoTo")
                    font.pointSize: ScreenTools.mediumFontPointSize
                    color: qgcPal.primaryButtonText
                }
                Item { Layout.fillWidth: true }
                Rectangle {
                    Layout.preferredWidth: cancelledPill.implicitWidth + root.margin * 2
                    Layout.preferredHeight: cancelledPill.implicitHeight + root.margin / 2
                    radius: height / 2
                    color: qgcPal.window
                    border.color: qgcPal.buttonText
                    border.width: 1
                    QGCLabel {
                        id: cancelledPill
                        anchors.centerIn: parent
                        text: qsTr("CANCELLED")
                        color: qgcPal.primaryButtonText
                        font.bold: true
                        font.pointSize: ScreenTools.smallFontPointSize
                    }
                }
                // Close now instead of waiting for the 5 s timeout. Same close
                // icon as the guided action confirmation (no font glyph needed).
                QGCColoredImage {
                    Layout.preferredWidth: ScreenTools.defaultFontPixelHeight
                    Layout.preferredHeight: ScreenTools.defaultFontPixelHeight
                    Layout.alignment: Qt.AlignVCenter
                    sourceSize.height: height
                    source: "/res/XDelete.svg"
                    fillMode: Image.PreserveAspectFit
                    color: qgcPal.primaryButtonText

                    QGCMouseArea {
                        fillItem: parent
                        onClicked: root.mapControl.closeGotoCancelled()
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: cancelledInfo.implicitHeight + root.margin * 2
                color: qgcPal.windowShadeDark
                border.color: qgcPal.colorBlue
                border.width: 1
                radius: ScreenTools.defaultFontPixelWidth / 3

                ColumnLayout {
                    id: cancelledInfo
                    anchors.fill: parent
                    anchors.margins: root.margin
                    spacing: root.margin / 3
                    QGCLabel {
                        Layout.fillWidth: true
                        text: qsTr("GoTo cancelled")
                        color: qgcPal.colorBlue
                        font.bold: true
                    }
                    QGCLabel {
                        Layout.fillWidth: true
                        text: root.cancelDetailText
                        color: qgcPal.primaryButtonText
                        wrapMode: Text.WordWrap
                        font.pointSize: ScreenTools.smallFontPointSize
                    }
                }
            }

            QGCLabel {
                text: qsTr("RESULT")
                color: qgcPal.buttonText
                opacity: 0.65
                font.bold: true
                font.pointSize: ScreenTools.smallFontPointSize
            }
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: root.margin
                rowSpacing: root.margin / 3
                QGCLabel { Layout.fillWidth: true; text: qsTr("Flown"); color: qgcPal.buttonText; opacity: 0.65 }
                QGCLabel {
                    horizontalAlignment: Text.AlignRight
                    text: root.mapControl ? root.displayDistance(root.mapControl.gotoCancelFlownMeters) + " · " +
                                            root.displayEta(root.mapControl.gotoCancelSeconds) : "--"
                    font.bold: true
                }
                QGCLabel { Layout.fillWidth: true; text: qsTr("Not reached"); color: qgcPal.buttonText; opacity: 0.65 }
                QGCLabel {
                    horizontalAlignment: Text.AlignRight
                    text: root.mapControl ? root.displayDistance(root.mapControl.gotoCancelRemainingMeters) : "--"
                    font.bold: true
                }
            }
            QGCLabel {
                Layout.fillWidth: true
                text: qsTr("This panel closes automatically after 5 s.")
                color: qgcPal.buttonText
                opacity: 0.65
                wrapMode: Text.WordWrap
                font.pointSize: ScreenTools.smallFontPointSize
            }
        }

        // Keep this within the same GoTo progress panel so its placement and width
        // remain identical while telemetry is unavailable.
        ColumnLayout {
            id: linkLostContent
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.margin
            spacing: root.margin
            visible: root.linkLost

            RowLayout {
                Layout.fillWidth: true

                QGCLabel {
                    text: qsTr("GoTo")
                    font.pointSize: ScreenTools.mediumFontPointSize
                    color: qgcPal.primaryButtonText
                }
                Item { Layout.fillWidth: true }
                Rectangle {
                    Layout.preferredWidth: noLinkPill.implicitWidth + root.margin * 2
                    Layout.preferredHeight: noLinkPill.implicitHeight + root.margin / 2
                    radius: height / 2
                    color: qgcPal.window
                    border.color: qgcPal.colorRed
                    border.width: 1
                    QGCLabel {
                        id: noLinkPill
                        anchors.centerIn: parent
                        text: qsTr("NO LINK")
                        color: qgcPal.colorRed
                        font.bold: true
                        font.pointSize: ScreenTools.smallFontPointSize
                    }
                }
            }

            QGCLabel {
                Layout.fillWidth: true
                text: qsTr("Last known mode: %1").arg(root.lastKnownFlightMode.length ? root.lastKnownFlightMode : qsTr("Unknown"))
                color: qgcPal.buttonText
                opacity: 0.65
                font.pointSize: ScreenTools.smallFontPointSize
            }
            Rectangle { Layout.fillWidth: true; height: 1; color: qgcPal.text; opacity: 0.18 }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: linkLossWarning.implicitHeight + root.margin * 2
                color: qgcPal.windowShadeDark
                border.color: qgcPal.colorRed
                border.width: 1
                radius: ScreenTools.defaultFontPixelWidth / 3

                ColumnLayout {
                    id: linkLossWarning
                    anchors.fill: parent
                    anchors.margins: root.margin
                    spacing: root.margin / 3
                    QGCLabel {
                        Layout.fillWidth: true
                        text: qsTr("Communication lost")
                        color: qgcPal.colorRed
                        font.bold: true
                    }
                    QGCLabel {
                        Layout.fillWidth: true
                        text: qsTr("The flight controller will apply its configured data-link-loss failsafe. GoTo commands are unavailable until the link is restored.")
                        color: qgcPal.primaryButtonText
                        wrapMode: Text.WordWrap
                        font.pointSize: ScreenTools.smallFontPointSize
                    }
                }
            }

            QGCLabel {
                text: qsTr("LAST RECEIVED · %1").arg(root.displayLastReceived(root.linkLostSeconds).toUpperCase())
                color: qgcPal.buttonText
                opacity: 0.65
                font.bold: true
                font.pointSize: ScreenTools.smallFontPointSize
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: root.margin
                rowSpacing: root.margin / 3
                QGCLabel { Layout.fillWidth: true; text: qsTr("Remaining"); color: qgcPal.buttonText; opacity: 0.65 }
                QGCLabel { Layout.preferredWidth: root.valueColumnWidth; Layout.minimumWidth: root.valueColumnWidth; Layout.maximumWidth: root.valueColumnWidth; horizontalAlignment: Text.AlignRight; text: root.displayDistance(root.lastKnownRemainingDistance); font.bold: true; color: qgcPal.buttonText; opacity: 0.65 }
                QGCLabel { Layout.fillWidth: true; text: qsTr("Altitude (%1)").arg(QGroundControl.altitudeModeShortDescription(root.altitudeMode)); color: qgcPal.buttonText; opacity: 0.65 }
                QGCLabel { Layout.preferredWidth: root.valueColumnWidth; Layout.minimumWidth: root.valueColumnWidth; Layout.maximumWidth: root.valueColumnWidth; horizontalAlignment: Text.AlignRight; text: root.displayAltitude(root.lastKnownAltitude); font.bold: true; color: qgcPal.buttonText; opacity: 0.65 }
                QGCLabel { Layout.fillWidth: true; text: qsTr("Ground speed"); color: qgcPal.buttonText; opacity: 0.65 }
                QGCLabel { Layout.preferredWidth: root.valueColumnWidth; Layout.minimumWidth: root.valueColumnWidth; Layout.maximumWidth: root.valueColumnWidth; horizontalAlignment: Text.AlignRight; text: isFinite(root.lastKnownGroundSpeed) ? root.lastKnownGroundSpeed.toFixed(1) + " m/s" : "--"; font.bold: true; color: qgcPal.buttonText; opacity: 0.65 }
            }

            QGCLabel {
                Layout.fillWidth: true
                text: qsTr("Values update again when the link is restored.")
                color: qgcPal.buttonText
                opacity: 0.65
                wrapMode: Text.WordWrap
                font.pointSize: ScreenTools.smallFontPointSize
            }
        }
    }
}
