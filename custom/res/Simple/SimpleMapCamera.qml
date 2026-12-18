pragma Singleton
/****************************************************************************
 * AQGC Simple UI — photo camera of the mapping plans (S08 area, S40 corridor, S41 structure; bugs #40948, #40949,
 * #41520). The core keeps one camera name for every plan (CameraCalc "CameraName", default Manual), and a LiDAR plan
 * sets it to Manual / YellowScan: the overlap and photo detail were then hidden. A new photo plan now gets the last
 * photo camera chosen in "More options" (brand + model from the classic QGC camera list, as the classic editor;
 * user 2026-12-18). Default: "Sony a7r IV 35mm" (only cameras QGC already has, no made-up entries). The LiDAR brands
 * (Yellow Scan, Green Valley) are left out: choosing them changes the core's global LiDAR state (they belong to the
 * LiDAR plan, S42). "Custom" is shown only for a plan that already has it (no Simple screen to enter its sensor).
 * LiDAR plans do not change the remembered camera. A plan opened from a file keeps its own camera.
 ****************************************************************************/
import QtQuick 2.12
import Qt.labs.settings 1.0

QtObject {
    id: mc
    // the core camera list translates brand and model in the FirmwarePlugin context: compare with the same text
    // (a variable context keeps lupdate from copying these core strings into the Simple translations)
    readonly property string _ctx: "FirmwarePlugin"
    readonly property string sonyBrand: qsTranslate(_ctx, "Sony")
    readonly property string sonyModel: qsTranslate(_ctx, "a7r IV 35mm")
    readonly property var _lidarBrands: [qsTranslate(_ctx, "Yellow Scan"), qsTranslate(_ctx, "Green Valley")]

    // remembered choice: brand "" = default (Sony a7r IV 35mm), "manual" = Manual (language independent)
    property Settings _store: Settings { category: "SimplePlan"; property string photoBrand: ""; property string photoModel: "" }

    // brands offered for a plan's CameraCalc: Manual first, then the QGC list without Custom / LiDAR
    function brands(cc) {
        if (!cc) return []
        var out = [cc.xlatManualCameraName]
        if (cc.isCustomCamera) out.push(cc.xlatCustomCameraName)
        var list = cc.cameraBrandList
        for (var i = 0; i < list.length; i++) {
            var b = list[i]
            if (b === cc.xlatManualCameraName || b === cc.xlatCustomCameraName || _lidarBrands.indexOf(b) >= 0) continue
            out.push(b)
        }
        return out
    }
    // the brand row shown for a plan ("" when its camera is not in the offered list, e.g. a LiDAR leftover)
    function brandOf(cc) {
        if (!cc) return ""
        if (cc.isManualCamera) return cc.isYSLidar ? "" : cc.xlatManualCameraName
        if (cc.isCustomCamera) return cc.xlatCustomCameraName
        return brands(cc).indexOf(cc.cameraBrand) >= 0 ? cc.cameraBrand : ""
    }
    function _setSony(cc) {
        if (cc.cameraBrandList.indexOf(sonyBrand) < 0) return
        cc.cameraBrand = sonyBrand
        if (cc.cameraModelList.indexOf(sonyModel) >= 0) cc.cameraModel = sonyModel
    }
    // a new photo plan: the remembered camera (else the default), overlap "Standard · 2D map" (front 70 / side 60 %,
    // as the S08 / S40 choice sets it; the core's last values, e.g. 70 / 70, showed "Standard" with other numbers)
    function applyDefault(cc) {
        if (!cc) return
        var b = _store.photoBrand, m = _store.photoModel
        if (b === "manual") cc.cameraBrand = cc.xlatManualCameraName
        else if (b !== "" && brands(cc).indexOf(b) > 0 && b !== cc.xlatCustomCameraName) {
            cc.cameraBrand = b
            if (cc.cameraModelList.indexOf(m) >= 0) cc.cameraModel = m
            else _setSony(cc)                       // the model is gone (other language or list): default
        } else _setSony(cc)
        if (cc.frontalOverlap && cc.sideOverlap) { cc.frontalOverlap.rawValue = 70; cc.sideOverlap.rawValue = 60 }
    }
    function _remember(cc) {
        if (cc.isManualCamera) { _store.photoBrand = "manual"; _store.photoModel = ""; return }
        if (cc.isCustomCamera) return
        _store.photoBrand = cc.cameraBrand; _store.photoModel = cc.cameraModel
    }
    // chosen in More options: used now and for the next photo plans
    function chooseBrand(cc, brand) {
        if (!cc || brand === cc.cameraBrand) return
        cc.cameraBrand = brand                      // the core picks the brand's first model, as the classic editor
        _remember(cc)
    }
    function chooseModel(cc, model) {
        if (!cc || model === cc.cameraModel) return
        cc.cameraModel = model
        _remember(cc)
    }
}
