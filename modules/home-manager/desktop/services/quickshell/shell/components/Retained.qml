import QtQuick

// Keeps the last value of something that isn't null. Used to keep displaying it whilst
// fading out.
QtObject {
    required property var source
    property var value: null

    onSourceChanged: {
        if (source !== null)
            value = source;
    }
    Component.onCompleted: value = source
}
