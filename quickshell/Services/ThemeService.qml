pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.DCommon.Common

Singleton {
    id: root

    property bool available: false
    property string mode: "dark"
    property var palette: ({})

    readonly property string themeModePref: ConfigService.pref("themeMode", "auto")
    readonly property string colorSourcePref: ConfigService.pref("colorSource", "auto")
    readonly property bool isLightMode: themeModePref === "light" ? true : (themeModePref === "dark" ? false : mode === "light")
    readonly property bool usePresetPalette: colorSourcePref === "preset" || !available || (themeModePref !== "auto" && (themeModePref === "light") !== (mode === "light"))
    readonly property var lightPreset: ({
        "primary": "#6750A4",
        "on_primary": "#FFFFFF",
        "primary_container": "#EADDFF",
        "on_primary_container": "#21005D",
        "secondary": "#625B71",
        "secondary_container": "#E8DEF8",
        "on_secondary_container": "#1D192B",
        "tertiary": "#7D5260",
        "tertiary_container": "#FFD8E4",
        "on_tertiary_container": "#31111D",
        "surface": "#FEF7FF",
        "on_surface": "#1D1B20",
        "surface_variant": "#E7E0EC",
        "on_surface_variant": "#49454F",
        "surface_tint": "#6750A4",
        "background": "#FEF7FF",
        "outline": "#79747E",
        "outline_variant": "#CAC4D0",
        "surface_container_lowest": "#FFFFFF",
        "surface_container_low": "#F7F2FA",
        "surface_container": "#F3EDF7",
        "surface_container_high": "#ECE6F0",
        "surface_container_highest": "#E6E0E9",
        "surface_bright": "#FEF7FF",
        "surface_dim": "#DED8E1",
        "inverse_surface": "#322F35",
        "inverse_on_surface": "#F5EFF7",
        "error": "#B3261E",
        "on_error": "#FFFFFF",
        "error_container": "#F9DEDC",
        "on_error_container": "#410E0B"
    })
    readonly property var darkPreset: ({
        "primary": "#D0BCFF",
        "on_primary": "#381E72",
        "primary_container": "#4F378B",
        "on_primary_container": "#EADDFF",
        "secondary": "#CCC2DC",
        "secondary_container": "#4A4458",
        "on_secondary_container": "#E8DEF8",
        "tertiary": "#EFB8C8",
        "tertiary_container": "#633B48",
        "on_tertiary_container": "#FFD8E4",
        "surface": "#141218",
        "on_surface": "#E6E0E9",
        "surface_variant": "#49454F",
        "on_surface_variant": "#CAC4D0",
        "surface_tint": "#D0BCFF",
        "background": "#141218",
        "outline": "#938F99",
        "outline_variant": "#49454F",
        "surface_container_lowest": "#0F0D13",
        "surface_container_low": "#1D1B20",
        "surface_container": "#211F26",
        "surface_container_high": "#2B2930",
        "surface_container_highest": "#36343B",
        "surface_bright": "#3B383E",
        "surface_dim": "#141218",
        "inverse_surface": "#E6E0E9",
        "inverse_on_surface": "#322F35",
        "error": "#F2B8B5",
        "on_error": "#601410",
        "error_container": "#8C1D18",
        "on_error_container": "#F9DEDC"
    })
    readonly property bool backgroundBlurActive: ConfigService.pref("backgroundBlur", false) && ConfigService.pref("windowOpacity", 100) < 100
    readonly property bool blurLayersActive: backgroundBlurActive

    // Inside Flatpak XDG_CACHE_HOME is the sandbox cache; DMS writes to the host one.
    readonly property string xdgCacheDir: {
        const xdg = Quickshell.env(Quickshell.env("FLATPAK_ID") ? "HOST_XDG_CACHE_HOME" : "XDG_CACHE_HOME");
        if (xdg)
            return xdg;
        const home = Quickshell.env("HOME") || "/home";
        return home + "/.cache";
    }
    readonly property string dmsTypographyPath: xdgCacheDir + "/dms/dms-typography.json"

    readonly property FontSource typography: FontSource {
        source: ConfigService.pref("fontSource", "auto") === "system" ? "system" : "auto"
        dmsPath: root.dmsTypographyPath
    }
    readonly property real fontScale: typography.fontScale * ConfigService.pref("fontScale", 100) / 100

    // Prefs-backed overrides read by DC.Style (theme?.xxx / settings?.xxx).
    readonly property bool classicStyle: ConfigService.pref("interfaceStyle", "expressive") === "classic"
    readonly property real radiusStrength: ConfigService.pref("cornerRounding", 50)
    readonly property real fixedRadius: classicStyle ? Math.round(12 * radiusStrength / 50) : -1
    readonly property bool shapeMorph: !classicStyle
    readonly property bool pillControls: !classicStyle
    readonly property int densityLevel: ConfigService.pref("interfaceDensity", "standard") === "compact" ? -1 : 0
    readonly property real popupTransparency: ConfigService.pref("windowOpacity", 100) / 100
    readonly property real focusRingWidth: ConfigService.pref("focusRing", true) ? 2 : 0

    readonly property var springSpecs: ({
        "fastSpatial": [800, 33.9],
        "defaultSpatial": [380, 31.2],
        "slowSpatial": [200, 22.6],
        "fastEffects": [3800, 123.3],
        "defaultEffects": [1600, 80],
        "slowEffects": [800, 56.6]
    })
    readonly property var springDampingScales: [1.22, 1.0, 0.82]

    function springPreset(name) {
        const spec = springSpecs[name] || springSpecs.defaultEffects;
        const dampingScale = name.endsWith("Spatial") ? (springDampingScales[styleSettings.springBounce] ?? 1) : 1;
        return {
            "stiffness": spec[0],
            "damping": spec[1] * dampingScale,
            "mass": 1
        };
    }

    readonly property QtObject styleSettings: QtObject {
        readonly property bool reduceMotion: ConfigService.pref("reduceMotion", false)
        readonly property bool enableRippleEffects: ConfigService.pref("rippleEffects", true)
        readonly property bool scrollbarsEnabled: ConfigService.pref("scrollbars", true)
        readonly property bool toggleIndicatorsEnabled: ConfigService.pref("toggleIndicators", true)
        readonly property int springBounce: ConfigService.pref("springFeel", 1)
    }
    readonly property string toggleCheckedIcon: styleSettings.toggleIndicatorsEnabled ? "check" : ""
    readonly property string toggleUncheckedIcon: styleSettings.toggleIndicatorsEnabled ? "close" : ""
    readonly property real fontSizeXSmall: Math.round(fontScale * 10)
    readonly property real fontSizeSmall: Math.round(fontScale * 12)
    readonly property real fontSizeMedium: Math.round(fontScale * 14)
    readonly property real fontSizeLarge: Math.round(fontScale * 16)
    readonly property real fontSizeXLarge: Math.round(fontScale * 20)
    readonly property real fontSizeXXLarge: Math.round(fontScale * 28)
    readonly property real fontSizeDisplay: Math.round(fontScale * 36)
    readonly property real fontSizeDisplayLarge: Math.round(fontScale * 57)

    readonly property string defaultFontFamily: Fonts.sans
    readonly property string fontFamily: typography.fontFamily
    readonly property string monoFontFamily: typography.monoFontFamily
    readonly property string displayFontFamily: typography.displayFontFamily
    readonly property int fontWeight: typography.fontWeight

    function pick(key, fallback) {
        if (usePresetPalette) {
            const preset = isLightMode ? lightPreset : darkPreset;
            return preset[key] || fallback;
        }
        return (palette && palette[key]) ? palette[key] : fallback;
    }

    readonly property color contrastDark: "#000000"
    readonly property color contrastLight: "#ffffff"
    readonly property color primary: pick("primary", "#D0BCFF")
    readonly property color primaryText: pick("on_primary", "#381E72")
    readonly property color primaryContainer: pick("primary_container", "#4F378B")
    readonly property color secondary: pick("secondary", "#CCC2DC")
    readonly property color secondaryContainer: pick("secondary_container", "#4A4458")
    readonly property color tertiary: pick("tertiary", "#EFB8C8")
    readonly property color tertiaryContainer: pick("tertiary_container", "#633B48")
    readonly property color surface: pick("surface", "#141218")
    readonly property color surfaceText: pick("on_surface", "#E6E0E9")
    readonly property color surfaceVariant: pick("surface_variant", "#49454F")
    readonly property color surfaceVariantText: pick("on_surface_variant", "#CAC4D0")
    readonly property color surfaceTint: pick("surface_tint", primary)
    readonly property color background: pick("background", "#141218")
    readonly property color outline: pick("outline", "#938F99")
    readonly property color outlineVariant: pick("outline_variant", "#49454F")
    readonly property color surfaceContainerLowest: pick("surface_container_lowest", "#0F0D13")
    readonly property color surfaceContainerLow: pick("surface_container_low", "#1D1B20")
    readonly property color surfaceContainer: pick("surface_container", "#211F26")
    readonly property color surfaceContainerHigh: pick("surface_container_high", "#2B2930")
    readonly property color surfaceContainerHighest: pick("surface_container_highest", "#36343B")
    readonly property color surfaceBright: pick("surface_bright", "#3B383E")
    readonly property color surfaceDim: pick("surface_dim", "#141218")
    readonly property color hostSurface: surface
    readonly property color cardSurface: surfaceContainer
    readonly property color chipSurface: surfaceContainerHigh
    readonly property color chipSurfaceNested: surfaceContainerHighest
    readonly property color inverseSurface: pick("inverse_surface", "#E6E0E9")
    readonly property color inverseOnSurface: pick("inverse_on_surface", "#322F35")
    readonly property color error: pick("error", "#F2B8B5")
    readonly property color errorContainer: pick("error_container", "#8C1D18")
    readonly property color warning: "#FF9800"

    // on<Role> next to a <role> property parses as a signal handler; only Binding elements assign them.
    property color onSurface
    property color onPrimary
    property color onSurfaceVariant
    property color onPrimaryContainer
    property color onSecondaryContainer
    property color onTertiaryContainer
    property color onError
    property color onErrorContainer
    property color onSelectedContainer

    readonly property list<QtObject> roleBindings: [
        Binding {
            target: root
            property: "onSurface"
            value: root.pick("on_surface", root.surfaceText)
        },
        Binding {
            target: root
            property: "onPrimary"
            value: root.pick("on_primary", root.primaryText)
        },
        Binding {
            target: root
            property: "onSurfaceVariant"
            value: root.pick("on_surface_variant", root.surfaceVariantText)
        },
        Binding {
            target: root
            property: "onPrimaryContainer"
            value: root.pick("on_primary_container", root.surfaceText)
        },
        Binding {
            target: root
            property: "onSecondaryContainer"
            value: root.pick("on_secondary_container", root.surfaceText)
        },
        Binding {
            target: root
            property: "onTertiaryContainer"
            value: root.pick("on_tertiary_container", root.surfaceText)
        },
        Binding {
            target: root
            property: "onError"
            value: root.pick("on_error", "#601410")
        },
        Binding {
            target: root
            property: "onErrorContainer"
            value: root.pick("on_error_container", "#F9DEDC")
        },
        Binding {
            target: root
            property: "onSelectedContainer"
            value: root.pick("on_secondary_container", root.surfaceText)
        }
    ]

    // Layer outlines & tonal contrast tokens expected by Style.qml / DCard / DListItem
    readonly property real layerOutlineOpacity: 0.16
    readonly property real layerOutlineWidth: 1
    readonly property color outlineMedium: Qt.rgba(outline.r, outline.g, outline.b, layerOutlineOpacity)
    readonly property color outlineStrong: Qt.rgba(outline.r, outline.g, outline.b, 0.32)
    readonly property color selectedContainer: secondaryContainer
    readonly property color accentOnSelectedContainer: primary
    readonly property color accentOnPrimaryContainer: primary
    readonly property color windowSurface: surface

    Component.onCompleted: {
        Backend.subscribe("theme", data => {
            if (!data || typeof data !== "object")
                return;
            root.available = !!data.available;
            root.mode = data.mode || "dark";
            root.palette = data.palette || ({});
        });
    }
}
