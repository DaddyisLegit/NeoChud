import QtQuick
import QtQuick.Layouts

// Searchable Keybinds cheat-sheet overlay opened from the TopBar or Ctrl+Shift+K.
Rectangle {
    id: root

    required property var theme
    property string query: ""

    signal dismissed()

    color: Qt.rgba(0, 0, 0, 0.48)

    readonly property var allGroups: [
        {
            category: "IDE Shortcuts",
            binds: [
                { keys: "Ctrl+N",       desc: "New file in workspace" },
                { keys: "Ctrl+P",       desc: "Quick Open file finder" },
                { keys: "Ctrl+Shift+P", desc: "Command Palette" },
                { keys: "Ctrl+Shift+F", desc: "Find in Files (workspace search)" },
                { keys: "Ctrl+Shift+H", desc: "Find & Replace across files" },
                { keys: "Ctrl+Shift+M", desc: "Toggle Problems panel" },
                { keys: "Ctrl+`",       desc: "Toggle Docked Terminal" },
                { keys: "F12 / Shift+F12", desc: "LSP Go to Definition / References" },
                { keys: "F2 / F9",      desc: "LSP Rename Symbol / Toggle Breakpoint" },
                { keys: "Ctrl+G",       desc: "Go to Line" },
                { keys: "Alt+Left/Right", desc: "Navigate Back / Forward" },
                { keys: "Ctrl+Shift+R", desc: "Run Active File" },
                { keys: "Ctrl+Space",   desc: "Trigger autocomplete popup" },
                { keys: "Ctrl+Shift+Z", desc: "Toggle Focus Mode (editor only)" },
                { keys: "F11",          desc: "Toggle Focus Mode" },
                { keys: "Ctrl+B",       desc: "Toggle Explorer / Outline sidebar" },
                { keys: "Ctrl+Shift+O", desc: "Show document Outline & open buffers" },
                { keys: "Ctrl+Shift+A", desc: "Open AI Agents (Antigravity & Claude Code)" },
                { keys: "Ctrl+Shift+S", desc: "Open Command Snippets manager" },
                { keys: "Ctrl+Shift+K", desc: "Toggle Keybinds reference" },
                { keys: "Ctrl+Shift+T", desc: "Open Kitty terminal in workspace" },
                { keys: "Ctrl+S",       desc: "Save current buffer" },
                { keys: "Ctrl+= / -",   desc: "Zoom editor font size in / out" },
                { keys: "Ctrl+,",       desc: "Open IDE settings" }
            ]
        },
        {
            category: "Neovim Modes & Editing",
            binds: [
                { keys: "i / a / o",    desc: "Insert before / after / new line below" },
                { keys: "Esc",          desc: "Return to Normal mode & clear search" },
                { keys: "v / V / Ctrl+V", desc: "Visual char / line / block mode" },
                { keys: "dd / yy / p",  desc: "Delete line / yank line / paste" },
                { keys: "u / Ctrl+R",   desc: "Undo / redo last change" },
                { keys: "/pattern",     desc: "Search forward (n / N next / prev)" },
                { keys: ":w / :q / :wq", desc: "Write / quit / write and quit" }
            ]
        },
        {
            category: "Buffers, Splits & Diagnostics",
            binds: [
                { keys: "Ctrl+H/J/K/L", desc: "Move focus between splits" },
                { keys: ":vsplit / :split", desc: "Open vertical / horizontal split" },
                { keys: "Space bn / bp", desc: "Next / previous buffer" },
                { keys: "Space bd",     desc: "Close current buffer" },
                { keys: "[d / ]d",      desc: "Previous / next diagnostic" },
                { keys: "Space d",      desc: "Open diagnostic float for line" },
                { keys: "Space tr",     desc: "Reload live Ryoku colors.json theme" }
            ]
        }
    ]

    readonly property var filteredGroups: {
        var q = query.trim().toLowerCase();
        if (q.length === 0) return allGroups;
        var out = [];
        for (var i = 0; i < allGroups.length; i++) {
            var g = allGroups[i];
            var matched = [];
            for (var j = 0; j < g.binds.length; j++) {
                var b = g.binds[j];
                if (b.keys.toLowerCase().indexOf(q) >= 0 ||
                    b.desc.toLowerCase().indexOf(q) >= 0 ||
                    g.category.toLowerCase().indexOf(q) >= 0) {
                    matched.push(b);
                }
            }
            if (matched.length > 0) {
                out.push({ category: g.category, binds: matched });
            }
        }
        return out;
    }

    function open() {
        visible = true;
        query = "";
        searchInput.text = "";
        searchInput.forceActiveFocus();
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
        width: Math.min(680, parent.width - 72)
        height: Math.min(540, parent.height - 96)
        anchors.centerIn: parent
        radius: root.theme.radiusPage
        color: root.theme.card
        border.width: 1
        border.color: root.theme.line

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 12

            RowLayout {
                Layout.fillWidth: true

                Text {
                    Layout.fillWidth: true
                    text: "Keybinds"
                    color: root.theme.fg
                    font.family: root.theme.uiFont
                    font.pixelSize: 16
                    font.bold: true
                }

                Text {
                    text: "Esc to close"
                    color: root.theme.fg3
                    font.family: root.theme.monoFont
                    font.pixelSize: 11
                }

                Rectangle {
                    width: 26; height: 26
                    radius: root.theme.radiusControl
                    color: xHover.containsMouse ? root.theme.hover : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: "×"
                        color: root.theme.fg2
                        font.pixelSize: 16
                    }
                    MouseArea {
                        id: xHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.close()
                    }
                }
            }

            // Search box
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                radius: root.theme.radiusCard
                color: root.theme.page
                border.width: 1
                border.color: searchInput.activeFocus ? root.theme.accent : root.theme.lineSoft

                TextInput {
                    id: searchInput
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    verticalAlignment: TextInput.AlignVCenter
                    color: root.theme.fg
                    font.family: root.theme.uiFont
                    font.pixelSize: 12
                    onTextChanged: root.query = text

                    Text {
                        visible: searchInput.text.length === 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Filter keybinds (e.g. split, save, buffer, snippet)..."
                        color: root.theme.fg3
                        font.family: root.theme.uiFont
                        font.pixelSize: 12
                    }

                    Keys.onEscapePressed: root.close()
                }
            }

            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentHeight: groupsCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: groupsCol
                    width: parent.width
                    spacing: 16

                    Repeater {
                        model: root.filteredGroups

                        delegate: Column {
                            required property var modelData
                            width: groupsCol.width
                            spacing: 6

                            Text {
                                text: modelData.category.toUpperCase()
                                color: root.theme.accent
                                font.family: root.theme.uiFont
                                font.pixelSize: 10
                                font.bold: true
                                font.letterSpacing: 0.9
                            }

                            Repeater {
                                model: modelData.binds

                                delegate: Rectangle {
                                    required property var modelData
                                    width: groupsCol.width
                                    height: 30
                                    radius: root.theme.radiusControl
                                    color: root.theme.page

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 12
                                        spacing: 12

                                        Rectangle {
                                            Layout.preferredWidth: Math.max(118, keyLbl.implicitWidth + 14)
                                            Layout.preferredHeight: 20
                                            radius: 3
                                            color: root.theme.field

                                            Text {
                                                id: keyLbl
                                                anchors.centerIn: parent
                                                text: modelData.keys
                                                color: root.theme.fg
                                                font.family: root.theme.monoFont
                                                font.pixelSize: 11
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.desc
                                            color: root.theme.fg2
                                            font.family: root.theme.uiFont
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        visible: root.filteredGroups.length === 0
                        text: "No matching keybinds."
                        color: root.theme.fg3
                        font.family: root.theme.uiFont
                        font.pixelSize: 12
                    }
                }
            }
        }
    }
}
