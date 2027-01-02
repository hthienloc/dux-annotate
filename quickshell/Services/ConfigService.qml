pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Singleton {
    id: root

    // Temp-file directory and cross-boundary prefixes (keep in sync with core/internal/backend/constants.go and tempdir.go).
    property string tempDir: {
        const rt = (Quickshell.env("XDG_RUNTIME_DIR") || "").replace(/\/+$/, "");
        if (rt && rt.indexOf("/") === 0)
            return rt + "/dux-annotate";
        return (Quickshell.env("TMPDIR") || "/tmp").replace(/\/+$/, "") + "/dux-annotate";
    }
    readonly property string tempPrefixPin: "dux-annotate-pin-"
    readonly property string tempPrefixExport: "dux-annotate-export-"
    readonly property string tempPrefixClipboard: "dux-annotate-clipboard-"

    readonly property var configDefaults: ({
        "filenameTemplate": "screenshot_{date}_{time}",
        "defaultFormat": "png",
        "jpegQuality": 92,
        "webpQuality": 80,
        "stripExif": false,
        "closeOnSave": true,
        "closeOnCopy": true,
        "ocrLang": "eng"
    })

    readonly property var prefDefaults: ({
        "defaultTool": "arrow",
        "rememberToolColor": false,
        "defaultStrokeWidth": 8,
        "defaultPixelateIntensity": 8,
        "defaultSpotlightIntensity": 50,
        "defaultCalloutZoom": 150,
        "defaultTextFontSize": 36,
        "defaultTextBold": false,
        "defaultTextItalic": false,
        "defaultTextUnderline": false,
        "defaultTextBackground": false,
        "roundHighlighter": false,
        "stampOuterRing": false,
        "stampCounterFormat": "numeric",
        "autoApplyBackdrop": false,
        "defaultBackdropMode": "gradient",
        "defaultBackdropPadding": 5,
        "defaultBackdropRadius": 2,
        "defaultBackdropShadow": 50,
        "defaultBackdropAngle": 45,
        "watermarkEnabled": false,
        "watermarkText": "{date}",
        "watermarkOpacity": 25,
        "watermarkPosition": "bottom_right",
        "watermarkScale": 4,
        "exportToast": true,
        "showRecentHistory": true,
        "autoCopyOcr": false,
        "closeBehavior": "hide",
        "pinInitialWidth": 400,
        "pinMaxHeight": 0,
        "pinEdgeSpacing": 8,
        "pinAlwaysOnTop": true,
        "pinAutoMinimize": false,
        "pinAutoTile": true,
        "pinMinimizeDelay": 3000,
        "pinSpawnPosition": "top-right",
        "pinBorderWidth": 2,
        "pinBorderColor": "outlineVariant",
        "pinTransparentBg": true,
        "windowOpacity": 100,
        "roundRect": true,
        "themeMode": "auto",
        "colorSource": "auto",
        "palettePreset": "adaptive",
        "paletteVariant": "dark",
        "catppuccinVariant": "mocha",
        "customPaletteSlots": null,
        "interfaceStyle": "expressive",
        "cornerRounding": 50,
        "interfaceDensity": "standard",
        "fontSource": "auto",
        "fontScale": 100,
        "backgroundBlur": false,
        "springFeel": 1,
        "rippleEffects": true,
        "reduceMotion": false,
        "focusRing": true,
        "scrollbars": true,
        "toggleIndicators": true,
        "showCanvasBorder": true,
        "showToolbarBorder": true,
        "showShortcutHints": true,
        "radialHoverTrigger": true,
        "radialHoverDelay": 220,
        "radialPresets": null
    })

    property var config: Object.assign({
        "saveDir": "",
        "prefs": ({})
    }, configDefaults)

    // UI preferences stored under config.prefs; falls back to `fallback`, then `prefDefaults[key]`.
    function pref(key, fallback) {
        const prefs = root.config.prefs;
        if (prefs && prefs[key] !== undefined && prefs[key] !== null)
            return prefs[key];
        return fallback !== undefined ? fallback : root.prefDefaults[key];
    }

    function isPrefModified(key, fallback) {
        const prefs = root.config.prefs;
        if (!prefs || prefs[key] === undefined || prefs[key] === null)
            return false;
        const defVal = fallback !== undefined ? fallback : root.prefDefaults[key];
        const val = prefs[key];
        if (val === defVal)
            return false;
        if (typeof val !== "object" || typeof defVal !== "object" || !val || !defVal)
            return true;
        return JSON.stringify(val) !== JSON.stringify(defVal);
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
        Backend.call("files.info", null, res => {
            if (res && typeof res.tempDir === "string" && res.tempDir !== "")
                root.tempDir = res.tempDir;
        });
    }
}
