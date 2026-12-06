import QtQuick 2.12
// Test mock: channel values come from a test through channelRCValueChanged
QtObject {
    property int channelCount: 0
    signal channelRCValueChanged(int channel, int rcValue)
}
