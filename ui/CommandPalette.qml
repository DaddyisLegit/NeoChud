import QtQuick
import QtQuick.Layouts

// VS Code-style Command Palette (Ctrl+Shift+P).
Rectangle {
    id: root

    required property var theme
    property string query: ""
    property int selectedIndex: 0

    signal commandSelected(string actionId)
    signal dismissed()

    color: Qt.rgba(0, 0, 0, 0.46)
    z: 35

    readonly property var commands: [
        { id: "runFile",        label: "Run Active File",                   shortcut: "Ctrl+Shift+R" },
        { id: "devTools",       label: "Open Dev Tools & Previewers",       shortcut: "" },
        { id: "previewFrontend", label: "Preview Frontend Dev Server",      shortcut: "" },
        { id: "previewVercel",  label: "Vercel: Start Local Dev",           shortcut: "" },
        { id: "formatFile",     label: "Format Active File",                shortcut: "" },
        { id: "quickOpen",      label: "Go to File...",                     shortcut: "Ctrl+P" },
        { id: "searchFiles",    label: "Find in Files...",                  shortcut: "Ctrl+Shift+F" },
        { id: "replaceInFiles", label: "Find and Replace in Files...",      shortcut: "Ctrl+Shift+H" },
        { id: "gotoLine",       label: "Go to Line...",                     shortcut: "Ctrl+G" },
        { id: "navBack",        label: "Navigate Back",                     shortcut: "Alt+Left" },
        { id: "navForward",     label: "Navigate Forward",                  shortcut: "Alt+Right" },
        { id: "lspDefinition",  label: "LSP: Go to Definition",             shortcut: "F12" },
        { id: "lspReferences",  label: "LSP: Find References",              shortcut: "Shift+F12" },
        { id: "lspHover",       label: "LSP: Hover Documentation",          shortcut: "K" },
        { id: "lspRename",      label: "LSP: Rename Symbol...",             shortcut: "F2" },
        { id: "toggleProblems", label: "View: Toggle Problems Panel",       shortcut: "Ctrl+Shift+M" },
        { id: "toggleTerminal", label: "View: Toggle Docked Terminal",      shortcut: "Ctrl+`" },
        { id: "toggleDebug",    label: "View: Toggle Debug Panel",          shortcut: "" },
        { id: "toggleTests",    label: "View: Toggle Test Explorer",        shortcut: "" },
        { id: "showGit",        label: "View: Git Panel",                   shortcut: "" },
        { id: "showOutline",    label: "View: Document Outline",            shortcut: "Ctrl+Shift+O" },
        { id: "vsplit",         label: "Editor: Split Right",               shortcut: ":vsplit" },
        { id: "split",          label: "Editor: Split Down",                shortcut: ":split" },
        { id: "splitEqual",     label: "Editor: Equalize Splits",           shortcut: "" },
        { id: "splitClose",     label: "Editor: Close Split",               shortcut: "" },
        { id: "newTemplate",    label: "File: New Project from Template...", shortcut: "" },
        { id: "toggleSidebar",  label: "View: Toggle Sidebar",              shortcut: "Ctrl+B" },
        { id: "focusMode",      label: "View: Toggle Focus Mode",           shortcut: "Ctrl+Shift+Z" },
        { id: "newFile",        label: "File: New File...",                 shortcut: "Ctrl+N" },
        { id: "newFolder",      label: "File: New Folder...",               shortcut: "" },
        { id: "save",           label: "File: Save",                        shortcut: "Ctrl+S" },
        { id: "saveAs",         label: "File: Save As...",                  shortcut: "" },
        { id: "deleteFile",     label: "File: Delete Active File...",       shortcut: "" },
        { id: "revealRyoFiles", label: "Ryoku: Reveal in RyoFiles",         shortcut: "" },
        { id: "reloadTheme",    label: "Ryoku: Reload System Theme",        shortcut: "Space tr" },
        { id: "agents",         label: "AI: Open Antigravity & Claude Code", shortcut: "Ctrl+Shift+A" },
        { id: "snippets",       label: "Snippets: Open Command Snippets",   shortcut: "Ctrl+Shift+S" },
        { id: "keybinds",       label: "Help: Open Keybinds Reference",     shortcut: "Ctrl+Shift+K" },
        { id: "openTerminal",   label: "Terminal: Open Kitty",              shortcut: "Ctrl+Shift+T" },
        { id: "settings",       label: "Preferences: Open Settings",        shortcut: "Ctrl+," },
        { id: "quit",           label: "NeoChud: Quit",                     shortcut: "" }
    ]

    readonly property var filtered: {
        var q = query.trim().toLowerCase();
        if (!q) return commands;
        var out = [];
        for (var i = 0; i < commands.length; i++) {
            if (commands[i].label.toLowerCase().indexOf(q) >= 0) out.push(commands[i]);
        }
        return out;
    }

    function open() {
        visible = true;
        query = "";
        selectedIndex = 0;
        input.text = "";
        input.forceActiveFocus();
    }

    function close() {
        visible = false;
        dismissed();
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.close()
    }

    Rectangle {
        width: Math.min(600, parent.width - 72)
        height: Math.min(430, 62 + Math.max(1, root.filtered.length) * 30 + 14)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 52
        radius: 12
        color: root.theme.card
        border.width: 1
        border.color: root.theme.line

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                radius: 8
                color: root.theme.page
                border.width: 1
                border.color: root.theme.accent

                TextInput {
                    id: input
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    verticalAlignment: TextInput.AlignVCenter
                    color: root.theme.fg
                    font.family: root.theme.uiFont
                    font.pixelSize: 13
                    onTextChanged: {
                        root.query = text;
                        root.selectedIndex = 0;
                    }

                    Text {
                        visible: input.text.length === 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: "> Type a NeoChud command..."
                        color: root.theme.fg3
                        font.family: root.theme.uiFont
                        font.pixelSize: 13
                    }

                    Keys.onEscapePressed: root.close()
                    Keys.onDownPressed: {
                        if (root.filtered.length > 0) {
                            root.selectedIndex = (root.selectedIndex + 1) % root.filtered.length;
                            cmdList.positionViewAtIndex(root.selectedIndex, ListView.Contain);
                        }
                    }
                    Keys.onUpPressed: {
                        if (root.filtered.length > 0) {
                            root.selectedIndex = (root.selectedIndex - 1 + root.filtered.length) % root.filtered.length;
                            cmdList.positionViewAtIndex(root.selectedIndex, ListView.Contain);
                        }
                    }
                    Keys.onReturnPressed: {
                        if (root.filtered.length > 0 && root.selectedIndex < root.filtered.length) {
                            var id = root.filtered[root.selectedIndex].id;
                            root.close();
                            root.commandSelected(id);
                        }
                    }
                }
            }

            ListView {
                id: cmdList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                model: root.filtered

                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    readonly property bool sel: index === root.selectedIndex
                    width: ListView.view.width
                    height: 28
                    radius: 6
                    color: sel ? root.theme.accentSoft : (cHov.containsMouse ? root.theme.hover : "transparent")

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: modelData.label
                            color: sel ? root.theme.accentFg : root.theme.fg
                            font.family: root.theme.uiFont
                            font.pixelSize: 12
                        }
                        Text {
                            visible: Boolean(modelData.shortcut)
                            text: modelData.shortcut || ""
                            color: sel ? root.theme.accentFg : root.theme.fg3
                            font.family: root.theme.monoFont
                            font.pixelSize: 10
                        }
                    }

                    MouseArea {
                        id: cHov
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.selectedIndex = index
                        onClicked: {
                            var id = modelData.id;
                            root.close();
                            root.commandSelected(id);
                        }
                    }
                }
            }
        }
    }
}
