import QtQuick                  2.12
import QtQuick.Layouts          1.12
import QtPositioning            5.3

import QGroundControl               1.0
import QGroundControl.Controls      1.0
import QGroundControl.Palette       1.0
import QGroundControl.ScreenTools   1.0

// Editing never sends commands. A separate confirmation must be completed to execute.
Item {
    id: root
    property var mapControl
    property var vehicle
    property int altitudeMode: QGroundControl.AltitudeModeRelative
    property bool altitudeEdited: false
    property bool _updatingAltitude: false
    property bool _validationReady: false
    readonly property real enteredLatitude: parseNumber(latitudeField.text)
    readonly property real enteredLongitude: parseNumber(longitudeField.text)
    readonly property bool coordinatesValid: isFinite(enteredLatitude) && enteredLatitude >= -90 && enteredLatitude <= 90 &&
        isFinite(enteredLongitude) && enteredLongitude >= -180 && enteredLongitude <= 180
    readonly property string latitudeError: !isFinite(enteredLatitude) || enteredLatitude < -90 || enteredLatitude > 90 ?
        qsTr("Latitude must be between -90 and 90.") : ""
    readonly property string longitudeError: !isFinite(enteredLongitude) || enteredLongitude < -180 || enteredLongitude > 180 ?
        qsTr("Longitude must be between -180 and 180.") : ""
    readonly property string coordinateError: latitudeError || longitudeError
    enabled: !mapControl || !mapControl.gotoConfirmationPending
    readonly property real margin: ScreenTools.defaultFontPixelHeight / 2
    readonly property color validationColor: "#c74946"
    readonly property var units: QGroundControl.unitsConversion
    readonly property string altitudeUnits: units.appSettingsVerticalDistanceUnitsString
    readonly property bool altitudeSupported: altitudeMode === QGroundControl.AltitudeModeRelative || altitudeMode === QGroundControl.AltitudeModeAbsolute
    readonly property real currentAltitude: !vehicle || !altitudeSupported ? NaN :
        Number((altitudeMode === QGroundControl.AltitudeModeAbsolute ? vehicle.altitudeAMSL : vehicle.altitudeRelative).rawValue)
    readonly property real targetAltitude: parseNumber(altitudeField.text)
    readonly property real targetAltitudeMeters: isFinite(targetAltitude) ? Number(units.appSettingsVerticalDistanceUnitsToMeters(targetAltitude)) : NaN
    readonly property var targetCoordinate: coordinatesValid ? QtPositioning.coordinate(enteredLatitude, enteredLongitude) : QtPositioning.coordinate()
    // All execution rules are owned by FlyViewMap so this form, map tap,
    // marker drag and dispatch use precisely the same current state.
    readonly property var gotoValidation: mapControl && coordinatesValid ?
                                              mapControl.validateGotoTarget(targetCoordinate, targetAltitudeMeters, altitudeMode) : null
    readonly property real distanceMeters: gotoValidation ? gotoValidation.distanceMeters : NaN
    readonly property real homeAltitudeAMSL: gotoValidation ? gotoValidation.homeAltitudeAMSL : NaN
    readonly property real targetAMSL: gotoValidation ? gotoValidation.targetAMSL : NaN
    readonly property real minimumAltitudeMeters: gotoValidation ? gotoValidation.minimumAltitudeMeters : NaN
    readonly property real maximumAltitudeMeters: gotoValidation ? gotoValidation.maximumAltitudeMeters : NaN
    readonly property string altitudeError: {
        if (!isFinite(targetAltitudeMeters)) {
            return qsTr("Enter a valid target altitude.")
        }
        if (!altitudeSupported) {
            return qsTr("Current altitude is unavailable.")
        }
        if (!gotoValidation) {
            return ""
        }
        if (gotoValidation.code === "current-altitude" || gotoValidation.code === "altitude-reference") {
            return gotoValidation.reason
        }
        if (gotoValidation.code === "altitude-range") {
            return qsTr("Altitude must be between %1 and %2 %3 - %4.")
                .arg(Number(units.metersToAppSettingsVerticalDistanceUnits(minimumAltitudeMeters)).toFixed(1))
                .arg(Number(units.metersToAppSettingsVerticalDistanceUnits(maximumAltitudeMeters)).toFixed(1))
                .arg(altitudeUnits).arg(QGroundControl.altitudeModeShortDescription(altitudeMode))
        }
        return ""
    }
    readonly property string distanceError: {
        if (!coordinatesValid || !gotoValidation) {
            return ""
        }
        if (gotoValidation.code === "current-position") {
            return gotoValidation.reason
        }
        if (gotoValidation.code === "distance") {
            return qsTr("Target exceeds the maximum GoTo distance (%1 %2).")
                .arg(Number(units.metersToAppSettingsHorizontalDistanceUnits(QGroundControl.settingsManager.flyViewSettings.maxGoToLocationDistance.rawValue)).toFixed(0))
                .arg(units.appSettingsHorizontalDistanceUnitsString)
        }
        return ""
    }
    readonly property string geoFenceError: gotoValidation && gotoValidation.code === "geofence" ? gotoValidation.reason : ""
    readonly property bool targetValid: coordinatesValid && altitudeError === "" && distanceError === "" && geoFenceError === "" && isFinite(distanceMeters)
    readonly property bool flightConditionsMet: gotoValidation ? gotoValidation.ok : false
    readonly property bool canExecute: coordinatesValid && flightConditionsMet
    readonly property string executionBlockReason: gotoValidation ? gotoValidation.reason : ""

    QGCPalette { id: qgcPal; colorGroupEnabled: root.enabled }

    function parseNumber(text) {
        var value = text.trim()
        return /^[-+]?(?:\d+(?:\.\d*)?|\.\d+)$/.test(value) ? Number(value) : NaN
    }

    function initializeAltitude() {
        // Reopened after a blocked slide confirmation: put back the target altitude
        // the operator chose (once), instead of the current altitude.
        if (!altitudeEdited && mapControl && isFinite(mapControl.gotoDraftAltitudeMeters)) {
            _updatingAltitude = true
            altitudeField.text = Number(units.metersToAppSettingsVerticalDistanceUnits(mapControl.gotoDraftAltitudeMeters)).toFixed(1)
            _updatingAltitude = false
            altitudeEdited = true
            mapControl.gotoDraftAltitudeMeters = NaN
            return
        }
        if (!altitudeEdited) {
            _updatingAltitude = true
            altitudeField.text = isFinite(currentAltitude) ? Number(units.metersToAppSettingsVerticalDistanceUnits(currentAltitude)).toFixed(1) : ""
            _updatingAltitude = false
        }
    }

    function updateCoordinateFields() {
        var coordinate = mapControl ? mapControl.gotoDraftCoordinate : null
        if (coordinate && coordinate.isValid) {
            latitudeField.text = coordinate.latitude.toFixed(mapControl.gotoCoordinateDecimals)
            longitudeField.text = coordinate.longitude.toFixed(mapControl.gotoCoordinateDecimals)
        }
    }

    function applyCoordinates(panToTarget) {
        if (!coordinatesValid) {
            return false
        }
        mapControl.setGotoDraftCoordinate(QtPositioning.coordinate(enteredLatitude, enteredLongitude), panToTarget === undefined ? true : panToTarget)
        return true
    }

    function requestGotoConfirmation() {
        if (!canExecute) {
            if (coordinatesValid) {
                updateExecutionWarning()
            }
            return
        }
        if (!applyCoordinates(false)) {
            return
        }

        var target = mapControl.gotoDraftCoordinate
        var controller = globals.guidedControllerFlyView
        controller.confirmAction(controller.actionGoto, {
            coordinate: QtPositioning.coordinate(target.latitude, target.longitude, targetAMSL),
            vehicle: vehicle,
            map: mapControl,
            // Lets a blocked final check reopen this window (GuidedActionsController).
            source: "coordinates",
            altitudeMode: altitudeMode,
            altitudeText: targetAltitude + " " + altitudeUnits,
            targetAltitudeMeters: targetAltitudeMeters,
            minimumTargetAltitudeMeters: minimumAltitudeMeters,
            maximumTargetAltitudeMeters: maximumAltitudeMeters,
            homeAltitudeAMSL: homeAltitudeAMSL,
            // Same ETA model as the GoTo progress panel.
            gotoSummary: mapControl.gotoConfirmationSummary(distanceMeters, mapControl.gotoVerticalMeters(targetAltitudeMeters, altitudeMode))
        })
        mapControl.hideGotoTargetEditorForConfirmation()
    }

    function updateExecutionWarning() {
        if (!_validationReady || !mapControl) {
            return
        }
        // This window shows every block reason itself (red text under the fields
        // or below them) and disables Go, so it raises no GoTo critical message.
        // Only clear one left over from the map.
        mapControl.clearGotoRejection()
    }

    // A block reason that no field shows (battery, GPS, link, ...), so the
    // operator still sees why Go is disabled now that no critical message is raised.
    readonly property string otherBlockReason: coordinatesValid && executionBlockReason.length &&
                                               altitudeError === "" && distanceError === "" && geoFenceError === "" ?
                                                   executionBlockReason : ""

    onCurrentAltitudeChanged: initializeAltitude()
    onMapControlChanged: {
        updateCoordinateFields()
        Qt.callLater(function() {
            _validationReady = true
            updateExecutionWarning()
        })
    }
    // Validation bindings can briefly be incomplete while this dialog opens.
    // Only the Go button reports a rejection; a valid target clears an earlier one.
    onTargetValidChanged: {
        updateExecutionWarning()
    }
    onFlightConditionsMetChanged: updateExecutionWarning()
    onExecutionBlockReasonChanged: updateExecutionWarning()
    onAltitudeModeChanged: {
        // An edited value must not silently change meaning when the reference changes.
        altitudeEdited = false
        initializeAltitude()
    }

    Connections {
        target: root.mapControl ? root.mapControl : null
        function onGotoDraftCoordinateChanged() { root.updateCoordinateFields() }
    }

    // 40 character-widths renders as the compact ~330 px desktop dialog.
    implicitWidth: ScreenTools.defaultFontPixelWidth * 40
    implicitHeight: dialog.implicitHeight

    Rectangle {
        id: dialog
        anchors.fill: parent
        // `content` is anchored below the header with a margin. Include both
        // the top and bottom padding so wrapped footer text is never clipped.
        implicitHeight: header.height + content.implicitHeight + root.margin * 2
        color: qgcPal.windowShadeDark
        border.color: qgcPal.text
        border.width: 1
        radius: ScreenTools.defaultFontPixelWidth / 3
        DeadMouseArea { anchors.fill: parent }

        RowLayout {
            id: header
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: ScreenTools.implicitComboBoxHeight + root.margin
            spacing: 0

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: qgcPal.missionItemEditor
                QGCLabel {
                    anchors.left: parent.left
                    anchors.leftMargin: root.margin
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Go to coordinates")
                    color: qgcPal.primaryButtonText
                    font.pointSize: ScreenTools.defaultFontPointSize
                }
            }
            QGCButton {
                text: qsTr("Cancel")
                Layout.fillHeight: true
                Layout.preferredWidth: ScreenTools.defaultFontPixelWidth * 8
                onClicked: root.mapControl.cancelGotoSelection()
            }
            QGCButton {
                text: qsTr("Go")
                objectName: "gotoExecuteButton"
                primary: true
                Layout.fillHeight: true
                // Keep both actions the same size, as in the Fly dialog design.
                Layout.preferredWidth: ScreenTools.defaultFontPixelWidth * 8
                // WGS84, target and flight preconditions are all checked before
                // confirmation. Invalid coordinates leave Cancel as the only action.
                enabled: root.canExecute
                onClicked: root.requestGotoConfirmation()
            }
        }

        ColumnLayout {
            id: content
            anchors.top: header.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: root.margin
            spacing: root.margin

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: root.margin
                rowSpacing: root.margin / 2

                QGCLabel {
                    text: qsTr("Latitude")
                    Layout.preferredWidth: ScreenTools.defaultFontPixelWidth * 12
                    Layout.alignment: Qt.AlignTop
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: latitudeField.implicitHeight + 2
                        color: "transparent"
                        border.width: root.latitudeError.length ? 1 : 0
                        border.color: root.validationColor
                        QGCTextField {
                            id: latitudeField
                            objectName: "gotoLatitudeField"
                            anchors.fill: parent
                            anchors.margins: root.latitudeError.length ? 1 : 0
                            numericValuesOnly: true
                            validationError: root.latitudeError.length > 0
                            validationErrorColor: root.validationColor
                            placeholderText: qsTr("-90 to 90")
                            onEditingFinished: if (longitudeField.text.trim().length) root.applyCoordinates()
                        }
                    }
                    QGCLabel {
                        Layout.fillWidth: true
                        Layout.preferredHeight: contentHeight
                        visible: root.latitudeError.length > 0
                        text: root.latitudeError
                        color: root.validationColor
                        wrapMode: Text.WordWrap
                        font.pointSize: ScreenTools.smallFontPointSize
                    }
                }

                QGCLabel { text: qsTr("Longitude"); Layout.alignment: Qt.AlignTop }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: longitudeField.implicitHeight + 2
                        color: "transparent"
                        border.width: root.longitudeError.length ? 1 : 0
                        border.color: root.validationColor
                        QGCTextField {
                            id: longitudeField
                            objectName: "gotoLongitudeField"
                            anchors.fill: parent
                            anchors.margins: root.longitudeError.length ? 1 : 0
                            numericValuesOnly: true
                            validationError: root.longitudeError.length > 0
                            validationErrorColor: root.validationColor
                            placeholderText: qsTr("-180 to 180")
                            onEditingFinished: if (latitudeField.text.trim().length) root.applyCoordinates()
                        }
                    }
                    QGCLabel {
                        Layout.fillWidth: true
                        Layout.preferredHeight: contentHeight
                        visible: root.longitudeError.length > 0
                        text: root.longitudeError
                        color: root.validationColor
                        wrapMode: Text.WordWrap
                        font.pointSize: ScreenTools.smallFontPointSize
                    }
                }

                QGCLabel { text: qsTr("Altitude"); Layout.alignment: Qt.AlignTop }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: altitudeField.implicitHeight + 2
                        color: "transparent"
                        border.width: root.altitudeError.length ? 1 : 0
                        border.color: root.validationColor
                        QGCTextField {
                            id: altitudeField
                            objectName: "gotoAltitudeField"
                            anchors.fill: parent
                            anchors.margins: root.altitudeError.length ? 1 : 0
                            numericValuesOnly: true
                            validationError: root.altitudeError.length > 0
                            validationErrorColor: root.validationColor
                            showUnits: true
                            unitsLabel: root.altitudeUnits
                            enabled: root.altitudeSupported
                            onTextChanged: {
                                if (activeFocus && !root._updatingAltitude) {
                                    root.altitudeEdited = true
                                }
                            }
                        }
                    }
                    QGCLabel {
                        Layout.fillWidth: true
                        Layout.preferredHeight: contentHeight
                        visible: root.altitudeError.length > 0
                        text: root.altitudeError
                        color: root.validationColor
                        wrapMode: Text.WordWrap
                        font.pointSize: ScreenTools.smallFontPointSize
                    }
                }

                QGCLabel {
                    text: qsTr("Altitude reference")
                    Layout.preferredWidth: ScreenTools.defaultFontPixelWidth * 15
                    Layout.preferredHeight: contentHeight
                    wrapMode: Text.WordWrap
                }
                QGCLabel {
                    Layout.fillWidth: true
                    Layout.preferredHeight: contentHeight
                    text: qsTr("%1 (Application Settings)").arg(QGroundControl.altitudeModeShortDescription(root.altitudeMode))
                    color: qgcPal.buttonText
                    opacity: 0.65
                    wrapMode: Text.WordWrap
                }
            }

            QGCLabel {
                visible: root.distanceError.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: contentHeight
                text: root.distanceError
                color: qgcPal.warningText
                wrapMode: Text.WordWrap
                font.pointSize: ScreenTools.smallFontPointSize
            }
            QGCLabel {
                visible: root.geoFenceError.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: contentHeight
                text: root.geoFenceError
                color: qgcPal.warningText
                wrapMode: Text.WordWrap
                font.pointSize: ScreenTools.smallFontPointSize
            }
            QGCLabel {
                visible: root.otherBlockReason.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: contentHeight
                text: root.otherBlockReason.length ?
                          root.otherBlockReason + " " + root.mapControl.gotoBlockGuidance(root.otherBlockReason) : ""
                color: qgcPal.warningText
                wrapMode: Text.WordWrap
                font.pointSize: ScreenTools.smallFontPointSize
            }
            QGCLabel {
                Layout.fillWidth: true
                Layout.preferredHeight: contentHeight
                text: qsTr("Decimal degrees (WGS84). The altitude reference follows the GCS setting and cannot be changed here.")
                color: qgcPal.buttonText
                opacity: 0.65
                wrapMode: Text.WordWrap
                font.pointSize: ScreenTools.smallFontPointSize
            }
            QGCLabel {
                Layout.fillWidth: true
                Layout.preferredHeight: contentHeight
                text: qsTr("Tip: the same values are prefilled when the dialog is opened from a map tap.")
                color: qgcPal.buttonText
                opacity: 0.65
                wrapMode: Text.WordWrap
                font.pointSize: ScreenTools.smallFontPointSize
            }
        }
    }
}
