import QtQuick
import QtQuick.Layouts

// Dedicated VS Code-inspired Settings tab rendered inside the main editor sheet.
// Features live search, left category tree, setting IDs, descriptions, instant
// auto-apply controls, Reset to Defaults, and keyboard-friendly close.
Rectangle {
    id: root

    required property var theme
    property var cfg: ({})
    property string searchQuery: ""
    property string activeCategory: "common"
    property string savedBanner: ""

    signal settingChanged(string key, var value)
    signal resetDefaults()
    signal openKeybinds()
    signal openSnippets()
    signal closeTab()

    color: theme.page

    function val(key, fallback) {
        return (cfg && cfg[key] !== undefined) ? cfg[key] : fallback;
    }

    function updateSetting(key, value) {
        settingChanged(key, value);
        savedBanner = "Saved";
        savedTimer.restart();
    }

    Timer {
        id: savedTimer
        interval: 1600
        repeat: false
        onTriggered: root.savedBanner = ""
    }

    readonly property var categories: [
        { id: "common",       label: "Commonly Used" },
        { id: "editor",       label: "Editor" },
        { id: "appearance",   label: "Appearance" },
        { id: "autocomplete", label: "Autocomplete" },
        { id: "files",        label: "Files & Explorer" },
        { id: "ryoku",        label: "Ryoku Integration" },
        { id: "terminal",     label: "Terminal & Dev" },
        { id: "all",          label: "All Settings" }
    ]

    readonly property var schema: [
        // Commonly Used / Editor
        { key: "fontSize",            cat: ["common", "editor"],       ns: "Editor",       title: "Font Size",               desc: "Controls the font size in pixels for the Neovim editor canvas.", type: "int", min: 9, max: 28, step: 1, def: 14 },
        { key: "fontFamily",          cat: ["common", "editor"],       ns: "Editor",       title: "Font Family",             desc: "Monospace font used to render the Neovim grid. 'monospace' matches classic terminal Neovim.", type: "font", def: "monospace",
          options: [
              { label: "Default Mono", value: "monospace" },
              { label: "DejaVu Mono",  value: "DejaVu Sans Mono" },
              { label: "Noto Mono",    value: "Noto Sans Mono" },
              { label: "JetBrains NF", value: "JetBrainsMono Nerd Font Mono" },
              { label: "FiraCode NF",  value: "FiraCode Nerd Font Mono" },
              { label: "Hack NF",      value: "Hack Nerd Font Mono" }
          ] },
        { key: "letterSpacingAdjust", cat: ["editor"],                 ns: "Editor",       title: "Letter Spacing Adjust",   desc: "Fine-tune horizontal spacing between characters (in px). 0 is standard tight terminal spacing.", type: "choice", def: 0,
          options: [
              { label: "-0.5 px", value: -0.5 },
              { label: "0 px",    value: 0 },
              { label: "+0.5 px", value: 0.5 },
              { label: "+1 px",   value: 1 }
          ] },
        { key: "lineHeightScale",     cat: ["editor"],                 ns: "Editor",       title: "Line Height",             desc: "Controls vertical spacing multiplier between lines of code.", type: "choice", def: 1.22,
          options: [
              { label: "Tight (1.12)",  value: 1.12 },
              { label: "Normal (1.22)", value: 1.22 },
              { label: "Airy (1.35)",   value: 1.35 },
              { label: "Wide (1.50)",   value: 1.50 }
          ] },
        { key: "tabWidth",            cat: ["common", "editor"],       ns: "Editor",       title: "Tab Size",                desc: "The number of spaces a tab is equal to (syncs shiftwidth, tabstop, and softtabstop).", type: "choice", def: 4,
          options: [
              { label: "2", value: 2 },
              { label: "4", value: 4 },
              { label: "8", value: 8 }
          ] },
        { key: "relativeNumbers",     cat: ["common", "editor"],       ns: "Editor",       title: "Relative Line Numbers",   desc: "Display line numbers relative to the current cursor line for faster vim motions.", type: "bool", def: false },
        { key: "wrapLines",           cat: ["common", "editor"],       ns: "Editor",       title: "Word Wrap",               desc: "Controls how long lines wrap inside the editor viewport.", type: "bool", def: false },
        { key: "cursorline",          cat: ["editor"],                 ns: "Editor",       title: "Highlight Active Line",   desc: "Highlight the background of the line where the cursor is located.", type: "bool", def: true },
        { key: "useUserConfig",       cat: ["common", "editor"],       ns: "Editor",       title: "Use Native ~/.config/nvim", desc: "Load your personal Neovim / LazyVim configuration on next launch instead of the bundled NeoChud config.", type: "bool", def: false },
        { key: "formatOnSave",        cat: ["common", "editor"],       ns: "Editor",       title: "Format on Save",          desc: "Automatically format the active file on save using an installed formatter (ruff, stylua, gofmt, rustfmt, prettier, clang-format).", type: "bool", def: false },

        // Appearance
        { key: "showBreadcrumbs",     cat: ["common", "appearance"],   ns: "Workbench",    title: "Breadcrumbs",             desc: "Show the Xcode-style jump bar with Back/Forward arrows and path segments above the editor.", type: "bool", def: true },
        { key: "showWelcome",         cat: ["appearance"],             ns: "Workbench",    title: "Startup Welcome View",    desc: "Display the NeoChud welcome view over an empty unmodified [No Name] buffer.", type: "bool", def: true },
        { key: "showStatusBar",       cat: ["appearance"],             ns: "Workbench",    title: "Status Bar",              desc: "Show the bottom status bar with live mode, git branch, diagnostics, and cursor info.", type: "bool", def: true },
        { key: "beginnerHints",       cat: ["common", "appearance"],   ns: "Help",         title: "Beginner Vim Mode Hints", desc: "Show short key hints for the active Vim mode (Normal, Insert, Visual, Command) in the status bar.", type: "bool", def: true },

        // Autocomplete
        { key: "autocompleteEnabled", cat: ["common", "autocomplete"], ns: "Autocomplete", title: "Suggest Popup",           desc: "Show the VS Code-style floating completion popup automatically while typing in Insert mode.", type: "bool", def: true },
        { key: "autocompleteMinChars", cat: ["autocomplete"],          ns: "Autocomplete", title: "Trigger Length",          desc: "Minimum number of characters typed before autocomplete opens automatically.", type: "int", min: 1, max: 4, step: 1, def: 1 },

        // Files & Explorer
        { key: "confirmDelete",       cat: ["files"],                  ns: "Files",        title: "Confirm Delete",          desc: "Ask for confirmation before permanently deleting a file or folder from the Explorer.", type: "bool", def: true },
        { key: "autoSaveOnBlur",      cat: ["files"],                  ns: "Files",        title: "Auto Reveal Active File", desc: "Keep the Explorer tree focused on the active workspace root when refreshing.", type: "bool", def: true },
        { key: "sessionRestore",      cat: ["common", "files"],        ns: "Files",        title: "Restore Session",         desc: "Remember open tabs and cursor positions per project and restore them when reopening NeoChud.", type: "bool", def: true },

        // Ryoku Integration
        { key: "syncRyokuTheme",      cat: ["common", "ryoku"],        ns: "Ryoku",        title: "Sync System Theme",       desc: "Automatically mirror Ryoku's live theme (shell.json themePalette, preview, and colors.json).", type: "bool", def: true },
        { key: "emitDesktopStatus",   cat: ["ryoku"],                  ns: "Ryoku",        title: "Emit Live IDE Status",    desc: "Write live status snapshots to ~/.cache/ryoku/ide_status.json for desktop widgets.", type: "bool", def: true },

        // Terminal & Dev
        { key: "defaultPreviewUrl",   cat: ["terminal"],               ns: "Dev Tools",    title: "Default Preview URL",     desc: "Default URL opened by the Vercel / Frontend previewer input box.", type: "text", def: "http://localhost:3000" },
        { key: "holdTerminalOnRun",   cat: ["terminal"],               ns: "Dev Tools",    title: "Keep Run Terminal Open",  desc: "Keep Kitty open (--hold) after a program finishes running so you can inspect output.", type: "bool", def: true }
    ]

    readonly property var filteredSettings: {
        var q = searchQuery.trim().toLowerCase();
        var out = [];
        for (var i = 0; i < schema.length; i++) {
            var item = schema[i];
            if (q.length > 0) {
                var hay = (item.ns + " " + item.title + " " + item.desc + " " + item.key).toLowerCase();
                if (hay.indexOf(q) >= 0) out.push(item);
            } else if (activeCategory === "all" || item.cat.indexOf(activeCategory) >= 0) {
                out.push(item);
            }
        }
        return out;
    }

    function open() {
        visible = true;
        searchBox.forceActiveFocus();
    }

    Keys.onEscapePressed: root.closeTab()

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Top header bar (VS Code Settings search bar + actions)
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 62
            color: root.theme.page

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: root.theme.lineSoft
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 24
                anchors.rightMargin: 24
                spacing: 12

                Text {
                    text: "Settings"
                    color: root.theme.fg
                    font.family: root.theme.uiFont
                    font.pixelSize: 16
                    font.bold: true
                }

                // Search input
                Rectangle {
                    Layout.fillWidth: true
                    Layout.maximumWidth: 540
                    Layout.preferredHeight: 34
                    radius: 8
                    color: root.theme.card
                    border.width: 1
                    border.color: searchBox.activeFocus ? root.theme.accent : root.theme.lineSoft

                    TextInput {
                        id: searchBox
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        color: root.theme.fg
                        font.family: root.theme.uiFont
                        font.pixelSize: 12
                        clip: true
                        onTextChanged: root.searchQuery = text

                        Text {
                            visible: searchBox.text.length === 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Search settings (e.g. font, spacing, wrap, theme, autocomplete)..."
                            color: root.theme.fg3
                            font.family: root.theme.uiFont
                            font.pixelSize: 12
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                Text {
                    visible: root.savedBanner.length > 0
                    text: "✓ " + root.savedBanner
                    color: root.theme.success
                    font.family: root.theme.uiFont
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }

                Rectangle {
                    width: rstLbl.implicitWidth + 18
                    height: 28
                    radius: 6
                    color: rstHov.containsMouse ? root.theme.hover : root.theme.card
                    border.width: 1
                    border.color: root.theme.lineSoft

                    Text {
                        id: rstLbl
                        anchors.centerIn: parent
                        text: "Reset Defaults"
                        color: root.theme.fg2
                        font.family: root.theme.uiFont
                        font.pixelSize: 11
                    }
                    MouseArea {
                        id: rstHov
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.resetDefaults();
                            root.savedBanner = "Reset";
                            savedTimer.restart();
                        }
                    }
                }
            }
        }

        // Body: left category rail + right scrollable settings cards
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // Left category sidebar
            Rectangle {
                Layout.preferredWidth: 205
                Layout.fillHeight: true
                color: root.theme.page

                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 1
                    color: root.theme.lineSoft
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 3

                    Repeater {
                        model: root.categories

                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool sel: root.searchQuery.trim().length === 0 && root.activeCategory === modelData.id
                            Layout.fillWidth: true
                            Layout.preferredHeight: 30
                            radius: 6
                            color: sel ? root.theme.accentSoft : (catHov.containsMouse ? root.theme.hover : "transparent")

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: 12
                                text: modelData.label
                                color: sel ? root.theme.accentFg : (catHov.containsMouse ? root.theme.fg : root.theme.fg2)
                                font.family: root.theme.uiFont
                                font.pixelSize: 12
                                font.weight: sel ? Font.Medium : Font.Normal
                            }

                            MouseArea {
                                id: catHov
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.searchQuery = "";
                                    searchBox.text = "";
                                    root.activeCategory = modelData.id;
                                }
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    Rectangle { Layout.fillWidth: true; height: 1; color: root.theme.lineSoft }

                    // Quick links to companion tabs/overlays
                    Repeater {
                        model: [
                            { id: "keybinds", label: "Open Keybinds ↗" },
                            { id: "snippets", label: "Open Snippets ↗" }
                        ]

                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 28
                            radius: 6
                            color: qlHov.containsMouse ? root.theme.hover : "transparent"

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: 12
                                text: modelData.label
                                color: root.theme.fg3
                                font.family: root.theme.uiFont
                                font.pixelSize: 11
                            }
                            MouseArea {
                                id: qlHov
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (modelData.id === "keybinds") root.openKeybinds();
                                    else root.openSnippets();
                                }
                            }
                        }
                    }
                }
            }

            // Right scrollable settings panel
            ListView {
                id: settingsList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 8
                topMargin: 16
                bottomMargin: 24
                leftMargin: 24
                rightMargin: 24
                model: root.filteredSettings

                delegate: Rectangle {
                    id: rowCard
                    required property var modelData
                    readonly property var currentVal: root.val(modelData.key, modelData.def)
                    width: ListView.view.width - 48
                    height: cardCol.implicitHeight + 24
                    radius: 8
                    color: rHov.containsMouse ? root.theme.card : "transparent"
                    border.width: 1
                    border.color: rHov.containsMouse ? root.theme.lineSoft : "transparent"

                    MouseArea {
                        id: rHov
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.NoButton
                    }

                    ColumnLayout {
                        id: cardCol
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 6

                        // Namespace + Title
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                text: modelData.ns + ":"
                                color: root.theme.fg3
                                font.family: root.theme.uiFont
                                font.pixelSize: 12
                            }
                            Text {
                                text: modelData.title
                                color: root.theme.fg
                                font.family: root.theme.uiFont
                                font.pixelSize: 13
                                font.bold: true
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: modelData.key
                                color: root.theme.fg3
                                font.family: root.theme.monoFont
                                font.pixelSize: 10
                            }
                        }

                        // Description
                        Text {
                            Layout.fillWidth: true
                            text: modelData.desc
                            color: root.theme.fg2
                            font.family: root.theme.uiFont
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                        }

                        // Control by type
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: controlLoader.implicitHeight
                            Layout.topMargin: 2

                            Loader {
                                id: controlLoader
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                sourceComponent: {
                                    if (modelData.type === "bool") return boolComp;
                                    if (modelData.type === "int") return intComp;
                                    if (modelData.type === "choice" || modelData.type === "font") return choiceComp;
                                    return textComp;
                                }

                                property var spec: rowCard.modelData
                                property var cur: rowCard.currentVal
                            }
                        }
                    }
                }
            }
        }
    }

    // Boolean switch control
    Component {
        id: boolComp
        Row {
            spacing: 10
            Rectangle {
                width: 40; height: 22; radius: 11
                color: Boolean(cur) ? root.theme.accent : root.theme.field
                Rectangle {
                    width: 16; height: 16; radius: 8; y: 3
                    x: Boolean(cur) ? 21 : 3
                    color: Boolean(cur) ? root.theme.accentInk : root.theme.fg2
                    Behavior on x { NumberAnimation { duration: 100 } }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.updateSetting(spec.key, !Boolean(cur))
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Boolean(cur) ? "Enabled" : "Disabled"
                color: Boolean(cur) ? root.theme.fg : root.theme.fg3
                font.family: root.theme.uiFont
                font.pixelSize: 11
            }
        }
    }

    // Integer stepper control
    Component {
        id: intComp
        Row {
            spacing: 6
            Rectangle {
                width: 28; height: 26; radius: 6; color: root.theme.field
                Text { anchors.centerIn: parent; text: "−"; color: root.theme.fg; font.pixelSize: 14 }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: root.updateSetting(spec.key, Math.max(spec.min, Number(cur) - (spec.step || 1)))
                }
            }
            Rectangle {
                width: 48; height: 26; radius: 6; color: root.theme.card; border.width: 1; border.color: root.theme.lineSoft
                Text {
                    anchors.centerIn: parent; text: String(cur)
                    color: root.theme.fg; font.family: root.theme.monoFont; font.pixelSize: 12
                }
            }
            Rectangle {
                width: 28; height: 26; radius: 6; color: root.theme.field
                Text { anchors.centerIn: parent; text: "+"; color: root.theme.fg; font.pixelSize: 14 }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: root.updateSetting(spec.key, Math.min(spec.max, Number(cur) + (spec.step || 1)))
                }
            }
        }
    }

    // Segmented choice / font picker control
    Component {
        id: choiceComp
        Flow {
            width: Math.min(600, root.width - 280)
            spacing: 6
            Repeater {
                model: spec.options || []
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool sel: String(cur) === String(modelData.value)
                    width: oLbl.implicitWidth + 18
                    height: 26
                    radius: 6
                    color: sel ? root.theme.accentSoft : root.theme.field
                    border.width: sel ? 1 : 0
                    border.color: root.theme.accent
                    Text {
                        id: oLbl
                        anchors.centerIn: parent
                        text: modelData.label
                        color: sel ? root.theme.accentFg : root.theme.fg2
                        font.family: spec.type === "font" ? modelData.value : root.theme.uiFont
                        font.pixelSize: 11
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.updateSetting(spec.key, modelData.value)
                    }
                }
            }
        }
    }

    // Text input control
    Component {
        id: textComp
        Rectangle {
            width: Math.min(420, Math.max(220, root.width - 300))
            height: 30
            radius: 6
            color: root.theme.card
            border.width: 1
            border.color: tIn.activeFocus ? root.theme.accent : root.theme.lineSoft

            TextInput {
                id: tIn
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                verticalAlignment: TextInput.AlignVCenter
                color: root.theme.fg
                font.family: root.theme.monoFont
                font.pixelSize: 12
                text: String(cur || "")
                clip: true
                onEditingFinished: root.updateSetting(spec.key, text.trim())
            }
        }
    }
}
