pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services

SettingsPage {
    id: root

    title: I18n.tr("General")
    subtitle: I18n.tr("Export format, workflow, and OCR recognition")

    function commitConfig(key, raw, fallback) {
        const next = raw.trim() || fallback;
        if (next !== (ConfigService.config[key] || fallback)) {
            const patch = {};
            patch[key] = next;
            ConfigService.setConfig(patch, null);
        }
    }

    SettingsCard {
        leadsPage: true
        title: I18n.tr("Export & Save")

        SettingsButtonGroupRow {
            title: I18n.tr("Default Format")
            keywords: "default format png jpg webp pdf save export"
            searchQuery: root.searchQuery
            modified: ConfigService.isConfigModified("defaultFormat")
            onResetRequested: ConfigService.resetConfig("defaultFormat")
            values: ["png", "jpg", "webp", "pdf"]
            fallbackValue: ConfigService.configDefaults.defaultFormat
            model: ["PNG", "JPG", "WebP", "PDF"]
            value: ConfigService.config.defaultFormat || ConfigService.configDefaults.defaultFormat
            onValueSelected: val => ConfigService.setConfig({ "defaultFormat": val }, null)
        }

        SettingsSliderRow {
            title: I18n.tr("JPEG Quality")
            keywords: "jpeg quality compression slider"
            searchQuery: root.searchQuery
            modified: ConfigService.isConfigModified("jpegQuality")
            onResetRequested: ConfigService.resetConfig("jpegQuality")
            value: ConfigService.config.jpegQuality ?? ConfigService.configDefaults.jpegQuality
            minimum: 1
            maximum: 100
            step: 5
            unit: "%"
            onSliderDragFinished: finalValue => ConfigService.setConfig({ "jpegQuality": finalValue }, null)
            onSliderValueChanged: newValue => {
                if (!isDragging)
                    ConfigService.setConfig({ "jpegQuality": newValue }, null);
            }
        }

        SettingsSliderRow {
            title: I18n.tr("WebP Quality")
            keywords: "webp quality compression slider"
            searchQuery: root.searchQuery
            modified: ConfigService.isConfigModified("webpQuality")
            onResetRequested: ConfigService.resetConfig("webpQuality")
            value: ConfigService.config.webpQuality ?? ConfigService.configDefaults.webpQuality
            minimum: 1
            maximum: 100
            step: 5
            unit: "%"
            onSliderDragFinished: finalValue => ConfigService.setConfig({ "webpQuality": finalValue }, null)
            onSliderValueChanged: newValue => {
                if (!isDragging)
                    ConfigService.setConfig({ "webpQuality": newValue }, null);
            }
        }

        SettingsTextFieldRow {
            labelText: I18n.tr("Save Directory")
            placeholderText: I18n.tr("Default Pictures folder")
            keywords: "save directory folder pictures path output"
            searchQuery: root.searchQuery
            text: ConfigService.config.saveDir || ""
            onEditingFinished: val => root.commitConfig("saveDir", val, "")
            onAccepted: val => root.commitConfig("saveDir", val, "")
        }

        SettingsTextFieldRow {
            labelText: I18n.tr("Filename Template")
            supportingText: I18n.tr("Tokens: {date}, {time}")
            placeholderText: ConfigService.configDefaults.filenameTemplate
            keywords: "filename template pattern naming date time"
            searchQuery: root.searchQuery
            modified: ConfigService.isConfigModified("filenameTemplate")
            onResetRequested: ConfigService.resetConfig("filenameTemplate")
            text: ConfigService.config.filenameTemplate || ConfigService.configDefaults.filenameTemplate
            onEditingFinished: val => root.commitConfig("filenameTemplate", val, ConfigService.configDefaults.filenameTemplate)
            onAccepted: val => root.commitConfig("filenameTemplate", val, ConfigService.configDefaults.filenameTemplate)
        }

        SettingsToggleRow {
            title: I18n.tr("Copy on Save")
            keywords: "copy on save clipboard"
            searchQuery: root.searchQuery
            modified: ConfigService.isConfigModified("copyOnSave")
            onResetRequested: ConfigService.resetConfig("copyOnSave")
            checked: !!ConfigService.config.copyOnSave
            onToggled: val => ConfigService.setConfig({ "copyOnSave": val }, null)
        }

        SettingsToggleRow {
            title: I18n.tr("Strip EXIF Metadata")
            keywords: "strip exif metadata privacy"
            searchQuery: root.searchQuery
            modified: ConfigService.isConfigModified("stripExif")
            onResetRequested: ConfigService.resetConfig("stripExif")
            checked: !!ConfigService.config.stripExif
            onToggled: val => ConfigService.setConfig({ "stripExif": val }, null)
        }
    }

    SettingsCard {
        title: I18n.tr("Workflow")

        SettingsDropdownRow {
            title: I18n.tr("Done Action")
            keywords: "done action finish copy save ask"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("doneAction", "copy_save")
            onResetRequested: ConfigService.resetPref("doneAction")
            dropdownWidth: 180
            options: [I18n.tr("Copy & Save"), I18n.tr("Copy Only"), I18n.tr("Save Only"), I18n.tr("Ask")]
            optionValues: ["copy_save", "copy", "save", "ask"]
            currentValue: ConfigService.pref("doneAction", "copy_save")
            onValueChanged: value => ConfigService.setPref("doneAction", value)
        }

        SettingsToggleRow {
            title: I18n.tr("Close after Copy")
            keywords: "close after copy exit clipboard"
            searchQuery: root.searchQuery
            modified: ConfigService.isConfigModified("closeOnCopy")
            onResetRequested: ConfigService.resetConfig("closeOnCopy")
            checked: !!ConfigService.config.closeOnCopy
            onToggled: val => ConfigService.setConfig({ "closeOnCopy": val }, null)
        }

        SettingsToggleRow {
            title: I18n.tr("Close after Save")
            keywords: "close after save exit disk"
            searchQuery: root.searchQuery
            modified: ConfigService.isConfigModified("closeOnSave")
            onResetRequested: ConfigService.resetConfig("closeOnSave")
            checked: !!ConfigService.config.closeOnSave
            onToggled: val => ConfigService.setConfig({ "closeOnSave": val }, null)
        }

        SettingsButtonGroupRow {
            title: I18n.tr("Close Behavior")
            keywords: "close behavior hide keep running quit exit daemon background"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("closeBehavior", "hide")
            onResetRequested: ConfigService.resetPref("closeBehavior")
            values: ["hide", "quit"]
            fallbackValue: "hide"
            model: [I18n.tr("Keep running"), I18n.tr("Quit")]
            value: ConfigService.pref("closeBehavior", "hide")
            onValueSelected: val => ConfigService.setPref("closeBehavior", val)
        }

        SettingsToggleRow {
            title: I18n.tr("Export Toast Notifications")
            keywords: "toast notifications banner status"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("exportToast", true)
            onResetRequested: ConfigService.resetPref("exportToast")
            checked: ConfigService.pref("exportToast", true)
            onToggled: val => ConfigService.setPref("exportToast", val)
        }

        SettingsToggleRow {
            title: I18n.tr("Show Recent History on Start")
            keywords: "recent history start empty screen thumbnails"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("showRecentHistory", true)
            onResetRequested: ConfigService.resetPref("showRecentHistory")
            checked: ConfigService.pref("showRecentHistory", true)
            onToggled: val => ConfigService.setPref("showRecentHistory", val)
        }
    }

    SettingsCard {
        title: I18n.tr("Text Recognition")

        SettingsTextFieldRow {
            labelText: I18n.tr("OCR Language")
            supportingText: I18n.tr("Tesseract code (e.g. eng, vie, eng+vie)")
            placeholderText: ConfigService.configDefaults.ocrLang
            keywords: "ocr language tesseract eng vie text recognition"
            searchQuery: root.searchQuery
            modified: ConfigService.isConfigModified("ocrLang")
            onResetRequested: ConfigService.resetConfig("ocrLang")
            text: ConfigService.config.ocrLang || ConfigService.configDefaults.ocrLang
            onEditingFinished: val => root.commitConfig("ocrLang", val, ConfigService.configDefaults.ocrLang)
            onAccepted: val => root.commitConfig("ocrLang", val, ConfigService.configDefaults.ocrLang)
        }

        SettingsToggleRow {
            title: I18n.tr("Auto-Copy OCR Result")
            keywords: "auto copy ocr clipboard text"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("autoCopyOcr", false)
            onResetRequested: ConfigService.resetPref("autoCopyOcr")
            checked: ConfigService.pref("autoCopyOcr", false)
            onToggled: val => ConfigService.setPref("autoCopyOcr", val)
        }
    }
}
