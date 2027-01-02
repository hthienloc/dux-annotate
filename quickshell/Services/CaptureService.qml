pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Singleton {
    id: root

    property string imagePath: ""
    property string source: ""
    property int imageWidth: 0
    property int imageHeight: 0
    property bool hasAlpha: false
    property real openedAt: 0
    readonly property bool hasImage: imagePath !== ""

    signal imageOpened(string path, int width, int height)
    signal exportSucceeded(string action, string path)
    signal exportFailed(string message)

    function openFile(path) {
        Backend.call("editor.open", {
            "path": path,
            "source": "file"
        }, res => {
            if (res?.error)
                root.exportFailed(res.error);
        });
    }

    function openClipboard() {
        Backend.call("editor.openClipboard", null, res => {
            if (res?.error)
                root.exportFailed(res.error);
        });
    }

    function payloadParams(dataOrPath) {
        if (dataOrPath && dataOrPath.indexOf("data:") === 0)
            return { "dataUrl": dataOrPath };
        return { "srcPath": dataOrPath };
    }

    function copyImage(dataOrPath, callback, notify, frame, keepTemp, deleteTemp) {
        const params = payloadParams(dataOrPath);
        if (notify)
            params.notify = true;
        if (frame)
            params.frame = frame;
        if (keepTemp)
            params.keepTemp = true;
        if (deleteTemp)
            params.deleteTemp = true;
        Backend.call("export.copy", params, res => {
            if (res?.error) {
                root.exportFailed(res.error);
            } else {
                root.exportSucceeded("copy", "");
            }
            if (callback)
                callback(res);
        });
    }

    function saveImage(dataOrPath, outputPath, format, callback, notify, frame, deleteTemp) {
        const params = payloadParams(dataOrPath);
        if (outputPath)
            params.outputPath = outputPath;
        if (format)
            params.format = format;
        if (notify)
            params.notify = true;
        if (frame)
            params.frame = frame;
        if (deleteTemp)
            params.deleteTemp = true;
        Backend.call("export.save", params, res => {
            if (res?.error) {
                root.exportFailed(res.error);
            } else {
                root.exportSucceeded("save", res?.path || "");
            }
            if (callback)
                callback(res);
        });
    }

    function copyText(text, callback) {
        Backend.call("export.copyText", {
            "text": text
        }, res => {
            if (callback)
                callback(res);
        });
    }

    function runOCR(dataOrPath, lang, callback) {
        const params = payloadParams(dataOrPath);
        params.deleteTemp = true;
        if (lang)
            params.lang = lang;
        Backend.call("tools.ocr", params, res => {
            if (callback)
                callback(res);
        });
    }

    function scanQR(dataOrPath, callback) {
        const params = payloadParams(dataOrPath);
        params.deleteTemp = true;
        Backend.call("tools.qr", params, res => {
            if (callback)
                callback(res);
        });
    }

    function scanRegion(dataOrPath, lang, callback) {
        const params = payloadParams(dataOrPath);
        params.deleteTemp = true;
        if (lang)
            params.lang = lang;
        Backend.call("tools.scan", params, res => {
            if (callback)
                callback(res);
        });
    }

    Component.onCompleted: {
        Backend.subscribe("editor", data => {
            if (!data)
                return;
            if (data.action === "open" && data.path) {
                if (root.imagePath === data.path && root.openedAt === (data.openedAt || 0))
                    return;
                root.source = data.source || "file";
                root.imageWidth = data.width || 0;
                root.imageHeight = data.height || 0;
                root.hasAlpha = Boolean(data.hasAlpha);
                root.openedAt = data.openedAt || Date.now();
                root.imagePath = data.path;
                root.imageOpened(root.imagePath, root.imageWidth, root.imageHeight);
            } else if (data.action === "empty") {
                root.imagePath = "";
                root.source = "";
                root.imageWidth = 0;
                root.imageHeight = 0;
                root.hasAlpha = false;
                root.openedAt = 0;
            }
        });
    }
}
