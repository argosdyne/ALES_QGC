// Test double for the QGroundControl QML singleton (only what the Simple UI reads).
pragma Singleton
import QtQuick 2.12

QtObject {
    property string qgcVersion: "V0.0.0-test"
    property QtObject corePlugin: QtObject {
        property bool showAdvancedUI: false
        property bool advancedMode: false
        // S66 link security (LinkSecurity) double
        property QtObject linkSecurity: QtObject {
            property bool hasKey: false; property string fingerprint: ""; property string keyDate: ""
            property int activeState: -1; property string pairBlock: "novehicle"; property bool busy: false
            property string result: ""; property int pairCalls: 0; property int removeCalls: 0
            function pair() { pairCalls++ }
            function removeKey() { removeCalls++ }
            function forgetLocalKey() {}
        }
        property QtObject settings: QtObject {
            property QtObject lifeJacketEnable:     QtObject { property var rawValue: false }
            property QtObject ysEnable:             QtObject { property var rawValue: false }
            property QtObject simpleProductProfile: QtObject { property var rawValue: 0 }
        }
        property var elistairStationManager: null
        property var ysManager: null
    }
    property QtObject settingsManager: QtObject {
        // UnitsSettings: 1 = metres, 0 = feet (a test switches it while a sheet is open, as Settings › General does)
        property QtObject unitsSettings: QtObject {
            property QtObject verticalDistanceUnits:   QtObject { property var rawValue: 1 }
            property QtObject horizontalDistanceUnits: QtObject { property var rawValue: 1 }
            property QtObject speedUnits:              QtObject { property var rawValue: 1 }   // 1 m/s, 2 mph
        }
        property QtObject remoteIDSettings: QtObject {
            property QtObject enable: QtObject { property var rawValue: false }
        }
        // S35 / S38 (Go here, change altitude)
        property QtObject flyViewSettings: QtObject {
            property QtObject guidedMinimumAltitude:   QtObject { property var rawValue: 2 }
            property QtObject guidedMaximumAltitude:   QtObject { property var rawValue: 120 }
            property QtObject maxGoToLocationDistance: QtObject { property var rawValue: 1000 }
            property QtObject gotoAltitudeReference:   QtObject { property var rawValue: 0 }
            property QtObject enableAudioController:   QtObject { property var rawValue: false }
        }
        property QtObject appSettings: QtObject {
            property QtObject offlineEditingHoverSpeed:   QtObject { property var rawValue: 5 }
            property QtObject offlineEditingAscentSpeed:  QtObject { property var rawValue: 2 }
            property QtObject offlineEditingDescentSpeed: QtObject { property var rawValue: 1 }
            property QtObject qLocaleLanguage:            QtObject { property var rawValue: 0 }
            property QtObject telemetrySave:              QtObject { property var rawValue: true }
        }
    }
    // Like the core QmlUnitsConversion: the unit strings are CONSTANT (QML keeps the value of the moment a binding was
    // made: "m" here), the conversions read the unit setting at every call (round 10 backlog: S38 / S36 sent a height
    // in the wrong unit after a unit change at run time).
    property QtObject unitsConversion: QtObject {
        readonly property var _u: settingsManager.unitsSettings
        property string appSettingsVerticalDistanceUnitsString:   "m"
        property string appSettingsHorizontalDistanceUnitsString: "m"
        function metersToAppSettingsVerticalDistanceUnits(m)   { return Number(_u.verticalDistanceUnits.rawValue) === 1 ? m : m / 0.3048 }
        function appSettingsVerticalDistanceUnitsToMeters(d)   { return Number(_u.verticalDistanceUnits.rawValue) === 1 ? d : d * 0.3048 }
        function metersToAppSettingsHorizontalDistanceUnits(m) { return Number(_u.horizontalDistanceUnits.rawValue) === 1 ? m : m / 0.3048 }
        function appSettingsHorizontalDistanceUnitsToMeters(d) { return Number(_u.horizontalDistanceUnits.rawValue) === 1 ? d : d * 0.3048 }
    }
    // vehicles: a test sets { count, get(i) } (S93 armed lock reads every vehicle)
    property QtObject multiVehicleManager: QtObject { property var activeVehicle: null; property var vehicles: null }
    property var linkManager: null      // S93: a test sets a LinkManager double
}
