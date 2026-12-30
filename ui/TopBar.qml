import QtQuick
import QtQuick.Layouts

// Top IDE menu bar (`ground` plane) with Files, Tools, Keybinds, and Command Snippets.
Rectangle {
    id: root

    required property var theme
    property string workspaceName: "Workspace"
    property string openMenu: "" // "" | "files" | "tools"
    property bool keybindsOpen: false
    property bool snippetsOpen: false
    property bool agentsOpen: false
    property bool devToolsOpen: false
    property bool sidebarVisible: true
    property bool focusMode: false
    property string activeFileName: "[No Name]"

    signal actionTriggered(string actionId)
    signal toggleKeybinds()
    signal toggleSnippets()
    signal toggleAgents()
    signal toggleDevTools()
    signal runActiveFile()
    signal toggleFocusMode()
    signal openQuickOpen()
    signal openCommandPalette()

    implicitHeight: 38
    color: theme.ground
    z: 20

    function closeMenus() {
        openMenu = "";
    }

    // Bottom subtle hairline
    Rectangle {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: theme.lineSoft
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 4

        // Compact brand mark
        Row {
            spacing: 7
            Layout.rightMargin: 8

            Rectangle {
                width: 18
                height: 18
                radius: 4
                color: root.theme.card
                border.width: 1
                border.color: root.theme.line

                Text {
                    anchors.centerIn: parent
                    text: "N"
                    color: root.theme.accent
                    font.family: root.theme.monoFont
                    font.pixelSize: 11
                    font.bold: true
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "NeoChud"
                color: root.theme.fg
                font.family: root.theme.uiFont
                font.pixelSize: 12
                font.bold: true
            }
        }

        // Top Bar Menus: Files, Tools, AI Agents, Dev, Keybinds, Snippets
        Repeater {
            model: [
                { id: "files",    label: "Files" },
                { id: "tools",    label: "Tools" },
                { id: "devtools", label: "Dev" },
                { id: "agents",   label: "AI Agents" },
                { id: "keybinds", label: "Keybinds" },
                { id: "snippets", label: "Snippets" }
            ]

            delegate: Rectangle {
                id: menuBtn
                required property var modelData
                readonly property bool isActive:
                    (modelData.id === "files" && root.openMenu === "files") ||
                    (modelData.id === "tools" && root.openMenu === "tools") ||
                    (modelData.id === "devtools" && root.devToolsOpen) ||
                    (modelData.id === "agents" && root.agentsOpen) ||
                    (modelData.id === "keybinds" && root.keybindsOpen) ||
                    (modelData.id === "snippets" && root.snippetsOpen)

                Layout.preferredWidth: btnLbl.implicitWidth + 20
                Layout.preferredHeight: 26
                radius: root.theme.radiusControl
                color: isActive
                    ? root.theme.accentSoft
                    : (btnMouse.containsMouse ? root.theme.hover : "transparent")
                border.width: isActive ? 1 : 0
                border.color: isActive ? root.theme.accent : "transparent"

                Text {
                    id: btnLbl
                    anchors.centerIn: parent
                    text: modelData.label
                    color: isActive ? root.theme.accentFg : (btnMouse.containsMouse ? root.theme.fg : root.theme.fg2)
                    font.family: root.theme.uiFont
                    font.pixelSize: 12
                    font.weight: isActive ? Font.Medium : Font.Normal
                }

                MouseArea {
                    id: btnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (modelData.id === "files" || modelData.id === "tools") {
                            root.openMenu = (root.openMenu === modelData.id) ? "" : modelData.id;
                        } else if (modelData.id === "devtools") {
                            root.openMenu = "";
                            root.toggleDevTools();
                        } else if (modelData.id === "agents") {
                            root.openMenu = "";
                            root.toggleAgents();
                        } else if (modelData.id === "keybinds") {
                            root.openMenu = "";
                            root.toggleKeybinds();
                        } else if (modelData.id === "snippets") {
                            root.openMenu = "";
                            root.toggleSnippets();
                        }
                    }
                }
            }
        }

        Item { Layout.fillWidth: true }

        // Xcode-style Run ▶ button
        Rectangle {
            Layout.preferredWidth: runLbl.implicitWidth + 18
            Layout.preferredHeight: 24
            radius: 6
            color: runMouse.containsMouse ? root.theme.accentSoft : root.theme.card
            border.width: 1
            border.color: runMouse.containsMouse ? root.theme.accent : root.theme.lineSoft

            Text {
                id: runLbl
                anchors.centerIn: parent
                text: "▶  Run"
                color: runMouse.containsMouse ? root.theme.accentFg : root.theme.accent
                font.family: root.theme.uiFont
                font.pixelSize: 11
                font.weight: Font.Medium
            }

            MouseArea {
                id: runMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.openMenu = "";
                    root.runActiveFile();
                }
            }
        }

        // Focus mode toggle button
        Rectangle {
            Layout.preferredWidth: focusLbl.implicitWidth + 16
            Layout.preferredHeight: 24
            radius: root.theme.radiusControl
            color: root.focusMode
                ? root.theme.accentSoft
                : (focusMouse.containsMouse ? root.theme.hover : "transparent")
            border.width: focusMouse.containsMouse ? 1 : 0
            border.color: root.theme.lineSoft

            Text {
                id: focusLbl
                anchors.centerIn: parent
                text: "Focus"
                color: focusMouse.containsMouse ? root.theme.fg : root.theme.fg2
                font.family: root.theme.uiFont
                font.pixelSize: 11
            }

            MouseArea {
                id: focusMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.openMenu = "";
                    root.toggleFocusMode();
                }
            }
        }

        // Right-side Quick Open pill
        Rectangle {
            Layout.preferredWidth: Math.min(240, Math.max(150, qoRow.implicitWidth + 20))
            Layout.preferredHeight: 24
            radius: root.theme.radiusControl
            color: qoMouse.containsMouse ? root.theme.hover : root.theme.card
            border.width: 1
            border.color: root.theme.lineSoft

            RowLayout {
                id: qoRow
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 8
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: "Find file..."
                    color: root.theme.fg3
                    font.family: root.theme.uiFont
                    font.pixelSize: 11
                }

                Rectangle {
                    width: hintLbl.implicitWidth + 8
                    height: 16
                    radius: 3
                    color: root.theme.field

                    Text {
                        id: hintLbl
                        anchors.centerIn: parent
                        text: "Ctrl+P"
                        color: root.theme.fg2
                        font.family: root.theme.monoFont
                        font.pixelSize: 9
                    }
                }
            }

            MouseArea {
                id: qoMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.openMenu = "";
                    root.openQuickOpen();
                }
            }
        }
    }

    // Anchored dropdown menu for Files / Tools
    readonly property var filesItems: [
        { id: "newFile",      label: "New File...",           shortcut: "Ctrl+N" },
        { id: "newFolder",    label: "New Folder...",         shortcut: "" },
        { id: "newTemplate",  label: "New Project Template...", shortcut: "" },
        { id: "quickOpen",    label: "Open File...",          shortcut: "Ctrl+P" },
        { id: "sep1",         sep: true },
        { id: "save",         label: "Save",                  shortcut: "Ctrl+S" },
        { id: "saveAs",       label: "Save As...",            shortcut: "" },
        { id: "saveAll",      label: "Save All",              shortcut: ":wa" },
        { id: "sep2",         sep: true },
        { id: "deleteFile",   label: "Delete Active File...", shortcut: "" },
        { id: "sep3",         sep: true },
        { id: "nextBuffer",   label: "Next Buffer",           shortcut: "Space bn" },
        { id: "prevBuffer",   label: "Previous Buffer",       shortcut: "Space bp" },
        { id: "closeBuffer",  label: "Close Buffer",          shortcut: "Space bd" },
        { id: "sep4",         sep: true },
        { id: "refreshTree",  label: "Refresh Explorer",      shortcut: "" },
        { id: "quit",         label: "Quit IDE",              shortcut: "" }
    ]

    readonly property var toolsItems: [
        { id: "toggleSidebar",  label: root.sidebarVisible ? "Hide Sidebar" : "Show Sidebar", shortcut: "Ctrl+B" },
        { id: "showOutline",    label: "Document Outline",       shortcut: "Ctrl+Shift+O" },
        { id: "showGit",        label: "Git Panel",              shortcut: "" },
        { id: "toggleProblems", label: "Problems Panel",         shortcut: "Ctrl+Shift+M" },
        { id: "toggleTerminal", label: "Docked Terminal",        shortcut: "Ctrl+`" },
        { id: "toggleDebug",    label: "Debug Panel (nvim-dap)", shortcut: "" },
        { id: "toggleTests",    label: "Test Explorer",          shortcut: "" },
        { id: "replaceInFiles", label: "Find & Replace...",      shortcut: "Ctrl+Shift+H" },
        { id: "snippets",       label: "Command Snippets",       shortcut: "Ctrl+Shift+S" },
        { id: "agents",         label: "AI Agents (Claude / AG)", shortcut: "Ctrl+Shift+A" },
        { id: "sep1",           sep: true },
        { id: "vsplit",         label: "Vertical Split",         shortcut: ":vsplit" },
        { id: "split",          label: "Horizontal Split",       shortcut: ":split" },
        { id: "sep2",           sep: true },
        { id: "openTerminal",   label: "Open Kitty Terminal",    shortcut: "Ctrl+Shift+T" },
        { id: "revealRyoFiles", label: "Open in RyoFiles",       shortcut: "" },
        { id: "focusMode",      label: "Focus Mode",             shortcut: "Ctrl+Shift+Z" },
        { id: "reloadTheme",    label: "Reload Ryoku Theme",     shortcut: "Space tr" },
        { id: "settings",       label: "Settings",               shortcut: "Ctrl+," }
    ]

    Rectangle {
        id: dropdown
        visible: root.openMenu === "files" || root.openMenu === "tools"
        x: root.openMenu === "files" ? 104 : 158
        y: root.height + 2
        width: 248
        height: menuCol.implicitHeight + 12
        radius: root.theme.radiusCard
        color: root.theme.card
        border.width: 1
        border.color: root.theme.line
        z: 100

        Column {
            id: menuCol
            anchors.fill: parent
            anchors.margins: 6
            spacing: 2

            Repeater {
                model: root.openMenu === "files" ? root.filesItems : root.toolsItems

                delegate: Item {
                    required property var modelData
                    width: menuCol.width
                    height: modelData.sep ? 7 : 28

                    Rectangle {
                        visible: Boolean(modelData.sep)
                        anchors.centerIn: parent
                        width: parent.width - 8
                        height: 1
                        color: root.theme.lineSoft
                    }

                    Rectangle {
                        visible: !modelData.sep
                        anchors.fill: parent
                        radius: root.theme.radiusControl
                        color: itemMouse.containsMouse ? root.theme.hover : "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                text: modelData.label || ""
                                color: itemMouse.containsMouse ? root.theme.fg : root.theme.fg2
                                font.family: root.theme.uiFont
                                font.pixelSize: 12
                            }

                            Text {
                                visible: Boolean(modelData.shortcut)
                                text: modelData.shortcut || ""
                                color: root.theme.fg3
                                font.family: root.theme.monoFont
                                font.pixelSize: 10
                            }
                        }

                        MouseArea {
                            id: itemMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var id = modelData.id;
                                root.openMenu = "";
                                root.actionTriggered(id);
                            }
                        }
                    }
                }
            }
        }
    }
}
