pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.DCommon.Common

Singleton {
    id: root

    readonly property string socketPath: Quickshell.env("DUX_ANNOTATE_SOCKET")
    readonly property bool connected: socket.linkUp
    property string version: ""

    property var pendingCalls: ({})
    property var topicHandlers: ({})
    property int lastCallId: 0

    signal showRequested
    signal hideRequested
    signal toggleRequested
    signal pinOpenRequested(string path, bool restoreEditor, var frame)

    function call(method, params, callback) {
        if (!root.connected) {
            callback?.({
                "error": "not connected to the backend"
            });
            return;
        }
        const request = {
            "id": ++root.lastCallId,
            "method": method
        };
        if (params)
            request.params = params;
        if (callback)
            root.pendingCalls[request.id] = callback;
        socket.send(request);
    }

    function subscribe(topic, handler) {
        const handlers = root.topicHandlers[topic] || [];
        handlers.push(handler);
        root.topicHandlers[topic] = handlers;
        if (root.connected && handlers.length === 1)
            root.call("subscribe", {
                "topics": [topic]
            }, null);
    }

    function quit() {
        if (!root.connected) {
            Qt.quit();
            return;
        }
        root.call("ui.quit", null, null);
    }

    function handleLine(line) {
        if (!line)
            return;
        let message;
        try {
            message = JSON.parse(line);
        } catch (e) {
            console.warn("backend sent a line that is not JSON:", line.substring(0, 200));
            return;
        }
        if (!message || typeof message !== "object")
            return;
        if (message.event) {
            for (const handler of root.topicHandlers[message.event] || [])
                handler(message.data || {});
            return;
        }
        const callback = root.pendingCalls[message.id];
        if (!callback)
            return;
        delete root.pendingCalls[message.id];
        callback(message.error ? {
            "error": message.error
        } : message.result || {});
    }

    function failPendingCalls() {
        const callbacks = root.pendingCalls;
        root.pendingCalls = ({});
        for (const id in callbacks)
            callbacks[id]({
                "error": "disconnected from the backend"
            });
    }

    Component.onCompleted: {
        root.subscribe("ui", data => {
            if (data.action === "show")
                root.showRequested();
            else if (data.action === "hide")
                root.hideRequested();
            else if (data.action === "toggle")
                root.toggleRequested();
        });
        root.subscribe("pin", data => {
            if (data.action === "open" && data.path)
                root.pinOpenRequested(data.path, Boolean(data.restoreEditor), data.frame || null);
        });
        socket.connected = root.socketPath !== "";
    }

    DSocket {
        id: socket

        path: root.socketPath
        connected: false

        parser: SplitParser {
            onRead: line => root.handleLine(line)
        }

        onConnectionStateChanged: {
            if (!socket.linkUp) {
                root.failPendingCalls();
                return;
            }
            root.call("subscribe", {
                "topics": Object.keys(root.topicHandlers)
            }, null);
            root.call("version", null, info => root.version = info?.version || "");
        }
    }
}
