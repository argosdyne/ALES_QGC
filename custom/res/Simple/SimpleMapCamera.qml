pragma Singleton
/****************************************************************************
 * AQGC Simple UI — photo camera of the mapping plans (S08 area, S40 corridor, S41 structure; bugs #40948, #40949,
 * #41520). The core keeps one camera name for every plan (CameraCalc "CameraName", default Manual), and a LiDAR plan
 * sets it to Manual / YellowScan: the overlap and photo detail were then hidden. A new photo plan now gets the last
 * photo camera chosen in "More options". Default: "Sony a7r IV 35mm" from the classic QGC camera list (user
 * 2026-12-18: only cameras QGC already has, no made-up entries; same 61 MP full-frame sensor as the company mapping
 * camera). LiDAR plans do not change it. A plan opened from a file keeps its own camera.
 ****************************************************************************/
import QtQuick 2.12
import Qt.labs.settings 1.0

QtObject {
    id: mc
    // keys: "sony" | "manual"
    readonly property var keys: ["sony", "manual"]
    // the core camera list translates brand and model in the FirmwarePlugin context: compare with the same text
    // (a variable context keeps lupdate from copying these core strings into the Simple translations)
    readonly property string _ctx: "FirmwarePlugin"
    readonly property string sonyBrand: qsTranslate(_ctx, "Sony")
    readonly property string sonyModel: qsTranslate(_ctx, "a7r IV 35mm")
    function label(key) {
        return key === "sony" ? sonyBrand + " " + sonyModel : qsTr("Manual (no camera specs)")
    }
    property Settings _store: Settings { category: "SimplePlan"; property string photoCamera: "sony" }
    readonly property string chosen: keys.indexOf(_store.photoCamera) >= 0 ? _store.photoCamera : "sony"

    // the camera of a CameraCalc as a key; "" = another camera (a file or an older choice)
    function keyOf(cc) {
        if (!cc) return ""
        if (cc.isManualCamera && !cc.isYSLidar) return "manual"
        if (cc.cameraBrand === sonyBrand && cc.cameraModel === sonyModel) return "sony"
        return ""
    }
    function _set(cc, key) {
        if (!cc) return
        if (key === "manual") { cc.cameraBrand = cc.xlatManualCameraName; return }
        if (cc.cameraBrandList.indexOf(sonyBrand) < 0) return
        cc.cameraBrand = sonyBrand
        if (cc.cameraModelList.indexOf(sonyModel) >= 0) cc.cameraModel = sonyModel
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
