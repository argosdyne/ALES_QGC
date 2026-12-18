pragma Singleton
/****************************************************************************
 * AQGC Simple UI — photo camera of the mapping plans (S08 area, S40 corridor, S41 structure; bugs #40948, #40949,
 * #41520, user 2026-12-18). The core keeps one camera name for every plan (CameraCalc "CameraName", default Manual),
 * and a LiDAR plan sets it to Manual / YellowScan: the overlap and photo detail were then hidden. A new photo plan
 * now gets the last photo camera chosen in "More options" (default: Share 6100X with the 40 mm lens, the company
 * mapping camera). LiDAR plans do not change it. A plan opened from a file keeps its own camera.
 ****************************************************************************/
import QtQuick 2.12
import Qt.labs.settings 1.0

QtObject {
    id: mc
    // keys: "share40" | "share56" | "manual"
    readonly property var keys: ["share40", "share56", "manual"]
    function label(key) {
        return key === "share40" ? qsTr("Share 6100X · 40 mm") : key === "share56" ? qsTr("Share 6100X · 56 mm")
             : qsTr("Manual (no camera specs)")
    }
    property Settings _store: Settings { category: "SimplePlan"; property string photoCamera: "share40" }
    readonly property string chosen: keys.indexOf(_store.photoCamera) >= 0 ? _store.photoCamera : "share40"

    // the camera of a CameraCalc as a key; "" = another camera (a file or an older choice)
    function keyOf(cc) {
        if (!cc) return ""
        if (cc.isManualCamera && !cc.isYSLidar) return "manual"
        if (cc.cameraBrand === "Share") return String(cc.cameraModel).indexOf("56") >= 0 ? "share56" : "share40"
        return ""
    }
    function _set(cc, key) {
        if (!cc) return
        if (key === "manual") { cc.cameraBrand = cc.xlatManualCameraName; return }
        if (cc.cameraBrandList.indexOf("Share") < 0) return
        cc.cameraBrand = "Share"
        var want = key === "share56" ? "56" : "40", models = cc.cameraModelList
        for (var i = 0; i < models.length; i++) if (String(models[i]).indexOf(want) >= 0) { cc.cameraModel = models[i]; return }
    }
    // a new photo plan: the remembered camera, overlap "Standard · 2D map" (front 70 / side 60 %, as the S08 / S40
    // choice sets it; the core's last values, e.g. 70 / 70, showed "Standard" with other numbers)
    function applyDefault(cc) {
        _set(cc, chosen)
        if (cc && cc.frontalOverlap && cc.sideOverlap) { cc.frontalOverlap.rawValue = 70; cc.sideOverlap.rawValue = 60 }
    }
    // chosen in More options: used now and for the next photo plans
    function choose(cc, key) { _store.photoCamera = key; _set(cc, key) }
}
