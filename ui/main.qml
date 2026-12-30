import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// NeoChud - Main Quickshell Window
// Layered Lithic-inspired Neovim IDE skin synced natively to Ryoku Linux themes,
// featuring autocomplete, Focus Mode, RyoFiles integration, and AI agent launchers.
FloatingWindow {
    id: win

    title: ideState.fileName && ideState.fileName !== "[No Name]"
        ? ideState.fileName + (ideState.modified ? " ●" : "") + " — NeoChud"
        : "NeoChud"
    implicitWidth: 1200
    implicitHeight: 760
    minimumSize: Qt.size(720, 440)
    color: theme.ground

    // Environment injected by backend/launch.sh (with Quickshell.shellDir fallback)
    readonly property string ideRoot: Quickshell.env("RYOKU_IDE_ROOT")
        || String(Quickshell.shellDir).replace(/\/ui\/?$/, "")
    readonly property string workspaceCwd: Quickshell.env("RYOKU_IDE_CWD") || ideRoot
    readonly property string initialFile: Quickshell.env("RYOKU_IDE_FILE") || ""
    readonly property string socketPath: Quickshell.env("RYOKU_NEOVIM_SOCKET")
        || ("/tmp/neochud-" + Math.floor(Math.random() * 100000) + ".sock")
    readonly property bool attachOnly: Quickshell.env("RYOKU_IDE_ATTACH_ONLY") === "1"
    readonly property string extraNvimArgsJson: Quickshell.env("RYOKU_IDE_NVIM_ARGS") || ""
    readonly property string stateBase: Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")
    readonly property string settingsPath: stateBase + "/neochud/settings.json"
    readonly property string legacySettingsPath: stateBase + "/ryoku-neovim-ide/settings.json"
    readonly property string snippetsPath: stateBase + "/neochud/snippets.json"
    readonly property string legacySnippetsPath: stateBase + "/ryoku-neovim-ide/snippets.json"

    property bool connected: false
    property bool sidebarVisible: true
    property bool settingsTabOpen: false
    property bool settingsTabActive: false
    property bool focusMode: false
    property bool savedSidebarBeforeFocus: true
    property bool showFocusHint: false
    property string workspaceName: workspaceCwd.split("/").filter(Boolean).pop() || "Workspace"
    property string statusToast: ""
    property var agentsInfo: ({})
    property var projectInfo: ({})
    property var templateTools: ({ python: true, cpp: false, kotlin: false })
    property bool userDismissedWelcome: false

    // Docked Bottom Drawer state (Problems / Terminal / Debug / Tests)
    property bool drawerOpen: false
    property string drawerTab: "problems"
    property var diagnosticsList: []
    property var diagCountsAll: ({ errors: 0, warnings: 0, info: 0, hints: 0 })
    property bool termRunning: false
    property var dapState: ({ installed: false, active: false, status: "Idle", installHint: "", breakpoints: [], frames: [], variables: [] })
    property var testsData: ({ runner: "", tests: [], summary: { pass: 0, fail: 0, skip: 0, total: 0 }, output: "" })
    property bool testsRunning: false
    property var gitData: ({ isRepo: false, branch: "", ahead: 0, behind: 0, staged: [], unstaged: [], untracked: [], error: "" })
    property int windowCount: 1

    property var snippets: [
        {
            id: "starter-lua-mod",
            title: "Lua module boilerplate",
            tag: "lua",
            kind: "code",
            body: "local M = {}\n\nfunction M.setup()\n  \nend\n\nreturn M"
        },
        {
            id: "starter-py-main",
            title: "Python main guard",
            tag: "py",
            kind: "code",
            body: "def main() -> int:\n    return 0\n\n\nif __name__ == \"__main__\":\n    raise SystemExit(main())"
        },
        {
            id: "starter-bash-strict",
            title: "Bash strict mode header",
            tag: "sh",
            kind: "code",
            body: "#!/usr/bin/env bash\nset -euo pipefail\n"
        },
        {
            id: "starter-cmd-reload",
            title: "Reload Ryoku theme",
            tag: "nvim",
            kind: "command",
            body: "RyokuReloadTheme"
        },
        {
            id: "starter-cmd-git",
            title: "Git status in terminal",
            tag: "git",
            kind: "command",
            body: "git status -sb"
        }
    ]

    readonly property var defaultCfg: ({
        fontSize: 14,
        fontFamily: "monospace",
        letterSpacingAdjust: 0,
        lineHeightScale: 1.22,
        relativeNumbers: false,
        wrapLines: false,
        cursorline: true,
        tabWidth: 4,
        showBreadcrumbs: true,
        showWelcome: true,
        showStatusBar: true,
        autocompleteEnabled: true,
        autocompleteMinChars: 1,
        confirmDelete: true,
        autoSaveOnBlur: true,
        sessionRestore: true,
        formatOnSave: false,
        beginnerHints: true,
        syncRyokuTheme: true,
        emitDesktopStatus: true,
        defaultPreviewUrl: "http://localhost:3000",
        holdTerminalOnRun: true,
        useUserConfig: false
    })

    property var cfg: Object.assign({}, defaultCfg)

    property var ideState: ({
        mode: "NORMAL",
        fileName: "[No Name]",
        filePath: "",
        modified: false,
        filetype: "text",
        encoding: "utf-8",
        gitBranch: "",
        diagErrors: 0,
        diagWarnings: 0,
        diagInfo: 0,
        line: 1,
        col: 1,
        totalLines: 1,
        percent: 0,
        buffers: []
    })

    function showToast(msg) {
        statusToast = msg;
        toastTimer.restart();
    }

    function sendBridge(payload) {
        if (!bridge.running) return;
        bridge.write(JSON.stringify(payload) + "\n");
    }

    function saveCfg(nextCfg) {
        cfg = Object.assign({}, defaultCfg, cfg, nextCfg);
        settingsFile.setText(JSON.stringify(cfg, null, 2));
        sendBridge({ type: "cmd", command: cfg.relativeNumbers ? "set number relativenumber" : "set nonumber norelativenumber" });
        sendBridge({ type: "cmd", command: cfg.wrapLines ? "set wrap" : "set nowrap" });
        sendBridge({ type: "cmd", command: cfg.cursorline !== false ? "set cursorline" : "set nocursorline" });
        sendBridge({ type: "cmd", command: "set shiftwidth=" + cfg.tabWidth + " tabstop=" + cfg.tabWidth + " softtabstop=" + cfg.tabWidth });
        sendBridge({ type: "set_option", key: "formatOnSave", value: Boolean(cfg.formatOnSave) });
        sendBridge({ type: "set_option", key: "sessionRestore", value: cfg.sessionRestore !== false });
        editor.forceResize();
    }

    function openDrawerTab(tabId) {
        if (drawerOpen && drawerTab === tabId) {
            drawerOpen = false;
            editor.forceActiveFocus();
            return;
        }
        drawerOpen = true;
        drawerTab = tabId;
        if (tabId === "problems") sendBridge({ type: "get_diagnostics" });
        else if (tabId === "terminal") {
            if (!termRunning) sendBridge({ type: "terminal_start" });
            bottomDrawer.focusTerminalInput();
        } else if (tabId === "debug") sendBridge({ type: "dap_status" });
        else if (tabId === "tests") sendBridge({ type: "discover_tests" });
    }

    function jumpToFileLineCol(path, line, col) {
        if (!path) return;
        win.settingsTabActive = false;
        win.sendBridge({ type: "open", path: path });
        var l = Math.max(1, parseInt(line, 10) || 1);
        var c = Math.max(1, parseInt(col, 10) || 1);
        win.sendBridge({ type: "cmd", command: "silent! call cursor(" + l + ", " + c + ") | normal! zz" });
        editor.forceActiveFocus();
    }

    function openSettingsTab() {
        settingsTabOpen = true;
        settingsTabActive = true;
        keybindsOverlay.visible = false;
        snippetsOverlay.visible = false;
        agentsOverlay.visible = false;
        devToolsOverlay.visible = false;
        searchOverlay.visible = false;
        commandPalette.visible = false;
        quickOpen.visible = false;
        topBar.closeMenus();
        settingsTab.open();
    }

    function closeSettingsTab() {
        settingsTabOpen = false;
        settingsTabActive = false;
        editor.forceActiveFocus();
    }

    function launchTerminal(shellCmd) {
        if (shellCmd && shellCmd.length > 0) {
            termProc.command = ["kitty", "--directory", win.workspaceCwd, "--hold", "bash", "-lc", shellCmd];
        } else {
            termProc.command = ["kitty", "--directory", win.workspaceCwd];
        }
        termProc.startDetached();
    }

    function launchAgent(agentId, action, promptText) {
        var meta = (agentsInfo && agentsInfo[agentId]) ? agentsInfo[agentId] : null;
        if (!meta || !meta.available || !meta.path) {
            showToast(agentId + " CLI/app not found");
            return;
        }
        var bin = meta.path;
        if (agentId === "claude") {
            var argv = ["kitty", "--directory", win.workspaceCwd, "--", bin];
            if (action === "explain" && ideState.filePath) {
                argv.push("Explain " + ideState.filePath + " concisely.");
            } else if (action === "prompt" && promptText && promptText.length > 0) {
                argv.push(promptText);
            }
            termProc.command = argv;
            termProc.startDetached();
            showToast("Opened Claude Code");
        } else if (agentId === "antigravity") {
            if (meta.mode === "cli") {
                var cliArgv = ["kitty", "--directory", win.workspaceCwd, "--", bin];
                if (action === "file" && ideState.filePath) cliArgv.push(ideState.filePath);
                termProc.command = cliArgv;
            } else {
                var appArgv = [bin];
                appArgv.push((action === "file" && ideState.filePath) ? ideState.filePath : win.workspaceCwd);
                termProc.command = appArgv;
            }
            termProc.startDetached();
            showToast("Opened Antigravity");
        }
    }

    function toggleFocusMode() {
        if (!focusMode) {
            savedSidebarBeforeFocus = sidebarVisible;
            focusMode = true;
            sidebarVisible = false;
            topBar.closeMenus();
            showFocusHint = true;
            focusHintTimer.restart();
        } else {
            focusMode = false;
            sidebarVisible = savedSidebarBeforeFocus;
            showFocusHint = false;
        }
        editor.forceResize();
        editor.forceActiveFocus();
    }

    function openOverlay(targetOverlay) {
        keybindsOverlay.visible = false;
        snippetsOverlay.visible = false;
        agentsOverlay.visible = false;
        devToolsOverlay.visible = false;
        searchOverlay.visible = false;
        commandPalette.visible = false;
        quickOpen.visible = false;
        diffOverlay.visible = false;
        lspOverlay.visible = false;
        templatesOverlay.visible = false;
        topBar.closeMenus();
        if (targetOverlay === "keybinds") keybindsOverlay.open();
        else if (targetOverlay === "snippets") snippetsOverlay.open();
        else if (targetOverlay === "agents") agentsOverlay.open();
        else if (targetOverlay === "devTools") devToolsOverlay.open();
        else if (targetOverlay === "searchFiles") searchOverlay.open(false);
        else if (targetOverlay === "replaceInFiles") searchOverlay.open(true);
        else if (targetOverlay === "commandPalette") commandPalette.open();
        else if (targetOverlay === "newTemplate") templatesOverlay.open();
        else if (targetOverlay === "settings") win.openSettingsTab();
        else if (targetOverlay === "quickOpen") quickOpen.open();
    }

    function saveSnippets(nextList) {
        snippets = nextList;
        snippetsFile.setText(JSON.stringify(nextList, null, 2));
        showToast("Snippets saved");
    }

    function handleTopBarAction(actionId) {
        if (actionId === "newFile") {
            win.sidebarVisible = true;
            sidebar.startNewFile(win.workspaceCwd);
        } else if (actionId === "newFolder") {
            win.sidebarVisible = true;
            sidebar.startNewDir(win.workspaceCwd);
        } else if (actionId === "quickOpen") {
            win.openOverlay("quickOpen");
        } else if (actionId === "save") {
            win.sendBridge({ type: "save_file" });
            editor.forceActiveFocus();
        } else if (actionId === "newTemplate") {
            win.sendBridge({ type: "template_tools" });
            win.openOverlay("newTemplate");
        } else if (actionId === "saveAs") {
            promptOverlay.openInput(
                "saveAs",
                "Save File As",
                "relative/path/to/file.ext",
                ideState.fileName && ideState.fileName !== "[No Name]" ? ideState.fileName : "",
                "Save",
                {}
            );
        } else if (actionId === "deleteFile") {
            if (!ideState.filePath) {
                showToast("No saved file to delete");
                return;
            }
            promptOverlay.openConfirm(
                "delete",
                "Delete File",
                "Permanently delete '" + ideState.fileName + "' from disk?",
                "Delete",
                true,
                { path: ideState.filePath }
            );
        } else if (actionId === "saveAll") {
            win.sendBridge({ type: "cmd", command: "wall" });
            editor.forceActiveFocus();
        } else if (actionId === "nextBuffer") {
            win.sendBridge({ type: "cmd", command: "bnext" });
            editor.forceActiveFocus();
        } else if (actionId === "prevBuffer") {
            win.sendBridge({ type: "cmd", command: "bprevious" });
            editor.forceActiveFocus();
        } else if (actionId === "closeBuffer") {
            win.sendBridge({ type: "cmd", command: "bdelete" });
            editor.forceActiveFocus();
        } else if (actionId === "refreshTree") {
            sidebar.resetRoot(win.workspaceCwd);
            editor.forceActiveFocus();
        } else if (actionId === "toggleSidebar") {
            win.sidebarVisible = !win.sidebarVisible;
            editor.forceActiveFocus();
        } else if (actionId === "showOutline") {
            win.sidebarVisible = true;
            sidebar.activeTab = "outline";
            editor.forceActiveFocus();
        } else if (actionId === "showGit") {
            win.sidebarVisible = true;
            sidebar.activeTab = "git";
            win.sendBridge({ type: "git_status" });
        } else if (actionId === "toggleProblems") {
            win.openDrawerTab("problems");
        } else if (actionId === "toggleTerminal") {
            win.openDrawerTab("terminal");
        } else if (actionId === "toggleDebug") {
            win.openDrawerTab("debug");
        } else if (actionId === "toggleTests") {
            win.openDrawerTab("tests");
        } else if (actionId === "replaceInFiles") {
            win.openOverlay("replaceInFiles");
        } else if (actionId === "lspDefinition") {
            win.sendBridge({ type: "lsp_definition" });
            editor.forceActiveFocus();
        } else if (actionId === "lspReferences") {
            win.sendBridge({ type: "lsp_references" });
        } else if (actionId === "lspHover") {
            win.sendBridge({ type: "lsp_hover" });
        } else if (actionId === "lspRename") {
            promptOverlay.openInput("lspRename", "Rename Symbol", "New symbol name", "", "Rename", {});
        } else if (actionId === "toggleBreakpoint") {
            win.sendBridge({ type: "dap_action", action: "toggle_breakpoint" });
            editor.forceActiveFocus();
        } else if (actionId === "splitEqual") {
            win.sendBridge({ type: "split_equal" });
            editor.forceActiveFocus();
        } else if (actionId === "splitClose") {
            win.sendBridge({ type: "split_close" });
            editor.forceActiveFocus();
        } else if (actionId === "snippets") {
            win.openOverlay("snippets");
        } else if (actionId === "agents") {
            win.openOverlay("agents");
        } else if (actionId === "devTools") {
            win.openOverlay("devTools");
        } else if (actionId === "runFile") {
            win.sendBridge({ type: "run_file", path: win.ideState.filePath });
            editor.forceActiveFocus();
        } else if (actionId === "previewFrontend") {
            var p = win.projectInfo || {};
            if (p.hasPackageJson && p.devScript) {
                win.launchTerminal((p.nodeManager || "npm") + " run " + p.devScript);
            } else {
                win.launchTerminal("python3 -m http.server 5173 & sleep 0.6; xdg-open http://localhost:5173/" + (p.staticEntry || "") + "; wait");
            }
        } else if (actionId === "previewVercel") {
            var v = (win.projectInfo && win.projectInfo.vercelCli) ? "vercel dev" : "npx --yes vercel dev";
            win.launchTerminal(v);
        } else if (actionId === "formatFile") {
            win.sendBridge({ type: "format_file", path: win.ideState.filePath });
            editor.forceActiveFocus();
        } else if (actionId === "searchFiles") {
            win.openOverlay("searchFiles");
        } else if (actionId === "commandPalette") {
            win.openOverlay("commandPalette");
        } else if (actionId === "gotoLine") {
            promptOverlay.openInput("gotoLine", "Go to Line", "Line number (e.g. 42)", String(win.ideState.line || 1), "Jump", {});
        } else if (actionId === "navBack") {
            win.sendBridge({ type: "nav_back" });
            editor.forceActiveFocus();
        } else if (actionId === "navForward") {
            win.sendBridge({ type: "nav_forward" });
            editor.forceActiveFocus();
        } else if (actionId === "keybinds") {
            win.openOverlay("keybinds");
        } else if (actionId === "vsplit") {
            win.sendBridge({ type: "split_v" });
            editor.forceActiveFocus();
        } else if (actionId === "split") {
            win.sendBridge({ type: "split_h" });
            editor.forceActiveFocus();
        } else if (actionId === "diagnostics") {
            win.sendBridge({ type: "cmd", command: "lua vim.diagnostic.open_float()" });
            editor.forceActiveFocus();
        } else if (actionId === "openTerminal") {
            win.launchTerminal("");
        } else if (actionId === "revealRyoFiles") {
            win.sendBridge({ type: "reveal_in_ryofiles", path: win.ideState.filePath || win.workspaceCwd });
            editor.forceActiveFocus();
        } else if (actionId === "focusMode") {
            win.toggleFocusMode();
        } else if (actionId === "reloadTheme") {
            theme.reload();
            win.sendBridge({ type: "reload_theme" });
            showToast("Ryoku theme reloaded");
            editor.forceActiveFocus();
        } else if (actionId === "settings") {
            win.openOverlay("settings");
        } else if (actionId === "quit") {
            win.sendBridge({ type: "quit" });
            Qt.quit();
        }
    }

    function handleBridgeMessage(rawLine) {
        var line = rawLine.trim();
        if (line.length === 0) return;
        var msg;
        try {
            msg = JSON.parse(line);
        } catch (e) {
            return;
        }

        var t = msg.type;
        if (t === "ready") {
            connected = true;
            if (msg.cwdName) workspaceName = msg.cwdName;
            sidebar.resetRoot(msg.cwd || workspaceCwd);
            win.sendBridge({ type: "set_option", key: "formatOnSave", value: Boolean(win.cfg.formatOnSave) });
            win.sendBridge({ type: "set_option", key: "sessionRestore", value: win.cfg.sessionRestore !== false });
            editor.forceResize();
            editor.forceActiveFocus();
        } else if (t === "frame") {
            editor.applyFrame(msg);
        } else if (t === "state" && msg.state) {
            var s = msg.state;
            var f = s.file || {};
            var c = s.cursor || {};
            var d = s.diagnostics || {};
            var g = s.git || {};
            win.windowCount = s.window_count || 1;
            ideState = {
                mode: String(s.mode || "NORMAL").toUpperCase(),
                fileName: f.name || "[No Name]",
                filePath: f.path || "",
                modified: Boolean(f.modified),
                filetype: f.filetype || "text",
                encoding: f.encoding || "utf-8",
                gitBranch: g.branch || "",
                diagErrors: d.errors || 0,
                diagWarnings: d.warnings || 0,
                diagInfo: d.info || 0,
                line: c.line || 1,
                col: c.col || 1,
                totalLines: c.total || 1,
                percent: c.percent || 0,
                buffers: Array.isArray(s.buffers) ? s.buffers : []
            };
        } else if (t === "diagnostics") {
            diagnosticsList = msg.items || [];
            diagCountsAll = msg.counts || ({ errors: 0, warnings: 0, info: 0, hints: 0 });
        } else if (t === "lsp_locations") {
            lspOverlay.showLocations(msg.title || "Locations", msg.items || []);
        } else if (t === "lsp_hover" && msg.data) {
            lspOverlay.showHover(msg.data.symbol || "", msg.data.text || "");
        } else if (t === "git_status") {
            gitData = msg.data || gitData;
        } else if (t === "git_diff" && msg.data) {
            diffOverlay.showDiff(msg.data.path || "", Boolean(msg.data.staged), msg.data.diff || "");
        } else if (t === "terminal_output") {
            bottomDrawer.appendTerminalText(msg.text || "");
        } else if (t === "terminal_status") {
            termRunning = Boolean(msg.running);
        } else if (t === "dap_status") {
            dapState = msg.data || dapState;
        } else if (t === "tests_data") {
            testsData = msg.data || testsData;
            testsRunning = false;
        } else if (t === "template_tools") {
            templateTools = msg.tools || templateTools;
        } else if (t === "dir") {
            sidebar.setDirEntries(msg.path, msg.entries || []);
        } else if (t === "files") {
            quickOpen.items = msg.items || [];
        } else if (t === "outline") {
            sidebar.outlineItems = msg.items || [];
        } else if (t === "agents") {
            agentsInfo = msg.agents || ({});
        } else if (t === "project_info") {
            projectInfo = msg.info || ({});
        } else if (t === "search_results") {
            searchOverlay.results = msg.items || [];
            searchOverlay.errorMessage = msg.error || "";
        } else if (t === "replace_result") {
            searchOverlay.close();
        } else if (t === "completions") {
            editor.applyCompletions(msg.data);
        } else if (t === "refresh_tree") {
            sidebar.resetRoot(workspaceCwd);
            win.sendBridge({ type: "git_status" });
        } else if (t === "toast") {
            showToast(msg.message || "");
        } else if (t === "error") {
            connected = false;
            showToast("Neovim error: " + (msg.message || "unknown"));
        } else if (t === "disconnected") {
            connected = false;
            showToast("Neovim disconnected");
        }
    }

    IdeTheme {
        id: theme
        onThemeReloaded: win.sendBridge({ type: "reload_theme" })
    }

    Timer {
        id: toastTimer
        interval: 3500
        repeat: false
        onTriggered: win.statusToast = ""
    }

    Timer {
        id: focusHintTimer
        interval: 2600
        repeat: false
        onTriggered: win.showFocusHint = false
    }

    // Legacy path fallbacks migrate existing ryoku-neovim-ide settings/snippets transparently
    FileView {
        id: legacySettingsFile
        path: win.legacySettingsPath
        blockLoading: true
        printErrors: false
        onLoaded: {
            if (!settingsFile.text()) {
                try {
                    var parsed = JSON.parse(text());
                    if (parsed && typeof parsed === "object") win.cfg = Object.assign({}, win.cfg, parsed);
                } catch (e) {}
            }
        }
    }

    FileView {
        id: legacySnippetsFile
        path: win.legacySnippetsPath
        blockLoading: true
        printErrors: false
        onLoaded: {
            if (!snippetsFile.text()) {
                try {
                    var parsed = JSON.parse(text());
                    if (Array.isArray(parsed)) win.snippets = parsed;
                } catch (e) {}
            }
        }
    }

    FileView {
        id: settingsFile
        path: win.settingsPath
        blockLoading: true
        printErrors: false
        onLoaded: {
            try {
                var parsed = JSON.parse(text());
                if (parsed && typeof parsed === "object") {
                    win.cfg = Object.assign({}, win.cfg, parsed);
                }
            } catch (e) {}
        }
    }

    FileView {
        id: snippetsFile
        path: win.snippetsPath
        blockLoading: true
        printErrors: false
        onLoaded: {
            try {
                var parsed = JSON.parse(text());
                if (Array.isArray(parsed)) {
                    win.snippets = parsed;
                }
            } catch (e) {}
        }
    }

    // Detached terminal launcher (kitty in workspace cwd)
    Process {
        id: termProc
        running: false
    }

    // Python Msgpack-RPC bridge connected to headless Neovim
    Process {
        id: bridge
        running: true
        stdinEnabled: true
        command: {
            var args = [
                "python3",
                win.ideRoot + "/backend/nvim_bridge.py",
                "--ide-root", win.ideRoot,
                "--cwd", win.workspaceCwd,
                "--socket", win.socketPath
            ];
            if (win.attachOnly) {
                args.push("--attach-only");
            }
            if (win.initialFile.length > 0) {
                args.push("--file", win.initialFile);
            }
            if (win.extraNvimArgsJson.length > 0) {
                try {
                    var extra = JSON.parse(win.extraNvimArgsJson);
                    if (Array.isArray(extra)) {
                        for (var i = 0; i < extra.length; i++) {
                            args.push("--nvim-arg", String(extra[i]));
                        }
                    }
                } catch (e) {}
            }
            if (win.cfg.useUserConfig || Quickshell.env("RYOKU_IDE_USE_USER_CONFIG") === "1") {
                args.push("--use-user-config");
            }
            return args;
        }
        stdout: SplitParser {
            onRead: data => win.handleBridgeMessage(data)
        }
        stderr: SplitParser {
            onRead: data => {
                if (data.trim().length > 0) {
                    console.warn("[neochud]", data.trim());
                }
            }
        }
        onExited: function(code, status) {
            win.connected = false;
            if (code !== 0) {
                win.showToast("Bridge exited (code " + code + ")");
            }
        }
    }

    onClosed: {
        sendBridge({ type: "quit" });
        Qt.quit();
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Top Bar: Files, Tools, AI Agents, Keybinds, Command Snippets, Focus
        TopBar {
            id: topBar
            visible: !win.focusMode
            Layout.fillWidth: true
            theme: theme
            workspaceName: win.workspaceName
            sidebarVisible: win.sidebarVisible
            focusMode: win.focusMode
            keybindsOpen: keybindsOverlay.visible
            snippetsOpen: snippetsOverlay.visible
            agentsOpen: agentsOverlay.visible
            devToolsOpen: devToolsOverlay.visible
            activeFileName: win.ideState.fileName
            onActionTriggered: actionId => win.handleTopBarAction(actionId)
            onToggleDevTools: devToolsOverlay.visible ? devToolsOverlay.close() : win.openOverlay("devTools")
            onRunActiveFile: {
                win.sendBridge({ type: "run_file", path: win.ideState.filePath });
                editor.forceActiveFocus();
            }
            onToggleAgents: agentsOverlay.visible ? agentsOverlay.close() : win.openOverlay("agents")
            onToggleKeybinds: keybindsOverlay.visible ? keybindsOverlay.close() : win.openOverlay("keybinds")
            onToggleSnippets: snippetsOverlay.visible ? snippetsOverlay.close() : win.openOverlay("snippets")
            onToggleFocusMode: win.toggleFocusMode()
            onOpenQuickOpen: win.openOverlay("quickOpen")
        }

        // Main workspace: sidebar on `ground` + framed editor sheet on `page`
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            Sidebar {
                id: sidebar
                visible: win.sidebarVisible && !win.focusMode
                Layout.preferredWidth: 236
                Layout.fillHeight: true
                theme: theme
                workspaceName: win.workspaceName
                activeFilePath: win.ideState.filePath
                buffers: win.ideState.buffers
                onRequestDir: path => win.sendBridge({ type: "list_dir", path: path })
                onOpenFile: path => {
                    win.settingsTabActive = false;
                    win.sendBridge({ type: "open", path: path });
                    editor.forceActiveFocus();
                }
                onGotoLine: line => {
                    win.settingsTabActive = false;
                    win.sendBridge({ type: "goto_line", line: line });
                    editor.forceActiveFocus();
                }
                onActivateBuffer: id => {
                    win.settingsTabActive = false;
                    win.sendBridge({ type: "cmd", command: "buffer " + id });
                    editor.forceActiveFocus();
                }
                onCreateNewFile: path => {
                    win.sendBridge({ type: "new_file", path: path });
                    editor.forceActiveFocus();
                }
                onCreateNewDir: path => {
                    win.sendBridge({ type: "new_dir", path: path });
                    editor.forceActiveFocus();
                }
                onRenamePath: (oldPath, newPath) => {
                    win.sendBridge({ type: "rename_path", oldPath: oldPath, newPath: newPath });
                    editor.forceActiveFocus();
                }
                onRequestDelete: (path, name, isDir) => {
                    if (win.cfg.confirmDelete === false) {
                        win.sendBridge({ type: "delete_path", path: path });
                        return;
                    }
                    promptOverlay.openConfirm(
                        "delete",
                        isDir ? "Delete Folder" : "Delete File",
                        "Permanently delete '" + name + "'" + (isDir ? " and all contents inside it?" : " from disk?"),
                        "Delete",
                        true,
                        { path: path }
                    );
                }
                onCopyPath: path => win.sendBridge({ type: "copy_path", path: path })
                onRevealInRyoFiles: path => win.sendBridge({ type: "reveal_in_ryofiles", path: path })
                onRefreshTree: sidebar.resetRoot(win.workspaceCwd)
                gitData: win.gitData
                onGitRefresh: win.sendBridge({ type: "git_status" })
                onGitStage: p => win.sendBridge({ type: "git_stage", path: p })
                onGitUnstage: p => win.sendBridge({ type: "git_unstage", path: p })
                onGitDiff: (p, staged) => win.sendBridge({ type: "git_diff", path: p, staged: staged })
                onGitCommit: msg => win.sendBridge({ type: "git_commit", message: msg })
                onGitPush: promptOverlay.openConfirm(
                    "gitPush",
                    "Push to Remote",
                    "Push branch '" + (win.gitData.branch || "HEAD") + "' to the configured remote?",
                    "Push",
                    false,
                    {}
                )
            }

            // Framed editor sheet (distinct layer from sidebar)
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Rectangle {
                    id: editorSheet
                    anchors.fill: parent
                    anchors.topMargin: win.focusMode ? 0 : 8
                    anchors.rightMargin: win.focusMode ? 0 : 8
                    anchors.bottomMargin: win.focusMode ? 0 : 4
                    anchors.leftMargin: win.focusMode ? 0 : (win.sidebarVisible ? 0 : 8)
                    radius: win.focusMode ? 0 : theme.radiusPage
                    color: theme.page
                    border.width: win.focusMode ? 0 : 1
                    border.color: theme.lineSoft
                    clip: true

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0

                        TabBar {
                            visible: !win.focusMode
                            Layout.fillWidth: true
                            theme: theme
                            buffers: win.ideState.buffers
                            sidebarVisible: win.sidebarVisible
                            settingsTabOpen: win.settingsTabOpen
                            settingsTabActive: win.settingsTabActive
                            windowCount: win.windowCount
                            onActivateBuffer: id => {
                                win.settingsTabActive = false;
                                win.sendBridge({ type: "cmd", command: "buffer " + id });
                                editor.forceActiveFocus();
                            }
                            onCloseBuffer: id => {
                                win.sendBridge({ type: "cmd", command: "bdelete " + id });
                                editor.forceActiveFocus();
                            }
                            onActivateSettingsTab: win.openSettingsTab()
                            onCloseSettingsTab: win.closeSettingsTab()
                            onSplitVertical: { win.sendBridge({ type: "split_v" }); editor.forceActiveFocus(); }
                            onSplitHorizontal: { win.sendBridge({ type: "split_h" }); editor.forceActiveFocus(); }
                            onSplitClose: { win.sendBridge({ type: "split_close" }); editor.forceActiveFocus(); }
                            onSplitEqual: { win.sendBridge({ type: "split_equal" }); editor.forceActiveFocus(); }
                            onToggleSidebar: {
                                win.sidebarVisible = !win.sidebarVisible;
                                editor.forceActiveFocus();
                            }
                            onOpenQuickOpen: win.openOverlay("quickOpen")
                            onSaveFile: {
                                win.sendBridge({ type: "save_file" });
                                editor.forceActiveFocus();
                            }
                            onOpenTerminal: win.openDrawerTab("terminal")
                            onOpenSettings: win.openSettingsTab()
                        }

                        // Xcode-style jump bar / VS Code breadcrumbs
                        Breadcrumbs {
                            visible: !win.focusMode && !win.settingsTabActive && win.cfg.showBreadcrumbs !== false
                            Layout.fillWidth: true
                            theme: theme
                            workspaceRoot: win.workspaceCwd
                            workspaceName: win.workspaceName
                            activeFilePath: win.ideState.filePath
                            activeFileName: win.ideState.fileName
                            filetype: win.ideState.filetype
                            line: win.ideState.line
                            onNavBack: { win.sendBridge({ type: "nav_back" }); editor.forceActiveFocus(); }
                            onNavForward: { win.sendBridge({ type: "nav_forward" }); editor.forceActiveFocus(); }
                            onOpenQuickOpen: win.openOverlay("quickOpen")
                            onGotoLine: promptOverlay.openInput("gotoLine", "Go to Line", "Line number", String(win.ideState.line || 1), "Jump", {})
                            onRevealPath: p => win.sendBridge({ type: "reveal_in_ryofiles", path: p })
                            onFormatFile: { win.sendBridge({ type: "format_file", path: win.ideState.filePath }); editor.forceActiveFocus(); }
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            EditorCanvas {
                                id: editor
                                anchors.fill: parent
                                visible: !win.settingsTabActive
                                theme: theme
                                fontFamily: win.cfg.fontFamily || theme.monoFont
                                fontSize: win.cfg.fontSize || 14
                                lineHeightScale: win.cfg.lineHeightScale || 1.22
                                letterSpacingAdjust: win.cfg.letterSpacingAdjust || 0
                                autocompleteEnabled: win.cfg.autocompleteEnabled !== false
                                connected: win.connected
                                focus: true

                                onSendCommand: payload => {
                                    if (payload.type === "input" && !win.userDismissedWelcome && win.ideState.fileName === "[No Name]") {
                                        win.userDismissedWelcome = true;
                                    }
                                    win.sendBridge(payload);
                                }
                                onShortcutTriggered: name => {
                                    if (name === "toggleFocus") win.toggleFocusMode();
                                    else if (name === "quickOpen") win.openOverlay("quickOpen");
                                    else if (name === "commandPalette") win.openOverlay("commandPalette");
                                    else if (name === "searchFiles") win.openOverlay("searchFiles");
                                    else if (name === "replaceInFiles") win.openOverlay("replaceInFiles");
                                    else if (name === "toggleProblems") win.openDrawerTab("problems");
                                    else if (name === "toggleTerminal") win.openDrawerTab("terminal");
                                    else if (name === "saveFile") win.sendBridge({ type: "save_file" });
                                    else if (name === "lspDefinition") win.sendBridge({ type: "lsp_definition" });
                                    else if (name === "lspReferences") win.sendBridge({ type: "lsp_references" });
                                    else if (name === "lspHover") win.sendBridge({ type: "lsp_hover" });
                                    else if (name === "lspRename") promptOverlay.openInput("lspRename", "Rename Symbol", "New symbol name", "", "Rename", {});
                                    else if (name === "formatFile") win.sendBridge({ type: "format_file", path: win.ideState.filePath });
                                    else if (name === "vsplit") win.sendBridge({ type: "split_v" });
                                    else if (name === "split") win.sendBridge({ type: "split_h" });
                                    else if (name === "toggleBreakpoint") win.sendBridge({ type: "dap_action", action: "toggle_breakpoint" });
                                    else if (name === "gotoLine") promptOverlay.openInput("gotoLine", "Go to Line", "Line number", String(win.ideState.line || 1), "Jump", {});
                                    else if (name === "navBack") win.sendBridge({ type: "nav_back" });
                                    else if (name === "navForward") win.sendBridge({ type: "nav_forward" });
                                    else if (name === "runProgram") win.sendBridge({ type: "run_file", path: win.ideState.filePath });
                                    else if (name === "toggleSidebar") win.sidebarVisible = !win.sidebarVisible;
                                    else if (name === "newFile") {
                                        win.sidebarVisible = true;
                                        sidebar.startNewFile(win.workspaceCwd);
                                    }
                                    else if (name === "showOutline") {
                                        win.sidebarVisible = true;
                                        sidebar.activeTab = "outline";
                                    }
                                    else if (name === "openAgents") win.openOverlay("agents");
                                    else if (name === "openSnippets") win.openOverlay("snippets");
                                    else if (name === "openKeybinds") win.openOverlay("keybinds");
                                    else if (name === "openTerminal") win.launchTerminal("");
                                    else if (name === "zoomIn") win.saveCfg({ fontSize: Math.min(28, (win.cfg.fontSize || 14) + 1) });
                                    else if (name === "zoomOut") win.saveCfg({ fontSize: Math.max(9, (win.cfg.fontSize || 14) - 1) });
                                    else if (name === "openSettings") win.openOverlay("settings");
                                }
                            }

                            // Clean NeoChud Welcome View replacing Neovim's default intro art
                            // Only visible on an unmodified empty [No Name] buffer in Normal mode
                            WelcomeView {
                                anchors.fill: parent
                                theme: theme
                                workspaceName: win.workspaceName
                                visible: win.connected
                                    && !win.settingsTabActive
                                    && win.cfg.showWelcome !== false
                                    && !win.userDismissedWelcome
                                    && win.ideState.fileName === "[No Name]"
                                    && !win.ideState.modified
                                    && win.ideState.mode === "NORMAL"
                                    && win.ideState.totalLines <= 1
                                onActionSelected: actionId => {
                                    if (actionId === "focusEditor") {
                                        win.userDismissedWelcome = true;
                                        editor.forceActiveFocus();
                                    } else {
                                        win.handleTopBarAction(actionId);
                                    }
                                }
                            }

                            // Dedicated VS Code-style Settings tab inside the editor sheet
                            Settings {
                                id: settingsTab
                                anchors.fill: parent
                                visible: win.settingsTabOpen && win.settingsTabActive
                                theme: theme
                                cfg: win.cfg
                                onSettingChanged: (key, value) => {
                                    var patch = {};
                                    patch[key] = value;
                                    win.saveCfg(patch);
                                }
                                onResetDefaults: {
                                    win.saveCfg(win.defaultCfg);
                                    win.showToast("Settings reset to defaults");
                                }
                                onOpenKeybinds: win.openOverlay("keybinds")
                                onOpenSnippets: win.openOverlay("snippets")
                                onCloseTab: win.closeSettingsTab()
                            }
                        }

                        // Docked Bottom Drawer (Problems / Terminal / Debug / Tests)
                        BottomDrawer {
                            id: bottomDrawer
                            visible: !win.focusMode && win.drawerOpen
                            Layout.fillWidth: true
                            Layout.preferredHeight: 220
                            theme: theme
                            activeTab: win.drawerTab
                            diagnostics: win.diagnosticsList
                            diagCounts: win.diagCountsAll
                            termRunning: win.termRunning
                            termCwd: win.workspaceCwd
                            dapState: win.dapState
                            testsData: win.testsData
                            testsRunning: win.testsRunning
                            onCloseRequested: {
                                win.drawerOpen = false;
                                editor.forceActiveFocus();
                            }
                            onJumpToLocation: (path, line, col) => win.jumpToFileLineCol(path, line, col)
                            onRefreshProblems: win.sendBridge({ type: "get_diagnostics" })
                            onExplainProblem: item => {
                                var prompt = "Explain this error/warning in plain beginner-friendly language and suggest how to fix it:\n"
                                    + (item.severity || "issue").toUpperCase() + " in " + (item.rel || item.name)
                                    + " line " + item.line + ": " + item.message;
                                keybindsOverlay.visible = false;
                                snippetsOverlay.visible = false;
                                devToolsOverlay.visible = false;
                                searchOverlay.visible = false;
                                commandPalette.visible = false;
                                quickOpen.visible = false;
                                diffOverlay.visible = false;
                                lspOverlay.visible = false;
                                templatesOverlay.visible = false;
                                topBar.closeMenus();
                                agentsOverlay.openWithPrompt(prompt);
                            }
                            onTerminalStart: win.sendBridge({ type: "terminal_start" })
                            onTerminalSend: data => win.sendBridge({ type: "terminal_input", data: data })
                            onTerminalStop: win.sendBridge({ type: "terminal_stop" })
                            onDapAction: act => win.sendBridge({ type: "dap_action", action: act })
                            onDapRefresh: win.sendBridge({ type: "dap_status" })
                            onDiscoverTests: win.sendBridge({ type: "discover_tests" })
                            onRunAllTests: {
                                win.testsRunning = true;
                                win.sendBridge({ type: "run_tests" });
                            }
                        }
                    }
                }
            }
        }

        // Bottom live status bar
        StatusBar {
            visible: !win.focusMode && win.cfg.showStatusBar !== false
            Layout.fillWidth: true
            theme: theme
            connected: win.connected
            mode: win.ideState.mode
            fileName: win.ideState.fileName
            modified: win.ideState.modified
            gitBranch: win.ideState.gitBranch
            diagErrors: win.ideState.diagErrors
            diagWarnings: win.ideState.diagWarnings
            diagInfo: win.ideState.diagInfo
            filetype: win.ideState.filetype
            encoding: win.ideState.encoding
            line: win.ideState.line
            col: win.ideState.col
            totalLines: win.ideState.totalLines
            percent: win.ideState.percent
            statusMessage: win.statusToast
            showBeginnerHints: win.cfg.beginnerHints !== false
            drawerOpen: win.drawerOpen
            onDiagnosticsClicked: win.openDrawerTab("problems")
            onTerminalClicked: win.openDrawerTab("terminal")
            onGitClicked: {
                win.sidebarVisible = true;
                sidebar.activeTab = "git";
                win.sendBridge({ type: "git_status" });
            }
        }
    }

    QuickOpen {
        id: quickOpen
        anchors.fill: parent
        visible: false
        theme: theme
        z: 30
        onQueryChanged: q => win.sendBridge({ type: "search_files", query: q })
        onFileSelected: path => {
            win.sendBridge({ type: "open", path: path });
            editor.forceActiveFocus();
        }
        onDismissed: editor.forceActiveFocus()
    }

    // Dismiss open TopBar dropdown menu on outside click
    MouseArea {
        anchors.fill: parent
        anchors.topMargin: topBar.height
        visible: topBar.openMenu.length > 0
        z: 15
        onClicked: topBar.closeMenus()
    }

    KeybindsOverlay {
        id: keybindsOverlay
        anchors.fill: parent
        visible: false
        theme: theme
        z: 30
        onDismissed: editor.forceActiveFocus()
    }

    SnippetsOverlay {
        id: snippetsOverlay
        anchors.fill: parent
        visible: false
        theme: theme
        z: 30
        snippets: win.snippets
        onSaveSnippets: nextList => win.saveSnippets(nextList)
        onInsertSnippet: text => {
            win.sendBridge({ type: "insert_snippet", text: text });
            editor.forceActiveFocus();
        }
        onRunCommandSnippet: command => {
            win.sendBridge({ type: "cmd", command: command });
            editor.forceActiveFocus();
        }
        onRunShellSnippet: command => {
            win.launchTerminal(command);
            editor.forceActiveFocus();
        }
        onDismissed: editor.forceActiveFocus()
    }

    AgentsOverlay {
        id: agentsOverlay
        anchors.fill: parent
        visible: false
        theme: theme
        agents: win.agentsInfo
        workspaceName: win.workspaceName
        activeFileName: win.ideState.fileName
        activeFilePath: win.ideState.filePath
        onRefreshAgents: win.sendBridge({ type: "check_agents" })
        onLaunchAgent: (agentId, action, promptText) => win.launchAgent(agentId, action, promptText)
        onDismissed: editor.forceActiveFocus()
    }

    PromptOverlay {
        id: promptOverlay
        anchors.fill: parent
        visible: false
        theme: theme
        onSubmitted: (tag, value, payload) => {
            if (tag === "saveAs") {
                win.sendBridge({ type: "save_as", path: value });
            } else if (tag === "delete" && payload && payload.path) {
                win.sendBridge({ type: "delete_path", path: payload.path });
            } else if (tag === "gotoLine") {
                var ln = parseInt(value, 10);
                if (!isNaN(ln) && ln >= 1) {
                    win.sendBridge({ type: "goto_line", line: ln });
                }
            } else if (tag === "lspRename") {
                win.sendBridge({ type: "lsp_rename", newName: value });
            } else if (tag === "gitPush") {
                win.sendBridge({ type: "git_push" });
            } else if (tag === "confirmReplace" && payload) {
                win.sendBridge(Object.assign({ type: "replace_in_files" }, payload));
            }
            editor.forceActiveFocus();
        }
        onDismissed: editor.forceActiveFocus()
    }

    SearchOverlay {
        id: searchOverlay
        anchors.fill: parent
        visible: false
        theme: theme
        onQuerySubmitted: opts => win.sendBridge(Object.assign({ type: "search_in_files" }, opts))
        onRequestReplace: opts => {
            var count = (opts.selectedIds || []).length;
            promptOverlay.openConfirm(
                "confirmReplace",
                "Replace Across Files",
                "Replace '" + opts.query + "' with '" + opts.replace + "' in " + count + " selected line(s)?",
                "Replace",
                true,
                opts
            );
        }
        onMatchSelected: (path, line) => win.jumpToFileLineCol(path, line, 1)
        onDismissed: editor.forceActiveFocus()
    }

    DiffOverlay {
        id: diffOverlay
        anchors.fill: parent
        visible: false
        theme: theme
        onOpenSource: p => win.jumpToFileLineCol(p.indexOf("/") === 0 ? p : (win.workspaceCwd + "/" + p), 1, 1)
        onDismissed: editor.forceActiveFocus()
    }

    LspOverlay {
        id: lspOverlay
        anchors.fill: parent
        visible: false
        theme: theme
        onLocationSelected: (path, line, col) => win.jumpToFileLineCol(path, line, col)
        onDismissed: editor.forceActiveFocus()
    }

    TemplatesOverlay {
        id: templatesOverlay
        anchors.fill: parent
        visible: false
        theme: theme
        tools: win.templateTools
        onCreateProject: (tpl, nm) => {
            win.sendBridge({ type: "create_template", template: tpl, name: nm });
            editor.forceActiveFocus();
        }
        onDismissed: editor.forceActiveFocus()
    }

    CommandPalette {
        id: commandPalette
        anchors.fill: parent
        visible: false
        theme: theme
        onCommandSelected: actionId => win.handleTopBarAction(actionId)
        onDismissed: editor.forceActiveFocus()
    }

    DevToolsOverlay {
        id: devToolsOverlay
        anchors.fill: parent
        visible: false
        theme: theme
        projectInfo: win.projectInfo
        workspaceName: win.workspaceName
        activeFileName: win.ideState.fileName
        activeFilePath: win.ideState.filePath
        onRefreshProject: win.sendBridge({ type: "detect_project" })
        onRunActiveFile: {
            win.sendBridge({ type: "run_file", path: win.ideState.filePath });
            editor.forceActiveFocus();
        }
        onRunShellCommand: (shellCmd, _label) => {
            win.launchTerminal(shellCmd);
            editor.forceActiveFocus();
        }
        onFormatActiveFile: {
            win.sendBridge({ type: "format_file", path: win.ideState.filePath });
            editor.forceActiveFocus();
        }
        onOpenUrl: url => win.sendBridge({ type: "open_url", url: url })
        onDismissed: editor.forceActiveFocus()
    }

    Rectangle {
        id: splashOverlay
        anchors.fill: parent
        visible: !win.connected
        z: 50
        color: theme.ground

        Column {
            anchors.centerIn: parent
            spacing: 14

            Text {
                text: "NEOCHUD"
                color: theme.accent
                font.family: theme.uiFont
                font.pixelSize: 32
                font.bold: true
                font.letterSpacing: 4
                anchors.horizontalCenter: parent.horizontalCenter
            }

            Text {
                text: "NEOCHUD  -  Everyone's a chud until a real chud walks in"
                color: theme.fg2
                font.family: theme.uiFont
                font.pixelSize: 13
                horizontalAlignment: Text.AlignHCenter
                width: 420
                wrapMode: Text.Wrap
            }
        }
    }

    // Transient Focus Mode hint pill (fades out after 2.6s so typing space stays pure)
    Rectangle {
        visible: win.focusMode && win.showFocusHint
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.topMargin: 12
        width: fhLbl.implicitWidth + 24
        height: 28
        radius: 14
        color: theme.card
        border.width: 1
        border.color: theme.line
        z: 50

        Text {
            id: fhLbl
            anchors.centerIn: parent
            text: "NeoChud Focus Mode  ·  Ctrl+Shift+Z or F11 to exit"
            color: theme.fg2
            font.family: theme.uiFont
            font.pixelSize: 11
        }
    }
}
