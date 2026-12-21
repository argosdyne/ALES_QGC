/****************************************************************************
 * AQGC Simple UI — battery line under the mapping summary (Figma S08 / S40 / S41 / S42, bug #41554):
 * "✓ Fits one battery" (S41 also "about N % left at landing") or "Needs N batteries". Hidden when not estimated.
 * Same estimate as S39 (SimpleReference.batteries: product flight time for company drones).
 ****************************************************************************/
import QtQuick 2.12
import "."

Row {
    id: bf
    property var  mission: null
    property bool showLeft: false           // S41: battery left at landing
    readonly property int  count: SimpleReference.batteries(mission)
    readonly property real leftPct: SimpleReference.leftAtLandingPct(mission)
    visible: count > 0
    spacing: SimpleTheme.px(10)
    SIcon { name: bf.count === 1 ? "check" : "warn"; size: 26; color: bf.count === 1 ? SimpleTheme.ok : SimpleTheme.warn; anchors.verticalCenter: parent.verticalCenter }
    SText {
        anchors.verticalCenter: parent.verticalCenter
        size: 22; medium: true; color: bf.count === 1 ? SimpleTheme.ok : SimpleTheme.warn
        text: bf.count > 1 ? qsTr("Needs %1 batteries — plan a battery change.").arg(bf.count)
            : bf.showLeft && isFinite(bf.leftPct) ? qsTr("Fits one battery, about %1 % left at landing").arg(Math.round(bf.leftPct))
            : qsTr("Fits one battery")
    }
}
