pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Singleton {
    id: root

    property string home: Quickshell.env("HOME") || "/home"
    readonly property bool connected: Backend.connected
    readonly property var capabilities: ({})
    property var userDirs: [
        { "key": "home", "name": "Home", "path": home, "iconName": "user-home" },
        { "key": "pictures", "name": "Pictures", "path": home + "/Pictures", "iconName": "folder-pictures" },
        { "key": "download", "name": "Downloads", "path": home + "/Downloads", "iconName": "folder-download" },
        { "key": "documents", "name": "Documents", "path": home + "/Documents", "iconName": "folder-documents" }
    ]

    property var watches: ({})
    property int nextWatch: 0

    signal watchEvent(var data)
    signal searchEvent(var data)

    function toFileUri(path) {
        if (!path)
            return "";
        if (path.startsWith("file://"))
            return path;
        return "file://" + path.split("/").map(seg => encodeURIComponent(seg)).join("/");
    }

    function fromFileUri(uri) {
        if (!uri)
            return "";
        if (!uri.startsWith("file://"))
            return uri.startsWith("/") ? uri : "";
        const raw = uri.slice(7);
        try {
            return decodeURIComponent(raw);
        } catch (e) {
            return raw;
        }
    }

    function listDirectory(path, opts, buildPayload, callback) {
        const safeOpts = opts || {};
        Backend.call("files.list", {
            "path": path,
            "showHidden": !!safeOpts.showHidden,
            "filters": safeOpts.filters || []
        }, res => {
            if (!callback)
                return;
            if (res && res.error) {
                callback({ "error": { "code": "ENOENT", "message": res.error } });
                return;
            }
            const entries = (res && res.entries) ? res.entries : [];
            callback(buildPayload(entries));
        });
    }

    function watch(path, options, callback) {
        const id = "w" + (++root.nextWatch);
        const opts = options || {};
        root.watches[id] = { "path": path, "options": opts };
        root.listDirectory(path, opts, entries => ({
            "path": path,
            "watchId": id,
            "topic": "files:" + id,
            "seq": 0,
            "entries": entries,
            "total": entries.length,
            "cursor": "",
            "watching": false,
            "pollOnFocus": false
        }), callback);
    }

    function unwatch(watchId) {
        delete root.watches[watchId];
    }

    function page(watchId, options, callback) {
        const st = root.watches[watchId];
        if (!st) {
            callback?.({ "error": { "code": "EINVAL", "message": "unknown watch" } });
            return;
        }
        const opts = options || st.options || {};
        st.options = opts;
        root.listDirectory(st.path, opts, entries => ({
            "path": st.path,
            "watchId": watchId,
            "seq": 0,
            "entries": entries,
            "total": entries.length,
            "cursor": ""
        }), callback);
    }

    function stat(path, callback) {
        Backend.call("files.stat", { "path": path }, res => {
            if (!callback)
                return;
            if (res && res.error)
                callback({ "error": { "code": "ENOENT", "message": res.error } });
            else
                callback({ "entry": res ? res.entry : null });
        });
    }

    function thumbnails(paths, size, watchId, callback) {
        callback?.({ "ok": true });
    }

    function count(paths, includeHidden, callback) {
        callback?.({ "counts": ({}) });
    }

    function refreshInfo() {
        if (!Backend.connected)
            return;
        Backend.call("files.info", null, res => {
            if (!res || res.error)
                return;
            if (res.home)
                root.home = res.home;
            if (res.userDirs)
                root.userDirs = res.userDirs;
        });
    }

    Component.onCompleted: refreshInfo()

    Connections {
        target: Backend
        function onConnectedChanged() {
            root.refreshInfo();
        }
    }
}
