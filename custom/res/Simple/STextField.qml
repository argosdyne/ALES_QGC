import QtQuick 2.12
import "."

// Text input (Figma S22 NTRIP fields): label above, value box below. password: shows dots.
// Emits edited(text) when the user finishes editing (Enter or focus lost) and the text changed.
// A field that is disabled while typing (armed lock, link lost) drops the half-typed text: disabling takes the focus,
// and that focus loss must not save it (code review round 6 #6: S54 station IP, Altitude Angel key).
Column {
    id: tf
    property string label:      ""
    property string text:       ""
    property bool   password:   false
    property bool   numeric:    false       // whole numbers 0-65535 (port)
    property bool   decimal:    false       // signed decimal (coordinates, altitude)
    property string placeholder: ""
    property bool   enabled_:   true
    property real   designWidth: 300
    property bool   error:      false       // red border (Figma S47 operator number check)
    property int    maximumLength: 32767
    readonly property alias currentText: input.text   // live text while typing
    signal edited(string text)
    // Show tf.text again (typing breaks the input's binding); also follows later changes of tf.text
    function reset() { input.text = tf.text }
    onTextChanged: input.text = tf.text
    onEnabled_Changed: if (!enabled_) input.text = tf.text

    width:   SimpleTheme.px(designWidth)
    spacing: SimpleTheme.px(8)
    opacity: enabled_ ? 1 : 0.4

    SText { visible: tf.label !== ""; text: tf.label; size: 22; medium: true; color: SimpleTheme.textSecondary }
    Rectangle {
        width: parent.width; height: SimpleTheme.px(72)
        radius: SimpleTheme.px(12)
        color: SimpleTheme.surfaceControl
        border.width: tf.error || input.activeFocus ? SimpleTheme.px(2) : 0
        border.color: tf.error ? SimpleTheme.danger : SimpleTheme.brandGreen
        TextInput {
            id: input
            objectName: "stextInput"
            anchors.fill: parent
            anchors.leftMargin: SimpleTheme.px(18); anchors.rightMargin: SimpleTheme.px(18)
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            enabled: tf.enabled_
            color: SimpleTheme.textPrimary
            selectionColor: SimpleTheme.brandGreen
            font.family: SimpleTheme.fontFamily
            font.pixelSize: SimpleTheme.fs(26)
            echoMode: tf.password ? TextInput.Password : TextInput.Normal
            passwordCharacter: "•"
            inputMethodHints: tf.numeric ? Qt.ImhDigitsOnly : tf.decimal ? Qt.ImhFormattedNumbersOnly : (tf.password ? Qt.ImhSensitiveData | Qt.ImhNoPredictiveText : Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase)
            validator: tf.numeric ? portValidator : tf.decimal ? decimalValidator : null
            text: tf.text
            maximumLength: tf.maximumLength
            onEditingFinished: if (tf.enabled_ && text !== tf.text) tf.edited(text)
            IntValidator { id: portValidator; bottom: 0; top: 65535 }
            DoubleValidator { id: decimalValidator; notation: DoubleValidator.StandardNotation; locale: "C" }
        }
        SText {
            visible: input.text === "" && !input.activeFocus && tf.placeholder !== ""
            anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(18); anchors.verticalCenter: parent.verticalCenter
            text: tf.placeholder; size: 26; color: SimpleTheme.textTertiary
        }
    }
}
