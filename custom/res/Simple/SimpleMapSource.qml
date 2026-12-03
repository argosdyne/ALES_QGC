/****************************************************************************
 * AQGC Simple UI — map source (provider) and map style, shared by Settings › Map & flight zones (Figma v1.2 S46 / S46c
 * 634:7740) and the map Layers panel (S30). User 2026-12-03: Simple mode offers Google · Bing · VWorld (Esri was asked
 * for but its providers are commented out in QGCMapUrlEngine, as on Argos_Stable4.4: only providers the engine has are
 * listed); Advanced
 * mode also lists every other provider of the map engine (Mapbox, Statkart, Japan-GSI, LINZ, Custom URL …).
 * VWorld (Korea only) needs an API key: entered on S46, kept in SecureStore (appSettings.vworldToken).
 ****************************************************************************/
pragma Singleton
import QtQuick 2.12
import QGroundControl 1.0

QtObject {
    readonly property var _fm:  QGroundControl.settingsManager.flightMapSettings
    readonly property var _app: QGroundControl.settingsManager.appSettings
    readonly property var _mgr: QGroundControl.mapEngineManager

    readonly property var    mainProviders: ["Google", "Bing", "Esri", "VWorld"].filter(function(p) { return allProviders.indexOf(p) >= 0 })
    readonly property string provider: String(_fm.mapProvider.value)
    readonly property string mapType:  String(_fm.mapType.value)
    readonly property var    types:    _mgr.mapTypeList(provider)

    // every map provider of the engine except the terrain (elevation) provider
    readonly property var allProviders: {
        var all = _mgr.mapProviderList, out = []
        var elev = String(QGroundControl.elevationProviderName)
        for (var i = 0; i < all.length; i++) if (elev.indexOf(all[i]) !== 0) out.push(all[i])
        return out.sort(function(a, b) { return a.toLowerCase() < b.toLowerCase() ? -1 : 1 })
    }

    // style kind 0 = satellite, 1 = street (road), 2 = hybrid: the provider's type name, "" when it has none
    function typeFor(kind, list) {
        var l = list !== undefined ? list : types
        var re = kind === 0 ? /satellite|aerial|seamless/i : kind === 1 ? /(road|street|basemap|map$)/i : /hybrid/i
        for (var i = 0; i < l.length; i++) {
            if (kind === 1 && /satellite|hybrid/i.test(l[i])) continue       // "Satellite Map" is not a street map
            if (re.test(l[i])) return l[i]
        }
        return ""
    }
    readonly property int styleIndex: mapType === typeFor(0) ? 0 : mapType === typeFor(1) ? 1 : mapType === typeFor(2) ? 2 : -1
    // style kinds this provider does not have (e.g. Esri has no hybrid)
    readonly property var missingStyles: { var m = []; for (var k = 0; k < 3; k++) if (typeFor(k) === "") m.push(k); return m }

    function setStyle(kind) { var t = typeFor(kind); if (t !== "") _fm.mapType.value = t }
    // keeps the style kind when the new provider has it, else satellite, else its first type
    function setProvider(p) {
        if (p === provider) return
        var l = _mgr.mapTypeList(p)
        if (!l.length) return
        var keep = styleIndex >= 0 ? typeFor(styleIndex, l) : ""
        var t = keep !== "" ? keep : typeFor(0, l) !== "" ? typeFor(0, l) : l[0]
        _fm.mapProvider.value = p
        _fm.mapType.value = t
    }
    function setType(t) { _fm.mapType.value = t }

    // keys
    readonly property bool vworldKeyMissing: provider === "VWorld" && String(_app.vworldToken.rawValue) === ""
}
