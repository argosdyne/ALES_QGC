/****************************************************************************
 * AQGC Simple UI — S87 Parameters › Load from file / Save to file (Figma 159:43117, 2026-11-18).
 * Folder = appSettings.parameterSavePath, *.params newest first (FolderListModel).
 * Load: ParameterEditorController.buildDiffFromFile() → diffList (name, drone → file); "Send N values" = sendDiff()
 * (only items with load = true). A file of another drone type (diffOtherVehicle) starts with every item off and a red
 * notice; items can be ticked one by one. A file of another unit of the same type, or of an unknown unit (no "# Unit:"
 * line, diffUnitState), starts with the per-unit values (SimpleReference.perUnit: calibration, IDs, counts) off
 * (code review round 3 #3). FENCE_TOTAL / RALLY_TOTAL / MIS_TOTAL always start off, also in a file of this drone: they
 * are set when the fence, rally points or a mission are sent, and a file value would cut or clear them (round 4 #4).
 * Every company drone has system id 1, so diffOtherVehicle almost never helps (code review 10 #20): a file whose frame
 * (FRAME_CLASS / FRAME_TYPE) differs counts as another drone (all off, red), and a file of another or unknown unit
 * also starts with the model values off (tuning, motors, battery, failsafes, fence, servo functions).
 * Save: name (default <date>) → ctl.saveToFile(). Changes go to the security log.
 ****************************************************************************/
import QtQuick 2.12
import Qt.labs.folderlistmodel 2.12
import QGroundControl 1.0
import "."

SSheet {
    id: pf
    property var    editor: null        // ParameterEditorController of the Parameters page
    property bool   armed: false
    property string mode: "load"        // load | save
    property string selected: ""        // file path
    property string message: ""
    property int    rev: 0              // bumps when the diff list changes (QmlObjectListModel items are QObjects)
    readonly property string dir: QGroundControl.settingsManager.appSettings.parameterSavePath
    readonly property string ext: QGroundControl.settingsManager.appSettings.parameterFileExtension
    signal saved(string path)

    title: mode === "load" ? qsTr("Load parameters from a file") : qsTr("Save parameters to a file")
    subtitle: mode === "load" ? qsTr("Pick a file saved with “Save to file”. Only the values that differ are sent.")
                              : qsTr("All values of the drone are saved in the parameters folder of this tablet.")
    designWidth: 1100
    closeOnOutside: true

    function openLoad() { mode = "load"; selected = ""; message = ""; perUnitOff = 0; countOff = 0; modelOff = 0; otherKind = false; if (editor) editor.clearDiff(); rev++; open() }
    function _isCount(name) { return /^(FENCE|RALLY|MIS)_TOTAL$/.test(name) }   // RegExp kept inside a function (Qt 5.15)
    function _isFrame(name) { return name === "FRAME_CLASS" || name === "FRAME_TYPE" }
    // values that differ between models: never sent from another unit's file unless ticked
    function _isModel(name) { return /^(ATC_|MOT_|BATT\d?_|FS_|FENCE_|PSC_|INS_HNTCH|INS_HNTC2|SERVO\d+_FUNCTION|ARMING_CHECK)/.test(name) }
    function openSave() { mode = "save"; message = ""; nameField.text = Qt.formatDateTime(new Date(), "yyyy-MM-dd_hh-mm"); open() }
    function choose(path) {
        selected = path; message = ""; perUnitOff = 0; countOff = 0; modelOff = 0; otherKind = false
        if (!editor) return
        if (!editor.buildDiffFromFile(path)) { message = qsTr("This file cannot be read."); rev++; return }
        perUnitOff = 0; countOff = 0; modelOff = 0
        var other = editor.diffOtherVehicle
        for (var k = 0; k < editor.diffList.count; k++) if (_isFrame(editor.diffList.get(k).name)) other = true
        otherKind = other
        for (var i = 0; i < editor.diffList.count; i++) {
            var d = editor.diffList.get(i)
            if (other) d.load = false
            else if (_isCount(d.name)) { d.load = false; countOff++ }
            else if (editor.diffUnitState !== 0 && SimpleReference.perUnit(d.name)) { d.load = false; perUnitOff++ }
            else if (editor.diffUnitState !== 0 && _isModel(d.name)) { d.load = false; modelOff++ }
        }
        rev++
    }
    property int perUnitOff: 0          // per-unit values left unticked in a file of another / unknown unit
    property int countOff: 0            // FENCE / RALLY / MIS_TOTAL left unticked (any file)
    property int modelOff: 0            // tuning / motor / battery / failsafe / fence values of another or unknown unit
    property bool otherKind: false      // another system id or another frame: everything starts unticked
    // tick boxes when not every value goes by default
    readonly property bool pick: !!editor && (otherKind || perUnitOff > 0 || countOff > 0 || modelOff > 0)
    readonly property int loadCount: { rev; var n = 0; if (editor) for (var i = 0; i < editor.diffList.count; i++) if (editor.diffList.get(i).load) n++; return n }
    function send() {
        var n = loadCount
        editor.sendDiff()
        var pd = QGroundControl.corePlugin.privacyData
        if (pd) pd.logEvent("Parameters", "Loaded " + n + " values from " + selected.split("/").pop())
        message = qsTr("%n value(s) sent to the drone.", "", n)
        editor.clearDiff(); selected = ""; perUnitOff = 0; countOff = 0; modelOff = 0; otherKind = false; rev++
    }
    function save() {
        var name = nameField.text.replace(/[\\/:*?"<>|]/g, "_").trim()
        if (name === "") return
        var path = dir + "/" + name + "." + ext
        editor.saveToFile(path)
        saved(path)
        close()
    }
    onClosed: if (editor) editor.clearDiff()

    FolderListModel {
        id: files
        folder: pf.dir === "" ? "" : (pf.dir.charAt(0) === "/" ? "file://" : "file:///") + pf.dir
        nameFilters: ["*." + pf.ext]
        showDirs: false
        sortField: FolderListModel.Time
    }

    // ---------------------------------------------------------------- load
    SText { visible: pf.mode === "load" && files.count === 0; width: pf.innerWidth; size: 24; color: SimpleTheme.textSecondary; wrapMode: Text.WordWrap
            text: qsTr("No parameter files yet. Use “Save to file” first.") }
    ListView {
        visible: pf.mode === "load" && files.count > 0
        width: pf.innerWidth; height: Math.min(contentHeight, SimpleTheme.px(pf.selected === "" ? 520 : 260))
        clip: true; spacing: SimpleTheme.px(8)
        model: files
        delegate: Rectangle {
            readonly property bool sel: pf.selected === filePath
            width: ListView.view.width; height: SimpleTheme.px(84); radius: SimpleTheme.px(16)
            color: sel ? SimpleTheme.accentTint : SimpleTheme.surfaceControl         // v1.2 selected choice
            border.width: sel ? SimpleTheme.px(2) : 0; border.color: SimpleTheme.brandGreen
            objectName: "paramFile_" + index
            SIcon { id: fi; name: "folder"; size: 32; anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(20); anchors.verticalCenter: parent.verticalCenter }
            Column {
                anchors.left: fi.right; anchors.leftMargin: SimpleTheme.px(18); anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(20)
                anchors.verticalCenter: parent.verticalCenter
                SText { width: parent.width; text: fileName; size: 26; medium: true; elide: Text.ElideMiddle }
                SText { text: Qt.formatDateTime(fileModified, "yyyy-MM-dd hh:mm"); size: 20; color: parent.parent.sel ? SimpleTheme.textPrimary : SimpleTheme.textSecondary }
            }
            MouseArea { anchors.fill: parent; onClicked: pf.choose(filePath) }
        }
    }
    Rectangle {
        visible: pf.mode === "load" && pf.selected !== "" && pf.message === ""
        width: pf.innerWidth; height: diffCol.height + SimpleTheme.px(24); radius: SimpleTheme.px(16)
        color: SimpleTheme.surfaceControl
        Column {
            id: diffCol
            x: SimpleTheme.px(24); y: SimpleTheme.px(12); width: parent.width - SimpleTheme.px(48)
            Item {
                width: parent.width; height: SimpleTheme.px(48)
                SText { anchors.verticalCenter: parent.verticalCenter; size: 24; bold: true
                        text: { pf.rev; return pf.editor && pf.editor.diffList.count > 0 ? qsTr("%n value(s) differ", "", pf.editor.diffList.count) : qsTr("Same as the drone") } }
                SText { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; size: 22; color: SimpleTheme.textSecondary; text: qsTr("Now → In file") }
            }
            ListView {
                width: parent.width; height: Math.min(contentHeight, SimpleTheme.px(250)); clip: true
                model: pf.editor ? pf.editor.diffList : null
                delegate: Item {
                    width: ListView.view.width; height: SimpleTheme.px(52)
                    Rectangle {
                        id: lb
                        visible: pf.pick
                        width: visible ? SimpleTheme.px(34) : 0; height: SimpleTheme.px(34); radius: SimpleTheme.px(8); anchors.verticalCenter: parent.verticalCenter
                        color: object.load ? SimpleTheme.brandGreen : "transparent"
                        border.width: SimpleTheme.px(3); border.color: object.load ? SimpleTheme.brandGreen : SimpleTheme.textSecondary
                        SIcon { anchors.centerIn: parent; name: "check"; color: SimpleTheme.textOnAccent; size: 26; visible: object.load }
                        MouseArea { anchors.fill: parent; anchors.margins: -SimpleTheme.px(10); onClicked: { object.load = !object.load; pf.rev++ } }
                    }
                    SText { anchors.left: lb.right; anchors.leftMargin: lb.visible ? SimpleTheme.px(14) : 0; anchors.verticalCenter: parent.verticalCenter
                            text: object.name; size: 24; medium: true }
                    SText { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; size: 24
                            text: (object.noVehicleValue ? qsTr("not on drone") : object.vehicleValue) + "  →  " + object.fileValue + (object.units !== "" ? " " + object.units : "") }
                }
            }
        }
    }
    SNotice { visible: pf.mode === "load" && pf.otherKind && pf.selected !== ""; level: "danger"
              text: qsTr("This file is from another drone or frame. Nothing is ticked: tick only the values you are sure about.") }
    SNotice { visible: pf.mode === "load" && !!pf.editor && !pf.otherKind && (pf.perUnitOff > 0 || pf.modelOff > 0) && pf.selected !== ""; level: "warn"
              text: pf.editor && pf.editor.diffUnitState === 1
                    ? qsTr("This file is from another drone. Its calibration values and its tuning, motor, battery, failsafe and fence values are not ticked: another model may need other values.")
                    : qsTr("This file does not say which drone it is from. Calibration, tuning, motor, battery, failsafe and fence values are not ticked: tick them only for this drone.") }
    SNotice { visible: pf.mode === "load" && !!pf.editor && !pf.otherKind && pf.countOff > 0 && pf.selected !== ""; level: "info"
              text: qsTr("Fence, rally point and mission counts are not ticked: they are set when zones or a mission are sent.") }
    SNotice { visible: pf.mode === "load" && pf.selected !== "" && pf.loadCount > 0; level: "warn"
              text: qsTr("The drone uses the new values at once. Check the flight with care after loading.") }
    SNotice { visible: pf.armed; level: "danger"; text: qsTr("The drone is armed. Stop the motors first.") }
    SText { visible: pf.message !== ""; width: pf.innerWidth; text: pf.message; size: 24; medium: true; wrapMode: Text.WordWrap }

    // ---------------------------------------------------------------- save
    STextField { id: nameField; objectName: "paramFileName"; visible: pf.mode === "save"; label: qsTr("File name"); designWidth: 1020
                 onEdited: nameField.text = text }
    SText { visible: pf.mode === "save"; width: pf.innerWidth; size: 22; color: SimpleTheme.textSecondary; wrapMode: Text.WordWrap
            text: qsTr("Folder: %1").arg(pf.dir) }

    Row {
        spacing: SimpleTheme.px(12)
        SButton { width: (pf.innerWidth - parent.spacing) / 2; designHeight: 72; textSize: 26; text: pf.message !== "" ? qsTr("Close") : qsTr("Cancel"); onClicked: pf.close() }
        SButton {
            objectName: "paramFileGo"
            width: (pf.innerWidth - parent.spacing) / 2; designHeight: 72; textSize: 26; kind: "primary"; icon: "download"
            enabled_: pf.mode === "save" ? !!pf.editor : (!pf.armed && pf.loadCount > 0)
            text: pf.mode === "save" ? qsTr("Save") : qsTr("Send %n value(s)", "", pf.loadCount)
            onClicked: pf.mode === "save" ? pf.save() : pf.send()
        }
    }
}
