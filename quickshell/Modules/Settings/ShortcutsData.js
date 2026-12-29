.pragma library

function sections(i18n) {
    return [
        {
            "section": i18n.tr("Tools & Overlays"),
            "items": [
                { "label": i18n.tr("Pen / Line / Arrow / Rect"), "desc": "", "keys": ["1", "2", "3", "4"] },
                { "label": i18n.tr("Ellipse / Text / Pixelate / Redact"), "desc": "", "keys": ["Q", "W", "E", "R"] },
                { "label": i18n.tr("Step Stamp / Highlighter / Spotlight / Callout"), "desc": "", "keys": ["A", "S", "D", "Z"] },
                { "label": i18n.tr("Select Tool"), "desc": "", "keys": ["V", "Tab"] },
                { "label": i18n.tr("Color Picker (Copy Hex)"), "desc": "", "keys": ["5", "F"] },
                { "label": i18n.tr("Scan QR / Text"), "desc": i18n.tr("Select region to scan"), "keys": ["T"] },
                { "label": i18n.tr("Color Slots 1–8"), "desc": "", "keys": ["Ctrl", "1 2 3 4 Q W E R"] },
                { "label": i18n.tr("Tool Size / Intensity"), "desc": i18n.tr("Scroll adjusts step; Shift+Scroll adjusts ±1"), "keys": ["[", "]"] },
                { "label": i18n.tr("Magnifier Loupe"), "desc": i18n.tr("Hold to inspect pixels"), "keys": ["G"] },
                { "label": i18n.tr("Backdrop Frame"), "desc": "", "keys": ["B"] },
                { "label": i18n.tr("Watermark Overlay"), "desc": "", "keys": ["M"] },
                { "label": i18n.tr("Toggle Annotations"), "desc": "", "keys": ["X"] }
            ]
        },
        {
            "section": i18n.tr("Editing & Text"),
            "items": [
                { "label": i18n.tr("Undo / Redo"), "desc": i18n.tr("Also Ctrl+Shift+Z for redo"), "keys": ["Ctrl", "Z / Y"] },
                { "label": i18n.tr("Bold / Italic / Underline"), "desc": i18n.tr("While editing or selecting text"), "keys": ["Ctrl", "B / I / U"] },
                { "label": i18n.tr("Insert Newline"), "desc": i18n.tr("While typing text"), "keys": ["Shift/Ctrl", "Enter"] },
                { "label": i18n.tr("Duplicate Selection"), "desc": "", "keys": ["Ctrl", "D"] },
                { "label": i18n.tr("Copy / Paste Annotation"), "desc": i18n.tr("Paste preview follows cursor"), "keys": ["C"] },
                { "label": i18n.tr("Nudge Selection"), "desc": i18n.tr("Hold Shift for 10px step"), "keys": ["Arrow"] },
                { "label": i18n.tr("Delete Selection"), "desc": i18n.tr("Or middle-click any stroke"), "keys": ["Del / Backspace"] }
            ]
        },
        {
            "section": i18n.tr("Canvas & Export"),
            "items": [
                { "label": i18n.tr("Pan Canvas"), "desc": "", "keys": ["Ctrl + Drag"] },
                { "label": i18n.tr("Move Selected Stroke"), "desc": i18n.tr("Hold Alt to move selected stroke with cursor"), "keys": ["Alt"] },
                { "label": i18n.tr("Peek Original"), "desc": i18n.tr("Hold to hide annotations temporarily"), "keys": ["Space"] },
                { "label": i18n.tr("Zoom In / Out"), "desc": "", "keys": ["Ctrl + Scroll", "+ / -"] },
                { "label": i18n.tr("Reset Zoom"), "desc": "", "keys": ["0", "Ctrl+0"] },
                { "label": i18n.tr("Crop Mode"), "desc": i18n.tr("Hold Shift to constrain 1:1"), "keys": ["Ctrl", "X"] },
                { "label": i18n.tr("Apply Crop / Scan"), "desc": i18n.tr("Confirm active crop or scan region"), "keys": ["Enter"] },
                { "label": i18n.tr("Cancel / Close"), "desc": i18n.tr("Close modal, cancel scan/paste, or deselect"), "keys": ["Esc"] },
                { "label": i18n.tr("Rotate 90° Left / Right"), "desc": "", "keys": ["Ctrl", "← / →"] },
                { "label": i18n.tr("Flip Horizontal / Vertical"), "desc": "", "keys": ["Shift", "H / V"] },
                { "label": i18n.tr("Copy Image"), "desc": "", "keys": ["Ctrl", "C"] },
                { "label": i18n.tr("Save Image"), "desc": "", "keys": ["Ctrl", "S"] },
                { "label": i18n.tr("Pin to Screen"), "desc": "", "keys": ["Ctrl", "F"] },
                { "label": i18n.tr("Open File / Clipboard"), "desc": "", "keys": ["Ctrl", "O / V"] },
                { "label": i18n.tr("History Drawer"), "desc": "", "keys": ["Ctrl", "H"] }
            ]
        }
    ];
}
