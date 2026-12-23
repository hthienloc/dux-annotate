pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets

Rectangle {
    id: root

    required property var categoryGroups
    required property var flatCategories
    property int currentIndex: 0
    property int highlightedIndex: -1
    property string query: ""
    property var matchCounts: ({})
    property bool compact: false
    property bool fieldOnly: false

    signal categorySelected(int index)
    signal searchAccepted

    function focusSearch() {
        searchField.forceActiveFocus();
    }

    function clearSearch() {
        if (searchField.text === "")
            return false;
        searchField.text = "";
        return true;
    }

    function clearHighlight() {
        if (highlightedIndex < 0)
            return false;
        highlightedIndex = -1;
        return true;
    }

    function moveHighlight(delta) {
        if (!flatCategories || flatCategories.length === 0)
            return;
        if (highlightedIndex < 0) {
            highlightedIndex = currentIndex;
            return;
        }
        highlightedIndex = (highlightedIndex + delta + flatCategories.length) % flatCategories.length;
    }

    function selectHighlighted() {
        if (highlightedIndex < 0 || highlightedIndex >= flatCategories.length)
            return false;
        categorySelected(highlightedIndex);
        highlightedIndex = -1;
        return true;
    }

    implicitWidth: 248
    implicitHeight: fieldOnly ? searchField.height + navColumn.padding * 2 : 0
    color: Style.surfaceContainerLow

    DFlickable {
        id: sidebarFlickable
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: navColumn.height

        Column {
            id: navColumn
            width: parent.width
            padding: Style.spacingM
            spacing: Style.spacingM

            DSearchField {
                id: searchField
                width: navColumn.width - navColumn.padding * 2
                placeholderText: I18n.tr("Search settings...")
                onTextChanged: root.query = text
                onAccepted: root.searchAccepted()
            }

            Repeater {
                model: root.fieldOnly ? [] : root.categoryGroups

                Column {
                    id: groupCol
                    required property var modelData
                    required property int index
                    width: navColumn.width - navColumn.padding * 2
                    spacing: Style.spacingXS

                    Rectangle {
                        visible: groupCol.index > 0
                        width: parent.width - Style.spacingM * 2
                        anchors.horizontalCenter: parent.horizontalCenter
                        height: Style.dividerWidth
                        color: Style.outlineVariant
                        opacity: 0.45
                    }

                    Repeater {
                        model: groupCol.modelData

                        SettingsSidebarItem {
                            id: sidebarItem
                            required property var modelData
                            required property int index

                            readonly property int matches: root.matchCounts[modelData.id] ?? 0
                            readonly property bool searching: root.query.trim() !== ""

                            width: groupCol.width
                            iconName: modelData.icon
                            title: modelData.title
                            hint: modelData.hint
                            accent: modelData.accent
                            active: !root.compact && root.currentIndex === modelData.flatIndex
                            highlighted: root.highlightedIndex === modelData.flatIndex
                            matchCount: searching ? matches : -1
                            dimmed: searching && matches === 0
                            isFirstInGroup: index === 0
                            isLastInGroup: index === groupCol.modelData.length - 1
                            onActiveFocusChanged: {
                                if (activeFocus)
                                    root.highlightedIndex = modelData.flatIndex;
                            }
                            onClicked: {
                                root.highlightedIndex = -1;
                                root.categorySelected(modelData.flatIndex);
                            }
                        }
                    }
                }
            }
        }
    }
}
