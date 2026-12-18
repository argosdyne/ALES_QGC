/****************************************************************************
 * AQGC Simple UI — "More options" of the photo mapping plans (Figma S08 / S40 / S41, bugs #40948, #40949, #41554).
 * Folded by default (Figma: blue "More options" link). The classic detail fields stay reachable here (S08 UX note):
 *   all kinds : camera brand + model from the QGC camera list (SimpleMapCamera; default Sony a7r IV 35mm, Manual),
 *               exact front / side overlap (camera) or photo distance / line spacing (Manual)
 *   area      : line angle, turnaround distance, hover and capture
 *   corridor  : turnaround distance
 *   structure : start from the top
 ****************************************************************************/
import QtQuick 2.12
import "."

Column {
    id: mo
    property var    item: null
    property string kind: "area"            // area | corridor | structure
    property bool   open: false
    readonly property var cam: item ? item.cameraCalc : null
    readonly property var    _brands: SimpleMapCamera.brands(cam)
    readonly property string _brand: SimpleMapCamera.brandOf(cam)
    width: parent ? parent.width : 0
    spacing: SimpleTheme.px(10)

    Item {
        width: parent.width; height: SimpleTheme.px(52)
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: SimpleTheme.px(8)
            SText { text: qsTr("More options"); size: 24; medium: true; color: SimpleTheme.info; anchors.verticalCenter: parent.verticalCenter }
            SIcon { name: "chevron"; size: 26; rotation: mo.open ? -90 : 90; color: SimpleTheme.info; anchors.verticalCenter: parent.verticalCenter }
        }
        MouseArea { anchors.fill: parent; objectName: "moreOptions"; onClicked: mo.open = !mo.open }
    }

    // camera: brand, then model (as the classic QGC survey editor; the camera changes the footprint, so the line
    // spacing, photo interval, lines and photos follow it)
    Item {
        visible: mo.open && !!mo.cam
        width: parent.width; height: SimpleTheme.px(84)
        SText { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Camera"); size: 24; color: SimpleTheme.textSecondary }
        SComboBox {
            objectName: "mapCamera"
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            designWidth: 400
            model: mo._brands
            currentIndex: mo._brands.indexOf(mo._brand)
            // a pick sets currentIndex and breaks the binding: bind again so it follows the plan's camera
            onActivated: { SimpleMapCamera.chooseBrand(mo.cam, mo._brands[index]); currentIndex = Qt.binding(function() { return mo._brands.indexOf(mo._brand) }) }
        }
    }
    Item {
        visible: mo.open && !!mo.cam && !mo.cam.isManualCamera && !mo.cam.isCustomCamera && mo._brand !== ""
        width: parent.width; height: SimpleTheme.px(84)
        SText { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Model"); size: 24; color: SimpleTheme.textSecondary }
        SComboBox {
            objectName: "mapCameraModel"
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            designWidth: 400
            model: mo.cam ? mo.cam.cameraModelList : []
            currentIndex: mo.cam ? mo.cam.cameraModelList.indexOf(mo.cam.cameraModel) : -1
            onActivated: {
                SimpleMapCamera.chooseModel(mo.cam, mo.cam.cameraModelList[index])
                currentIndex = Qt.binding(function() { return mo.cam ? mo.cam.cameraModelList.indexOf(mo.cam.cameraModel) : -1 })
            }
        }
    }
    // camera: exact overlaps (the Standard / High choice sets 70 / 60 or 80 / 70)
    Repeater {
        model: mo.open && mo.cam && !mo.cam.isManualCamera
               ? [{ l: qsTr("Front overlap"), f: mo.cam.frontalOverlap }, { l: qsTr("Side overlap"), f: mo.cam.sideOverlap }] : []
        Item {
            width: mo.width; height: SimpleTheme.px(84)
            SText { anchors.verticalCenter: parent.verticalCenter; text: modelData.l; size: 24; color: SimpleTheme.textSecondary }
            SFactField { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; designWidth: 340; step: 5; fact: modelData.f }
        }
    }
    // Manual: the distances themselves (no camera specs to calculate them)
    Repeater {
        model: mo.open && mo.cam && mo.cam.isManualCamera
               ? [{ l: qsTr("Photo every"), f: mo.cam.adjustedFootprintFrontal }, { l: qsTr("Line spacing"), f: mo.cam.adjustedFootprintSide }] : []
        Item {
            width: mo.width; height: SimpleTheme.px(84)
            SText { anchors.verticalCenter: parent.verticalCenter; text: modelData.l; size: 24; color: SimpleTheme.textSecondary }
            SFactField { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; designWidth: 340; step: 1; fact: modelData.f }
        }
    }
    Item {
        visible: mo.open && mo.kind === "area" && !!mo.item && !!mo.item.gridAngle
        width: parent.width; height: SimpleTheme.px(84)
        SText { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Line angle"); size: 24; color: SimpleTheme.textSecondary }
        SFactField { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; designWidth: 340; step: 5; decimals: 0
                     fact: mo.kind === "area" && mo.item ? mo.item.gridAngle : null }
    }
    Item {
        visible: mo.open && (mo.kind === "area" || mo.kind === "corridor") && !!mo.item && !!mo.item.turnAroundDistance
        width: parent.width; height: SimpleTheme.px(84)
        SText { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Turnaround"); size: 24; color: SimpleTheme.textSecondary }
        SFactField { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; designWidth: 340; step: 5; decimals: 0
                     fact: mo.kind !== "structure" && mo.item ? mo.item.turnAroundDistance : null }
    }
    Item {
        visible: mo.open && mo.kind === "area" && !!mo.item && !!mo.item.hoverAndCapture && !!mo.item.hoverAndCaptureAllowed
        width: parent.width; height: SimpleTheme.px(72)
        SText { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Stop for each photo"); size: 24; color: SimpleTheme.textSecondary }
        SFactToggle { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                      fact: mo.kind === "area" && mo.item ? mo.item.hoverAndCapture : null }
    }
    Item {
        visible: mo.open && mo.kind === "structure" && !!mo.item && !!mo.item.startFromTop
        width: parent.width; height: SimpleTheme.px(72)
        SText { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Start from the top"); size: 24; color: SimpleTheme.textSecondary }
        SFactToggle { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                      fact: mo.kind === "structure" && mo.item ? mo.item.startFromTop : null }
    }
}
