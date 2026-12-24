import QtQuick
import Quickshell.Services.Notifications

// Notification objects are destroyed when closed so the content is copied to keep
// it available in the history
QtObject {
    id: root

    // Null once the notification has been closed
    property Notification notification: null
    property string summary
    property string body
    property string appName
    property string appIcon
    property string image
    property int urgency: NotificationUrgency.Normal
    property bool isTransient
    property string syncKey
    property int count: 1
    // Percentage from the "value" hint, negative if not given
    property int progress: -1
    property date time
    property int timeout
    property bool hovered: false
    // Whether it's on the screen rather than in the history
    property bool shown: false

    readonly property var actions: notification?.actions ?? []
    // Triggered by clicking the notification
    readonly property var defaultAction: actions.find(a => a.identifier === "default") ?? null
    // The hint is our own, for things that matter but aren't alarming
    readonly property bool ignoresDnd: urgency === NotificationUrgency.Critical || notification?.hints["x-ignore-dnd"] === true

    signal expired
    // Closed by the application or one of our own actions
    signal closed
    // The application changed the content
    signal updated

    property Connections connections: Connections {
        target: root.notification

        function onClosed(): void {
            root.closed();
        }

        // Applications can replace a notification for as long as it's open, which only
        // changes its properties. Several change at once.
        function onSummaryChanged(): void {
            changes.restart();
        }
        function onBodyChanged(): void {
            changes.restart();
        }
        function onImageChanged(): void {
            changes.restart();
        }
        function onHintsChanged(): void {
            changes.restart();
        }
    }

    property Timer changes: Timer {
        interval: 0
        onTriggered: {
            if (root.notification) {
                root.assign(root.notification);
                root.updated();
            }
        }
    }

    function assign(n: Notification): void {
        const previous = notification;
        notification = n;
        summary = n.summary;
        body = n.body;
        appName = n.appName;
        appIcon = n.appIcon;
        image = n.image;
        urgency = n.urgency;
        isTransient = n.transient;
        progress = n.hints.value ?? -1;
        time = new Date();
        // 0 means never expire, negative means it is up to us
        timeout = n.expireTimeout >= 0 ? n.expireTimeout : urgency === NotificationUrgency.Critical ? 0 : 10000;
        if (previous !== n)
            previous?.dismiss();
        if (timer.running)
            timer.restart();
    }

    property Timer timer: Timer {
        interval: root.timeout
        // The time restarts after hovering
        running: root.shown && root.timeout > 0 && !root.hovered && !Notifs.paused
        onTriggered: root.expired()
    }
}
