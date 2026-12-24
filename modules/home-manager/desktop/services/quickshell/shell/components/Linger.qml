import QtQuick
import qs.services

// Active for as long as something else and then a bit longer, so that a window stays
// around for its closing animation
Timer {
    id: root

    required property bool source
    property bool active: source

    interval: Theme.normal
    onSourceChanged: {
        if (source) {
            stop();
            active = true;
        } else {
            restart();
        }
    }
    onTriggered: active = false
    // Otherwise it would end at the same time as the source
    Component.onCompleted: active = source
}
