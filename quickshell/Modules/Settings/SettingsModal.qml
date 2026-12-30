pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.DCommon.Common
import qs.DCommon.FileBrowser
import qs.DCommon.Widgets
import qs.Services

FocusScope {
    id: settingsModal

    signal closeRequested

    property bool opened: false
    readonly property bool active: opened || surface.opacity > 0
    property int currentTabIndex: 0
    property bool isCompactMode: surface.width < 680
    property bool menuVisible: false
    property bool folderPickerOpen: false
    property string folderPickerTitle: ""
    property string folderPickerStartPath: ""
    property var folderPickerCallback: null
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
                "id": "cli",
                "flatIndex": 8,
                "icon": "terminal",
                "accent": "blue",
                "title": I18n.tr("CLI & IPC"),
                "hint": I18n.tr("Pipelines and commands"),
                "page": "CliPage.qml"
            },
            {
                "id": "about",
                "flatIndex": 9,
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
        { "category": "general", "keywords": "default format png jpg webp pdf save export jpeg webp quality compression slider save directory folder pictures path output filename template pattern naming date time strip exif metadata privacy close after copy exit close after save close behavior keep running quit daemon toast notifications banner status recent history start empty screen thumbnails scan qr ocr language tesseract eng vie auto copy ocr" },
        { "category": "appearance", "keywords": "theme mode auto light dark interface style expressive classic corner rounding radius density compact standard padding font source family scale typography window opacity blur" },
        { "category": "motion", "keywords": "motion spring feel smooth balanced playful ripple effects animation reduce motion accessibility focus ring scrollbars toggle indicators check x switch" },
        { "category": "editor", "keywords": "default annotation tool select pen line arrow rect rectangle ellipse text pixelate redact stamp highlighter crop stroke width thickness size slider spotlight dim callout magnifier zoom font size bold italic underline background round rectangle corners highlighter outer contrast ring stamp format numeric alpha roman remember last tool color slot persist toolbar border shortcut hints palette preset adaptive classic nord dracula gruvbox catppuccin latte frappe macchiato mocha everforest rose pine kanagawa tokyo night synthwave dux violet custom swatch dms accent" },
        { "category": "backdrop", "keywords": "backdrop mode frame solid gradient auto apply padding radius corner shadow strength angle degrees canvas border outline" },
        { "category": "watermark", "keywords": "watermark text stamp user date time enable default position corner center top bottom left right opacity transparency size scale height" },
        { "category": "radial", "keywords": "radial menu wheel presets slot 1 2 3 4 5 6 7 8 tool disabled pen line arrow rect ellipse text pixelate redact stamp highlighter spotlight callout color primary hex thickness size intensity right click hover trigger delay reset defaults" },
        { "category": "pin", "keywords": "pin floating window always on top spawn corner top left right bottom center initial width max height limit edge spacing margin border width color outline primary transparent frame background auto tiling minimize delay timeout pill collapse idle stack pins" },
        { "category": "cli", "keywords": "cli ipc pipeline command dms grim slurp stdin open file restart kill version clipboard config history clear delete scan tools.scan tools.ocr tools.qr theme.get ui.quit editor.get pin.insets show" },
        { "category": "about", "keywords": "about version license mit open source application id org.duxlabs.annotate capabilities ocr qr pin pixelate redact wayland quickshell go" }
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

    function resetFolderPicker() {
        folderPickerOpen = false;
        folderPickerCallback = null;
    }

    function closeFolderPicker() {
        resetFolderPicker();
        if (opened)
            contentScope.forceActiveFocus();
    }

    function hide() {
        resetFolderPicker();
        sidebar.clearSearch();
        closeRequested();
    }

    Component.onCompleted: {
        if (opened) {
            forceActiveFocus();
            if (!isCompactMode)
                sidebar.focusSearch();
        }
    }

    onOpenedChanged: {
        if (opened) {
            forceActiveFocus();
            if (!isCompactMode)
                sidebar.focusSearch();
        } else {
            resetFolderPicker();
            sidebar.clearSearch();
        }
    }
    onCurrentTabIndexChanged: {
        if (folderPickerOpen)
            closeFolderPicker();
    }
    onIsCompactModeChanged: menuVisible = false

    readonly property color surfaceColor: Style.surfaceContainer
    readonly property real surfaceRadius: Style.cornerRadiusXL

    anchors.fill: parent
    focus: opened
    visible: opened || surface.opacity > 0
    LayoutMirroring.enabled: I18n.isRtl
    LayoutMirroring.childrenInherit: true

    // Backdrop scrim matching DDialog.
    Rectangle {
        anchors.fill: parent
        color: Style.backdropColor
        opacity: settingsModal.opened ? Style.scrimAlpha : 0

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            enabled: settingsModal.opened
            onClicked: settingsModal.hide()
        }

        Behavior on opacity {
            enabled: !Style.reduceMotion
            DAnim {
                duration: Style.expressiveDurations.expressiveEffects
                easing.bezierCurve: Style.expressiveCurves.expressiveEffects
            }
        }
    }

    Keys.onPressed: event => {
        if (event.isAutoRepeat || !settingsModal.opened)
            return;
        if (event.key === Qt.Key_Escape) {
            if (settingsModal.folderPickerOpen) {
                settingsModal.closeFolderPicker();
            } else if (!sidebar.clearSearch() && !sidebar.clearHighlight()) {
                settingsModal.hide();
            }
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

    Item {
        id: surface

        anchors.centerIn: parent
        width: Math.max(0, Math.min(920, parent.width - Style.spacingL * 2))
        height: Math.max(0, Math.min(640, parent.height - Style.spacingL * 2))
        enabled: settingsModal.opened && !settingsModal.folderPickerOpen
        property real entryScale: settingsModal.opened ? 1 : Style.popupEnterScale
        scale: Math.min(1, entryScale)
        opacity: settingsModal.opened ? 1 : 0

        Behavior on entryScale {
            enabled: !Style.reduceMotion
            DAnim {
                duration: Style.expressiveDurations.expressiveDefaultSpatial
                easing.bezierCurve: Style.expressiveCurves.expressiveDefaultSpatial
            }
        }
        Behavior on opacity {
            enabled: !Style.reduceMotion
            DAnim {
                duration: Style.expressiveDurations.expressiveEffects
                easing.bezierCurve: Style.expressiveCurves.expressiveEffects
            }
        }

        ElevationShadow {
            anchors.fill: parent
            level: Style.elevationLevel3
            targetRadius: settingsModal.surfaceRadius
            targetColor: settingsModal.surfaceColor
            borderWidth: Style.layerOutlineWidth
            borderColor: Style.outlineMedium
            shadowEnabled: Style.elevationEnabled
        }

        // Absorb clicks inside the dialog surface so they don't dismiss via scrim.
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
        }

        ClippingRectangle {
            anchors.fill: parent
            radius: settingsModal.surfaceRadius
            color: settingsModal.surfaceColor

            Column {
                anchors.fill: parent
                topPadding: settingsModal.isCompactMode ? compactHeader.height : 0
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
                            color: settingsModal.surfaceColor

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
                            source: settingsModal.categories[settingsModal.currentTabIndex]?.page ?? "GeneralPage.qml"
                        }

                        Connections {
                            target: pageLoader.item
                            ignoreUnknownSignals: true

                            function onFolderPickerRequested(title, startPath, callback) {
                                settingsModal.folderPickerTitle = title;
                                settingsModal.folderPickerStartPath = startPath;
                                settingsModal.folderPickerCallback = callback;
                                settingsModal.folderPickerOpen = true;
                            }
                        }

                        Binding {
                            target: pageLoader.item
                            property: "searchQuery"
                            value: sidebar.query
                            when: pageLoader.item !== null && "searchQuery" in pageLoader.item
                        }

                        Binding {
                            target: pageLoader.item
                            property: "showHeader"
                            value: !settingsModal.isCompactMode
                            when: pageLoader.item !== null && "showHeader" in pageLoader.item
                        }
                    }
                }
            }

            // Compact top bar (narrow windows)
            Item {
                id: compactHeader
                visible: settingsModal.isCompactMode
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: Style.windowButtonSize + Style.windowChromeInset * 2

                DActionButton {
                    anchors.left: parent.left
                    anchors.leftMargin: Style.spacingS
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: settingsModal.menuVisible ? "arrow_back" : "menu"
                    buttonSize: Style.windowButtonSize
                    iconSize: Style.iconSizeSmall
                    iconColor: Style.onSurfaceVariant
                    Accessible.name: I18n.tr("Menu")
                    onClicked: settingsModal.menuVisible = !settingsModal.menuVisible
                }

                StyledText {
                    anchors.centerIn: parent
                    text: settingsModal.menuVisible ? I18n.tr("Settings") : (settingsModal.categories[settingsModal.currentTabIndex]?.title ?? I18n.tr("Settings"))
                    font.pixelSize: Style.fontSizeLarge
                    font.weight: Style.fontWeightMedium
                    color: Style.onSurface
                }
            }

            // Close button matching DDialog / DWindowHeader styling.
            DActionButton {
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: settingsModal.isCompactMode ? Style.windowChromeInset : Style.spacingL
                anchors.rightMargin: settingsModal.isCompactMode ? Style.spacingS : Style.spacingL
                z: 10
                buttonSize: Style.windowButtonSize
                iconSize: Style.iconSizeSmall
                iconName: "close"
                iconColor: Style.onSurfaceVariant
                Accessible.name: I18n.tr("Close")
                onClicked: settingsModal.hide()
            }
        }
    }

    Loader {
        anchors.fill: parent
        z: 20
        active: settingsModal.folderPickerOpen
        sourceComponent: Item {
            Rectangle {
                anchors.fill: parent
                color: Style.backdropColor
                opacity: Style.scrimAlpha
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onClicked: settingsModal.closeFolderPicker()
            }

            DCard {
                anchors.centerIn: parent
                width: Math.max(0, Math.min(parent.width - Style.spacingXL * 2, 920))
                height: Math.max(0, Math.min(parent.height - Style.spacingXL * 2, 580))
                pad: 0
                radius: Style.cornerRadiusXL
                color: Style.surfaceContainerHigh
                border.width: Style.layerOutlineWidth
                border.color: Style.outlineMedium

                // Absorb clicks inside the card so empty space does not dismiss via scrim.
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                }

                FilePicker {
                    anchors.fill: parent
                    mode: "openFolder"
                    title: settingsModal.folderPickerTitle || I18n.tr("Choose Directory")
                    startPath: settingsModal.folderPickerStartPath
                    onAccepted: paths => {
                        const cb = settingsModal.folderPickerCallback;
                        settingsModal.closeFolderPicker();
                        if (cb && paths && paths.length > 0)
                            cb(paths[0]);
                    }
                    onRejected: settingsModal.closeFolderPicker()
                }
            }
        }
    }
}
