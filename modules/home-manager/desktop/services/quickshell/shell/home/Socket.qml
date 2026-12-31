import QtQuick
import QtWebSockets

// Only used by HomeAssistant
WebSocket {
    url: `${HomeAssistant.config.url.replace(/^http/, "ws")}/api/websocket`
    active: true
    onTextMessageReceived: message => HomeAssistant.receive(JSON.parse(message))
    onStatusChanged: status => {
        if (status === WebSocket.Error || status === WebSocket.Closed)
            Qt.callLater(HomeAssistant.fail);
    }
}
