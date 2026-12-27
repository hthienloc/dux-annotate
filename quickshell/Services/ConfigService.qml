pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Singleton {
    id: root

    property var config: ({
        "saveDir": "",
        "filenameTemplate": "dux-annotate-{date}-{time}",
        "defaultFormat": "png",
        "jpegQuality": 92,
        "webpQuality": 80,
        "copyOnSave": false,
        "stripExif": false,
        "closeOnSave": true,
        "closeOnCopy": true,
        "ocrLang": "eng",
        "prefs": ({})
    })

    readonly property var configDefaults: ({
        "filenameTemplate": "dux-annotate-{date}-{time}",
        "defaultFormat": "png",
        "jpegQuality": 92,
        "webpQuality": 80,
        "copyOnSave": false,
        "stripExif": false,
        "closeOnSave": true,
        "closeOnCopy": true,
        "ocrLang": "eng"
    })

    // UI preferences stored under config.prefs; `fallback` is used until the user sets a value.
    function pref(key, fallback) {
        const prefs = root.config.prefs;
        return prefs && prefs[key] !== undefined && prefs[key] !== null ? prefs[key] : fallback;
    }

    function isPrefModified(key, fallback) {
        const prefs = root.config.prefs;
        if (!prefs || prefs[key] === undefined || prefs[key] === null)
            return false;
        return JSON.stringify(prefs[key]) !== JSON.stringify(fallback);
    }

    function isConfigModified(key) {
        if (root.configDefaults[key] === undefined)
            return false;
        return root.config[key] !== root.configDefaults[key];
    }

    function resetConfig(key) {
        if (root.configDefaults[key] === undefined)
            return;
        root.setConfig({ [key]: root.configDefaults[key] }, null);
    }

    function setPref(key, value) {
        root.setConfig({ "prefs": ({ [key]: value }) }, null);
    }

    function resetPref(key) {
        root.setConfig({ "prefs": ({ [key]: null }) }, null);
    }

    function setConfig(patch, callback) {
        Backend.call("config.set", patch, res => {
            if (res?.error)
                console.warn("config.set failed:", res.error);
            else if (res)
                root.config = res;
            if (callback)
                callback(res);
        });
    }

    Component.onCompleted: {
        Backend.subscribe("config", data => {
            if (data && typeof data === "object" && !data.error)
                root.config = data;
        });
    }
}
