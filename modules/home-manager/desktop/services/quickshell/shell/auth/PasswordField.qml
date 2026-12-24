import QtQuick
import qs.components
import qs.services

Item {
    id: root

    readonly property bool hasError: Auth.error !== ""

    Component.onCompleted: input.forceActiveFocus()

    Connections {
        target: Auth

        function onFailed(): void {
            input.clear();
            shake.restart();
        }

        function onFlowChanged(): void {
            input.clear();
        }
    }

    Item {
        id: content

        width: parent.width
        height: parent.height

        SequentialAnimation {
            id: shake

            loops: 2

            NumberAnimation {
                target: content
                property: "x"
                to: 6
                duration: 45
            }

            NumberAnimation {
                target: content
                property: "x"
                to: -6
                duration: 90
            }

            NumberAnimation {
                target: content
                property: "x"
                to: 0
                duration: 45
            }
        }

        StyledText {
            id: icon

            x: 16
            height: parent.height
            color: root.hasError ? Theme.red : Theme.muted
            font.pixelSize: 17
            text: Auth.scanning ? "󰈷" : "󰌾"
        }

        TextInput {
            id: input

            anchors {
                left: icon.right
                right: status.left
                leftMargin: 12
                rightMargin: 12
            }
            height: parent.height
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            readOnly: Auth.busy
            opacity: Auth.busy ? 0.5 : 1
            echoMode: Auth.flow?.responseVisible ? TextInput.Normal : TextInput.Password
            passwordCharacter: "●"
            color: Theme.text
            selectionColor: Theme.accent
            selectedTextColor: Theme.background
            font.family: Theme.font
            font.pixelSize: 15
            font.weight: Font.DemiBold

            onTextEdited: Auth.error = ""
            onAccepted: Auth.submit(text)
            Keys.onEscapePressed: Auth.cancel()

            StyledText {
                visible: input.text === ""
                width: parent.width
                height: parent.height
                elide: Text.ElideRight
                textFormat: Text.PlainText
                color: root.hasError ? Theme.red : Theme.muted
                text: root.hasError ? Auth.error : Auth.scanning ? "Scan fingerprint" : Auth.flow?.inputPrompt.replace(/:\s*$/, "") || "Password"
            }
        }

        StyledText {
            id: status

            anchors {
                right: cancel.left
                rightMargin: text ? 12 : 0
            }
            height: parent.height
            color: Theme.muted
            font.pixelSize: 13
            text: Auth.checking ? "Checking" : Auth.queued !== "" ? "Waiting for reader" : ""
        }

        StyledText {
            id: cancel

            anchors {
                right: parent.right
                rightMargin: 16
            }
            height: parent.height
            color: mouse.containsMouse ? Theme.red : Theme.muted
            font.pixelSize: 16
            text: "󰅖"

            MouseArea {
                id: mouse

                anchors.fill: parent
                anchors.margins: -6
                hoverEnabled: true
                onClicked: Auth.cancel()
            }
        }
    }
}
