/****************************************************************************
 * AQGC Simple UI — "More options" of the photo mapping plans (Figma S08 / S40 / S41, bugs #40948, #40949, #41554).
 * Folded by default (Figma: blue "More options" link). The classic detail fields stay reachable here (S08 UX note):
 *   all kinds : camera (SimpleMapCamera: Sony a7r IV 35mm from the QGC list, Manual; another camera of a file is kept and shown),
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
    readonly property string _camKey: SimpleMapCamera.keyOf(cam)
    readonly property string _otherCam: cam && _camKey === "" ? ((cam.cameraBrand || "") + " " + (cam.cameraModel || "")).trim() : ""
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

    // camera
    Item {
        visible: mo.open && !!mo.cam
        width: parent.width; height: SimpleTheme.px(84)
        SText { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Camera"); size: 24; color: SimpleTheme.textSecondary }
        SComboBox {
            objectName: "mapCamera"
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            designWidth: 400
            model: SimpleMapCamera.keys.map(function(k) { return SimpleMapCamera.label(k) }).concat(mo._otherCam !== "" ? [mo._otherCam] : [])
            currentIndex: mo._camKey !== "" ? SimpleMapCamera.keys.indexOf(mo._camKey) : (mo._otherCam !== "" ? SimpleMapCamera.keys.length : -1)
            onActivated: if (index < SimpleMapCamera.keys.length) SimpleMapCamera.choose(mo.cam, SimpleMapCamera.keys[index])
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
