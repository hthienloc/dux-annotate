# Cross-Cutting Audit Report

Read-only 5-aspect audit of `dux-annotate` (excluding `DCommon/`, `dux-qml-common/`, `dux-qt-runtime/`, `core/internal/shellembed/dist/`).

## Summary

| Aspect | High | Medium | Low |
|---|---:|---:|---:|
| 1. Hardcoded Theme & Literals | 0 | 7 | 7 |
| 2. Padding, Spacing & Sizing Consistency | 0 | 5 | 7 |
| 3. Dead Code, Duplication & Magic Numbers | 0 | 5 | 12 |
| 4. Bugs, Edge Cases & Resource Lifecycle | 1 | 5 | 6 |
| 5. UX Polish, Accessibility & Motion | 0 | 6 | 6 |
| **Total** | **1** | **28** | **38** |

---

## 1. Hardcoded Theme & Literals

### Medium
- `quickshell/Modules/Editor/core/DrawingRenderer.js:1763-1764` — Hardcoded OCR scan colors `"#4CAF50"`, `"rgba(76, 175, 80, 0.15)"`, `"rgba(0, 0, 0, 0.4)"`. Add semantic token on `ThemeService` or pass `config.ocrColor`.
- `quickshell/Modules/Editor/core/DrawingRenderer.js:223,1762` — Blue fallback `"#3b82f6"` mismatches `ThemeService.qml:167` (`"#D0BCFF"`).
- `quickshell/Modules/Editor/core/InlineTextEditor.qml:121` — Hardcoded `"#448aff"` for `selectionColor` fallback. Use `ThemeService.primary`.
- `quickshell/Modules/Editor/core/DrawingRenderer.js:1930-1931` — Dimension badge hardcodes `"rgba(18, 18, 22, 0.85)"` / `"rgba(255, 255, 255, 0.22)"`. Use `Theme.inverseSurface` / `Theme.outlineVariant`.
- `quickshell/Modules/Editor/core/DrawingRenderer.js:1311` — Callout/stamp contrast background hardcodes `"rgba(255, 255, 255, 0.95)"` / `"rgba(30, 30, 30, 0.95)"`.
- `quickshell/Modules/Editor/core/DrawingRenderer.js:192,1078,1915-1916,1968` — Hardcoded `"sans-serif"` / `"monospace"` fallbacks when `Theme.fontFamily` / `Theme.monoFontFamily` are missing.
- `quickshell/Modules/Floating/PinWindow.qml:125,133,141,149,383,390,397,408,700` — All 9 animations hardcode durations (`60`, `140`, `160` ms) instead of `Style.anim*` tokens.

### Low
- `quickshell/Modules/Editor/EditorCanvas.qml:602,648,700,744` — Loupe uses `"#111111"` / `"#FFFFFF"` / `"#000000"` instead of `ThemeService.contrastDark` / `ThemeService.contrastLight`.
- `quickshell/Modules/Editor/EditorState.qml:50,73` — Fallback literals `"#000000"` / `"#FF5252"`.
- `quickshell/Modules/MainWindow.qml:1018` — Color picker toast contrast returns `"#000000"` / `"#ffffff"`.
- `quickshell/Services/ThemeService.qml:197` — `warning: "#FF9800"` has no `pick()` override or light-mode variant.
- `quickshell/Modules/Editor/EditorCanvas.qml:145,149,349` — Shadow/mask colors use `Qt.rgba(0, 0, 0, ...)` (acceptable for shadows/alpha masks).
- `quickshell/Modules/Editor/EditorState.qml:129` & `InlineTextEditor.qml:115` — Redundant `"sans-serif"` fallbacks alongside `Style.fontFamily`.
- `PinWindow.qml:467`, `SettingsSidebarItem.qml:119`, `EditorCanvas.qml:699,734,743`, `PinWindow.qml:692`, `RadialMenuPreview.qml:88,128` — Hardcoded `radius: 22` / `10` and `border.width: 1` / `1.5`.

---

## 2. Padding, Spacing & Sizing Consistency

### Medium
- `quickshell/Modules/Floating/PinWindow.qml:465-467,485,559` — Hardcoded `width: 44`, `height: 44`, `radius: 22` (use `Style.cornerRadiusFull` / `height / 2`), icons `size: 24` (`Style.iconSize`) and `size: 16` (`Style.iconSizeSmall`).
- `quickshell/Modules/Floating/PinWindow.qml:712,716-751` — Control bar hardcodes `spacing: 2` (`Style.spacingXXS`), `buttonSize: 28` (`Style.buttonHeightXXS`), `iconSize: 16` (`Style.iconSizeSmall`).
- `quickshell/Modules/Settings/AppearancePage.qml:155,162`, `EditorCanvas.qml:661`, `RadialMenuPreview.qml:144` — Sub-`fontSizeSmall` sizes computed with `Math.max(9/10, Style.fontSizeSmall - 1/2/3)` instead of a token (`Style.fontSizeXSmall`).
- `quickshell/Modules/Settings/SettingsSidebarItem.qml:118-119` — Badge hardcodes `implicitHeight: 20` and `radius: 10` (use `Style.cornerRadiusFull`).
- `quickshell/Modules/Settings/SettingsModal.qml:262` & `SettingsSidebar.qml:97` — Dividers hardcode `width: 1` / `height: 1` instead of `Style.dividerWidth`.

### Low
- `RadialMenu.qml:323`, `ShortcutsCliPage.qml:137` — Hardcoded `spacing: 2` (`Style.spacingXXS`).
- `AppearancePage.qml:77,105` — `dropdownWidth` drifts (`190` / `160`) vs default `180` in all other pages.
- `AboutPage.qml:29-32` — Hero icon hardcoded `56`.
- `SettingsRow.qml:181` & `ShortcutsCliPage.qml:122` — Search-match bar duplicates `width: 3`.
- `EditorCanvas.qml:699,734,743`, `PinWindow.qml:692`, `RadialMenuPreview.qml:88,128` — Hardcoded `border.width: 1` / `1.5`.
- `SettingsSidebar.qml:58` & `MainWindow.qml:875` — Duplicate sidebar width literal `248`.
- `SettingsRow.qml:83` / `SettingsCard.qml:20` / `SettingsPage.qml` — Already consistent (good).

---

## 3. Dead Code, Duplication & Magic Numbers

### Medium
- `Helpers.js:971` + `DrawingRenderer.js:931-942` — `getBoundaryColorOrGradient()` and `config.offscreenSampler` clean-redact branch are dead (`buildRenderConfig()` never passes `offscreenSampler`).
- `EditorCanvas.qml:174` & `DrawMouseArea.qml:28` — Duplicate `isOverlaySafe(stroke)` helper.
- `EditorToolbar.qml:35-46` & `ToolOptionsPopover.qml:44-77` — Duplicate `stampFormatOptions`/`textToggleOptions` descriptors.
- `EditorState.qml:1032-1042` & `DrawMouseArea.qml:1012-1025` — Duplicate callout destination-rect recomputation from `zoom`.
- `DrawingRenderer.js:5,340,1873` — Three rounded-rect path helpers (`fillRoundedRect`, `appendRectPath`, `drawPill`) plus inline paths (~752, ~916). Consolidate onto one helper.

### Low
- `EditorCanvas.qml:89,97-98` — Unused `buildRenderConfig()` keys: `stampCounterFormat`, `cropOffsetX`, `cropOffsetY`.
- `EditorState.qml:587` — Unused `_restoreStyle` parameter on `deselectStrokeForEditing`.
- `Helpers.js:299` — Stale section banner `// ─── 4. Color analysis`.
- `HistoryView.qml:37-38` — Trivial 1-line wrapper `fileUri(path)` around `FilesService.toFileUri(path)`.
- `EditorState.qml:460,505,716` — Repeated stamp ID/counter/format assignment logic.
- Magic numbers: `EditorState.qml:100` (`1200.0`, `[0.5, 4.0]`), `:366` (undo cap `100`), `:1174` (zoom `[0.25, 6.0]`), `:1199` (`2.0`), `DrawMouseArea.qml:974,985,993` (`1.15`, `40`), `RadialMenu.qml:129` (`144`), `EditorCanvas.qml:513` (`pad: 48`), `DrawingRenderer.js:1162` (`calloutLinkLines === 2 || true`).
- Go inline durations: `export.go:101` (`15s`), `notify.go:26,46` (`2s`, `3000ms`), `portal_transfer.go:150,186` (`60s`, `5s`), `theme.go:113` (`2s`).

---

## 4. Bugs, Edge Cases & Resource Lifecycle

### High
- **Temp export `.png` files leak indefinitely** (`EditorCanvas.qml:241-244`, `core/internal/backend/export.go:40-47`): `renderCompositeFile()` defaults to `.png`, while `isTempExportFile()` only deletes `.bmp`. `Date.now()` can also collide on rapid exports.

### Medium
- **Clipboard paste temp files leak & pollute `history.json`** (`core/internal/backend/editor.go:203-211`): `dux-annotate-clipboard-*.{png,jpg,webp}` are never removed and point to `/tmp`.
- **Unencoded `file://` URLs in `EditorCanvas`** (`EditorCanvas.qml:75,278`): raw `"file://" + path` breaks on `#`, `?`, `%`, or spaces. Reuse `FilesService.toFileUri(path)`.
- **Non-atomic JPEG fallback save** (`core/internal/backend/export.go:196-206`): uses `os.Create(outPath)` instead of `atomicfile.WriteFile`.
- **Swallowed `StripExif` failure on non-PNG input** (`core/internal/backend/export.go:128-132`): errors ignored silently.
- **Redundant `StopTransfer(prevKey)` on new D-Bus conn** (`core/internal/backend/portal_transfer.go:68-70,120-124`): old conn is already closed before the new one starts.

### Low
- Swallowed `startPortalTransferSession` error (`portal_transfer.go:126-131`).
- Notification preview temp file cleanup timer (`export.go:103-105`) skipped if backend exits within 15s.
- Swallowed `history.add` error in `export.save` (`export.go:167-175`).
- Swallowed corrupt JSON error in `historyStore.load()` (`history.go:53-55`).
- Missing `defer conn.RemoveSignal(sigCh)` (`portal_transfer.go:147-166`).
- Redundant double `drawingCanvas.loadImage()` (`EditorCanvas.qml:275-281,405-412`).

---

## 5. UX Polish, Accessibility & Motion

### Medium
- **Animations missing `!Style.reduceMotion`:**
  - `PinWindow.qml:122,130,138,146,381,388,395,404,698` (9 blocks)
  - `RadialMenu.qml:20,27,267,308` (4 blocks)
  - `ToolOptionsPopover.qml:18,152` (2 blocks)
  - `EditorToolbar.qml:201,210` (2 blocks — only check `hasSubOptions`)
- **Missing `Accessible.name`/`Accessible.role`:** outside `Settings/` and `BackgroundPopover.qml:90-92`, toolbar toggles, header buttons, `HistoryView`, `PinWindow` controls, and `RadialMenu` sectors lack explicit accessibility metadata.
- **`blockingModal` omits `menuOpen` and `framePopoverOpen`** (`MainWindow.qml:478`): editor shortcuts still fire underneath open hamburger menu / frame popover.

### Low
- `EditorToolbar.qml:91` — Color slot tooltip shows raw hex without slot number / `Ctrl+1..8` hint.
- `EditorToolbar.qml:436,446` — OCR/QR tooltips don't reflect busy state while disabled.
- `EditorToolbar.qml:286,297,305` — Crop/scan tooltips hardcode `(Esc)`/`(Enter)` instead of gating on `root.showHints`.
- `MainWindow.qml:893` — Menu shows `Ctrl+V` badge unconditionally while hotkey is gated on `!CaptureService.hasImage`.
- `MainWindow.qml:116,845,864` — Closing `menuOpen` / `framePopoverOpen` doesn't call `focusScope.forceActiveFocus()`.
- `EditorToolbar.qml:430-450` & `MainWindow.qml:617-705` — Inconsistent `activeFocusOnTab: false` across toolbar/header buttons.

---

## Recommended Top Fixes

1. **Fix temp `.png` leak & `Date.now()` collision** in `isTempExportFile()` / `renderCompositeFile()` (High).
2. **Use `FilesService.toFileUri()` in `EditorCanvas.qml:75,278`** and **atomic write for JPEG fallback** in `export.go:196-206`.
3. **Gate all remaining animations on `!Style.reduceMotion`** (`PinWindow`, `RadialMenu`, `ToolOptionsPopover`, `EditorToolbar`) and replace hardcoded durations in `PinWindow.qml` with `Style.anim*`.
4. **Replace hardcoded colors & sizing** in `DrawingRenderer.js` (`#4CAF50`, `#3b82f6`, badge/contrast RGBA), `PinWindow.qml` (pill/button sizes & icons), and `InlineTextEditor.qml` (`#448aff`).
5. **Add `menuOpen`/`framePopoverOpen` focus restore & `blockingModal` guard** in `MainWindow.qml`.
