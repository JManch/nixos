pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Polkit

// Polkit agent, which asks for a password when an application wants to do something
// that requires admin permissions
Singleton {
    id: root

    readonly property AuthFlow flow: agent.flow
    // Waits until the screen is unlocked
    readonly property bool active: flow !== null && !Notifs.paused
    // Screen that was focused when the request was made
    property string monitor

    // Copied because they have to outlive the request for the closing animation
    property string message
    property string action

    // Password was sent but we don't have an answer yet
    property bool checking: false
    // Entered whilst waiting for the fingerprint reader. PAM only asks for a password
    // once the reader has timed out.
    property string queued
    readonly property bool busy: checking || queued !== ""
    readonly property bool scanning: flow !== null && !flow.isResponseRequired && !checking && flow.supplementaryMessage !== ""
    property string error

    signal failed

    function submit(response: string): void {
        if (!flow || busy || response === "")
            return;
        error = "";
        if (!flow.isResponseRequired) {
            queued = response;
            return;
        }
        checking = true;
        flow.submit(response);
    }

    function cancel(): void {
        flow?.cancelAuthenticationRequest();
    }

    function reset(): void {
        checking = false;
        queued = "";
        error = "";
    }

    onFlowChanged: reset()
    onActiveChanged: {
        if (active) {
            monitor = Panels.focusedScreen;
            Panels.closeLauncher();
            Panels.closeControl();
        }
    }

    PolkitAgent {
        id: agent

        onAuthenticationRequestStarted: {
            root.message = flow.message;
            root.action = flow.actionId;
        }
    }

    Connections {
        target: root.flow

        function onIsResponseRequiredChanged(): void {
            if (!root.flow.isResponseRequired || root.queued === "")
                return;
            const response = root.queued;
            root.queued = "";
            root.submit(response);
        }

        // Such as a fingerprint that doesn't match
        function onSupplementaryMessageChanged(): void {
            if (root.flow.supplementaryIsError)
                root.error = root.flow.supplementaryMessage;
        }

        // Another attempt starts by itself
        function onAuthenticationFailed(): void {
            const checked = root.checking;
            root.reset();
            root.error = checked ? "Incorrect password" : "Authentication failed";
            root.failed();
        }
    }
}
