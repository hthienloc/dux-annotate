pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services

FloatingWindow {
    id: settingsModal

    signal closeRequested

    property int currentTabIndex: 0
    property bool isCompactMode: width < 680
    property bool menuVisible: false
    readonly property bool compactSearch: isCompactMode && menuVisible && sidebar.query.trim() !== ""

    readonly property var categoryGroups: [
        [
            {
                "id": "general",
                "flatIndex": 0,
                "icon": "tune",
                "accent": "blue",
                "title": I18n.tr("General"),
                "hint": I18n.tr("Export, workflow, and OCR"),
                "page": "GeneralPage.qml"
            },
            {
                "id": "appearance",
                "flatIndex": 1,
                "icon": "palette",
                "accent": "purple",
                "title": I18n.tr("Appearance"),
                "hint": I18n.tr("Theme, palette, typography"),
                "page": "AppearancePage.qml"
            },
            {
                "id": "motion",
                "flatIndex": 2,
                "icon": "animation",
                "accent": "purple",
                "title": I18n.tr("Motion & A11y"),
                "hint": I18n.tr("Animations and accessibility"),
                "page": "MotionA11yPage.qml"
            }
        ],
        [
            {
                "id": "editor",
                "flatIndex": 3,
                "icon": "brush",
                "accent": "teal",
                "title": I18n.tr("Tools"),
                "hint": I18n.tr("Defaults, shapes, toolbar"),
                "page": "EditorPage.qml"
            },
            {
                "id": "backdrop",
                "flatIndex": 4,
                "icon": "crop_free",
                "accent": "teal",
                "title": I18n.tr("Backdrop"),
                "hint": I18n.tr("Frame, shadow, and guides"),
                "page": "BackdropPage.qml"
            },
            {
                "id": "watermark",
                "flatIndex": 5,
                "icon": "branding_watermark",
                "accent": "teal",
                "title": I18n.tr("Watermark"),
                "hint": I18n.tr("Text, position, opacity, size"),
                "page": "WatermarkPage.qml"
            },
            {
                "id": "radial",
                "flatIndex": 6,
                "icon": "donut_large",
                "accent": "pink",
                "title": I18n.tr("Radial Menu"),
                "hint": I18n.tr("Presets and hover trigger"),
                "page": "RadialMenuPage.qml"
            }
        ],
        [
            {
                "id": "pin",
                "flatIndex": 7,
                "icon": "push_pin",
                "accent": "orange",
                "title": I18n.tr("Pin"),
                "hint": I18n.tr("Floating window behavior"),
                "page": "PinPage.qml"
            },
            {
                "id": "shortcuts",
                "flatIndex": 8,
                "icon": "keyboard",
                "accent": "pink",
                "title": I18n.tr("Shortcuts"),
                "hint": I18n.tr("Keyboard shortcuts"),
                "page": "ShortcutsCliPage.qml"
            },
            {
                "id": "cli",
                "flatIndex": 9,
                "icon": "terminal",
                "accent": "blue",
                "title": I18n.tr("CLI & IPC"),
                "hint": I18n.tr("Pipelines and commands"),
                "page": "CliPage.qml"
            },
            {
                "id": "about",
                "flatIndex": 10,
                "icon": "info",
                "accent": "blue",
                "title": I18n.tr("About"),
                "hint": I18n.tr("Version, stack, and license"),
                "page": "AboutPage.qml"
            }
        ]
    ]

    readonly property var categories: {
        const list = [];
        for (const group of categoryGroups) {
            for (const cat of group)
                list.push(cat);
        }
        return list;
    }

    readonly property var searchIndex: [
        { "category": "general", "keywords": "default format png jpg webp pdf save export jpeg webp quality compression slider save directory folder pictures path output copy on save clipboard filename template pattern naming date time strip exif metadata privacy done action finish close after copy exit close after save close behavior keep running quit daemon toast notifications banner status recent history start empty screen thumbnails ocr language tesseract eng vie auto copy ocr" },
        { "category": "appearance", "keywords": "theme mode auto light dark color source palette preset adaptive classic tailwind nord dracula gruvbox catppuccin latte frappe macchiato mocha everforest rose pine kanagawa tokyo night synthwave dux violet custom toolbar slot swatch dms accent interface style expressive classic corner rounding radius density compact standard comfortable spacious padding font source family scale typography window opacity blur" },
        { "category": "motion", "keywords": "motion spring feel smooth balanced playful ripple effects animation reduce motion accessibility focus ring scrollbars toggle indicators check x switch" },
        { "category": "editor", "keywords": "default annotation tool select pen line arrow rect rectangle ellipse text pixelate redact stamp highlighter eraser crop stroke width thickness size slider blur intensity spotlight dim callout magnifier zoom font size bold italic underline background round rectangle corners highlighter outer contrast ring stamp format numeric alpha roman remember last tool color slot persist toolbar border shortcut hints" },
        { "category": "backdrop", "keywords": "backdrop mode frame solid gradient wallpaper none auto apply padding radius corner shadow strength angle degrees pixel grid guides zoom canvas border outline" },
        { "category": "watermark", "keywords": "watermark text stamp user date time enable default position corner center top bottom left right opacity transparency size scale height" },
        { "category": "radial", "keywords": "radial menu wheel presets slot 1 2 3 4 5 6 7 8 tool disabled pen line arrow rect ellipse text pixelate redact stamp highlighter spotlight callout eraser color primary hex thickness size intensity opacity transparency right click hover trigger delay reset defaults" },
        { "category": "pin", "keywords": "pin opacity transparency floating window always on top spawn corner top left right bottom center initial width max height limit edge spacing margin border width color outline primary transparent frame background auto tiling minimize delay timeout pill collapse idle stack pins" },
        { "category": "shortcuts", "keywords": "shortcuts keybindings remap reset defaults pen line arrow rect select tab magnifier loupe backdrop watermark undo redo duplicate pan zoom crop reset copy save pin open paste preview history custom keybindings" },
        { "category": "cli", "keywords": "cli ipc pipeline command dms grim slurp stdin open file restart kill version clipboard config history show" },
        { "category": "about", "keywords": "about version license mit open source application id org.duxlabs.annotate capabilities ocr qr pin blur redact wayland quickshell go" }
    ]

    readonly property var matchCounts: {
        const needle = sidebar.query.trim().toLowerCase();
        const counts = {};
        for (const cat of categories)
            counts[cat.id] = 0;
        if (needle === "")
            return counts;
        for (const cat of categories) {
            if (cat.title.toLowerCase().includes(needle) || cat.hint.toLowerCase().includes(needle))
                counts[cat.id] += 1;
        }
        for (const entry of searchIndex) {
            if (entry.keywords.includes(needle))
                counts[entry.category] += 1;
        }
        return counts;
    }

    function show() {
        visible = true;
        if (!isCompactMode)
            sidebar.focusSearch();
    }

    function hide() {
        visible = false;
        sidebar.clearSearch();
        closeRequested();
    }

    onClosed: hide()
    onIsCompactModeChanged: menuVisible = false

    title: I18n.tr("Annotate Settings")
    implicitWidth: 880
    implicitHeight: 600
    minimumSize: Qt.size(540, 440)
    color: Style.surface
    surfaceFormat.opaque: false
    visible: false

    Loader {
        active: Style.blurLayersActive || ThemeService.backgroundBlurActive

        sourceComponent: WindowBlur {
            targetWindow: settingsModal
            blurWidth: settingsModal.width
            blurHeight: settingsModal.height
        }
    }

    FocusScope {
        anchors.fill: parent
        focus: true

        readonly property bool isFloatingWindowSurface: true
        readonly property color surfaceColor: settingsModal.color

        LayoutMirroring.enabled: I18n.isRtl
        LayoutMirroring.childrenInherit: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                if (!sidebar.clearSearch() && !sidebar.clearHighlight())
                    settingsModal.hide();
                event.accepted = true;
                return;
            }
            if (contentScope.activeFocus || !sidebar.visible)
                return;
            switch (event.key) {
            case Qt.Key_Down:
            case Qt.Key_J:
                sidebar.moveHighlight(1);
                break;
            case Qt.Key_Up:
            case Qt.Key_K:
                sidebar.moveHighlight(-1);
                break;
            case Qt.Key_Return:
            case Qt.Key_Enter:
                if (!sidebar.selectHighlighted())
                    return;
                break;
            default:
                return;
            }
            event.accepted = true;
        }

        Column {
            anchors.fill: parent
            topPadding: header.integrated ? 0 : header.height
            spacing: 0

            Item {
                width: parent.width
                height: parent.height - parent.topPadding
                clip: true

                SettingsSidebar {
                    id: sidebar

                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: settingsModal.compactSearch ? undefined : parent.bottom
                    height: settingsModal.compactSearch ? implicitHeight : undefined
                    width: settingsModal.isCompactMode ? parent.width : implicitWidth
                    visible: settingsModal.isCompactMode ? settingsModal.menuVisible : true
                    compact: settingsModal.isCompactMode
                    fieldOnly: settingsModal.compactSearch
                    categoryGroups: settingsModal.categoryGroups
                    flatCategories: settingsModal.categories
                    currentIndex: settingsModal.currentTabIndex
                    matchCounts: settingsModal.matchCounts
                    onCategorySelected: index => {
                        settingsModal.currentTabIndex = index;
                        if (settingsModal.isCompactMode)
                            settingsModal.menuVisible = false;
                    }
                    onSearchAccepted: {
                        if (settingsModal.isCompactMode)
                            settingsModal.menuVisible = false;
                    }
                    onQueryChanged: {
                        const needle = query.trim().toLowerCase();
                        if (needle === "")
                            return;
                        for (let i = 0; i < settingsModal.categories.length; i++) {
                            const id = settingsModal.categories[i].id;
                            if ((settingsModal.matchCounts[id] ?? 0) > 0) {
                                settingsModal.currentTabIndex = i;
                                break;
                            }
                        }
                    }
                }

                FocusScope {
                    id: contentScope

                    anchors.left: settingsModal.isCompactMode ? (settingsModal.menuVisible && !settingsModal.compactSearch ? sidebar.right : parent.left) : sidebar.right
                    anchors.right: parent.right
                    anchors.top: settingsModal.compactSearch ? sidebar.bottom : parent.top
                    anchors.bottom: parent.bottom

                    Rectangle {
                        anchors.fill: parent
                        color: Style.surface

                        Rectangle {
                            anchors.left: parent.left
                            width: Style.dividerWidth
                            height: parent.height
                            color: Style.outlineVariant
                            opacity: 0.5
                            visible: !settingsModal.isCompactMode
                        }
                    }

                    Loader {
                        id: pageLoader
                        anchors.fill: parent
                        anchors.topMargin: header.integrated && header.ownsPageHeader ? header.height : 0
                        source: settingsModal.categories[settingsModal.currentTabIndex]?.page ?? "GeneralPage.qml"
                    }

                    Binding {
                        target: pageLoader.item
                        property: "searchQuery"
                        value: sidebar.query
                        when: pageLoader.item !== null && "searchQuery" in pageLoader.item
                    }
                }
            }
        }

        DWindowHeader {
            id: header

            readonly property bool integrated: !settingsModal.isCompactMode
            readonly property bool ownsPageHeader: integrated && !compositorDecorated

            anchors.right: parent.right
            width: integrated ? buttonsReserve : parent.width
            visible: !integrated || ownsPageHeader
            controls: windowControls
            title: integrated ? "" : (settingsModal.menuVisible ? I18n.tr("Settings") : (settingsModal.categories[settingsModal.currentTabIndex]?.title ?? I18n.tr("Settings")))
            onCloseRequested: settingsModal.hide()

            DActionButton {
                visible: settingsModal.isCompactMode
                iconName: settingsModal.menuVisible ? "arrow_back" : "menu"
                buttonSize: Style.buttonHeightXXS
                Accessible.name: I18n.tr("Menu")
                onClicked: settingsModal.menuVisible = !settingsModal.menuVisible
            }
        }
    }

    FloatingWindowControls {
        id: windowControls
        targetWindow: settingsModal
    }
}
