import QtQuick 2.12
// Test mock: SimpleMapTapMenu loads a FactPanelController only with a drone (fence check); tests have none.
QtObject {
    function parameterExists(component, name) { return false }
    function getParameterFact(component, name, report) { return null }
}
