//@ pragma Env QT_WAYLAND_DISABLE_WINDOWDECORATION=1
//@ pragma Env QSG_RENDER_LOOP=threaded
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Material
//@ pragma UseQApplication
//@ pragma AppId org.duxlabs.annotate
//@ pragma RenderControl
//@ pragma DiskCache

pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.DCommon.Common as DC
import qs.Modules
import qs.Services

ShellRoot {
    id: root

    readonly property string appId: "org.duxlabs.annotate"
    property var pinComponent: null
    property var pinnedWindows: []

    function hideWindow() {
        windowLoader.active = false;
    }

    function toggleWindow() {
        if (windowLoader.active && windowLoader.item && windowLoader.item.visible)
            hideWindow();
        else
            showWindow();
    }

    function openFloatingPin(path, restoreEditor, frame) {
        if (!path)
            return;
        if (!pinComponent)
            pinComponent = Qt.createComponent(Qt.resolvedUrl("Modules/Floating/PinWindow.qml"));
        if (!pinComponent || pinComponent.status === Component.Error)
            return;
        const fileUrl = FilesService.toFileUri(path);
        const isManagedTemp = path.indexOf(ConfigService.tempDir + "/" + ConfigService.tempPrefixPin) === 0;
        const spawn = () => {
            const win = pinComponent.createObject(null, {
                "imageSource": fileUrl,
                "frameParams": frame || null,
                "getOpenPins": () => root.pinnedWindows
            });
            if (!win)
                return;
            root.pinnedWindows = root.pinnedWindows.concat([win]);
            let cleaned = false;
            const cleanup = (reason) => {
                if (cleaned)
                    return;
                cleaned = true;
                root.pinnedWindows = root.pinnedWindows.filter(w => w !== win);
                if (isManagedTemp && reason !== "edit-open" && !root.pinnedWindows.some(w => w.imageSource === fileUrl))
                    Backend.call("pin.cleanup", { "path": path }, null);
                win.destroy();
            };
            win.closeRequested.connect(() => cleanup("close"));
            win.editRequested.connect(() => {
                if (restoreEditor && CaptureService.imagePath === path) {
                    root.showWindow();
                    cleanup("edit-restore");
                } else {
                    CaptureService.openFile(path);
                    cleanup("edit-open");
                }
            });
        };
        if (pinComponent.status === Component.Ready) {
            spawn();
        } else {
            const onStatus = () => {
                if (pinComponent.status === Component.Ready) {
                    pinComponent.statusChanged.disconnect(onStatus);
                    spawn();
                } else if (pinComponent.status === Component.Error) {
                    pinComponent.statusChanged.disconnect(onStatus);
                }
            };
            pinComponent.statusChanged.connect(onStatus);
        }
    }

    function showWindow() {
        if (!windowLoader.active) {
            windowLoader.active = true;
            return;
        }
        const win = windowLoader.item as MainWindow;
        if (win && !win.visible)
            win.visible = true;
        // Looked up on demand so window changes on the desktop never wake this UI.
        const ownToplevel = ToplevelManager.toplevels.values.find(toplevel => toplevel.appId === root.appId) ?? null;
        if (!ownToplevel)
            return;
        if (ownToplevel.minimized)
            ownToplevel.minimized = false;
        ownToplevel.activate();
    }

    Component.onCompleted: {
        Quickshell.watchFiles = Quickshell.env("DUX_ANNOTATE_HOT_RELOAD") === "1";
        DC.Style.theme = ThemeService;
        DC.Style.settings = ThemeService.styleSettings;
        DC.Host.files = FilesService;
    }

    Connections {
        target: Backend
        function onShowRequested() {
            root.showWindow();
        }
        function onHideRequested() {
            root.hideWindow();
        }
        function onToggleRequested() {
            root.toggleWindow();
        }
        function onPinOpenRequested(path, restoreEditor, frame) {
            root.openFloatingPin(path, restoreEditor, frame);
        }
    }

    Connections {
        target: CaptureService
        function onImageOpened(path, w, h) {
            root.showWindow();
        }
    }

    LazyLoader {
        id: windowLoader
        active: Quickshell.env("DUX_ANNOTATE_START_HIDDEN") !== "1"

        MainWindow {
            onHideRequested: windowLoader.active = false
        }
    }
}
