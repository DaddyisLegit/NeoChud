import QtQuick
import QtQuick.Layouts

// Real Neovim ext_linegrid renderer + full keyboard and mouse input forwarder.
// Receives frame objects from backend/nvim_bridge.py and sends nvim_input /
// nvim_input_mouse / nvim_ui_try_resize commands back.
FocusScope {
    id: root

    required property var theme
    property string fontFamily: theme.monoFont
    property int fontSize: 14
    property real lineHeightScale: 1.22
    property real letterSpacingAdjust: 0.0
    property bool connected: false

    property int gridCols: 80
    property int gridRows: 24
    property color defaultBg: theme.page
    property color defaultFg: theme.fg
    property int cursorRow: 0
    property int cursorCol: 0
    property string cursorShape: "block"
    property string modeName: "normal"

    // Row data cache: Array of { bgs: [...], runs: [...] }
    property var rowData: []
    property int frameRevision: 0

    // Autocomplete popup state
    property bool autocompleteEnabled: true
    property var completionItems: []
    property string completionPrefix: ""

    signal sendCommand(var payload)
    signal shortcutTriggered(string name)

    function applyCompletions(data) {
        if (!autocompleteEnabled || !data || !data.active || !Array.isArray(data.items) || data.items.length === 0) {
            completionItems = [];
            completionPrefix = "";
            return;
        }
        completionPrefix = data.prefix || "";
        completionItems = data.items;
    }

    function clearCompletions() {
        completionItems = [];
        completionPrefix = "";
    }

    Timer {
        id: completeTimer
        interval: 75
        repeat: false
        onTriggered: {
            if (root.connected && root.autocompleteEnabled && root.modeName.indexOf("insert") === 0) {
                root.sendCommand({ type: "complete", force: false });
            }
        }
    }

    FontMetrics {
        id: fm
        font.family: root.fontFamily
        font.pixelSize: root.fontSize
    }

    // Measure true monospace advance across a 10-char sample without rounding up
    // (rounding `M` up was adding visible gaps between every letter).
    readonly property real rawCellWidth: fm.advanceWidth("0123456789") / 10.0
    readonly property real cellWidth: Math.max(5.5, rawCellWidth + letterSpacingAdjust)
    readonly property real cellHeight: Math.max(12, Math.ceil(fm.height * lineHeightScale))
    readonly property int desiredCols: Math.max(20, Math.floor((width - 20) / cellWidth))
    readonly property int desiredRows: Math.max(6, Math.floor((height - 14) / cellHeight))

    onDesiredColsChanged: resizeTimer.restart()
    onDesiredRowsChanged: resizeTimer.restart()
    onFontSizeChanged: {
        resizeTimer.restart();
        canvas.requestPaint();
    }
    onFontFamilyChanged: {
        resizeTimer.restart();
        canvas.requestPaint();
    }
    onLineHeightScaleChanged: {
        resizeTimer.restart();
        canvas.requestPaint();
    }
    onLetterSpacingAdjustChanged: {
        resizeTimer.restart();
        canvas.requestPaint();
    }

    Timer {
        id: resizeTimer
        interval: 60
        repeat: false
        onTriggered: {
            if (root.connected) {
                root.sendCommand({
                    type: "resize",
                    cols: root.desiredCols,
                    rows: root.desiredRows
                });
            }
        }
    }

    function forceResize() {
        resizeTimer.restart();
    }

    function applyFrame(frame) {
        if (!frame) return;
        if (frame.defaultBg) defaultBg = frame.defaultBg;
        if (frame.defaultFg) defaultFg = frame.defaultFg;
        if (frame.cursor) {
            cursorRow = frame.cursor.row || 0;
            cursorCol = frame.cursor.col || 0;
            cursorShape = frame.cursor.shape || "block";
        }
        if (frame.mode) modeName = frame.mode;

        var rows = frame.rows || gridRows;
        var cols = frame.cols || gridCols;
        var next = (frame.full || rowData.length !== rows) ? new Array(rows) : rowData.slice();
        if (frame.full || rowData.length !== rows) {
            for (var i = 0; i < rows; i++) {
                next[i] = { bgs: [], runs: [] };
            }
        }

        var dirty = frame.dirtyRows || [];
        for (var j = 0; j < dirty.length; j++) {
            var dr = dirty[j];
            if (dr.r >= 0 && dr.r < rows) {
                next[dr.r] = { bgs: dr.bgs || [], runs: dr.runs || [] };
            }
        }

        gridCols = cols;
        gridRows = rows;
        rowData = next;
        frameRevision = frameRevision + 1;
        canvas.requestPaint();
        if (modeName.indexOf("insert") !== 0 && completionItems.length > 0) {
            clearCompletions();
        }
    }

    function keyToNvim(event) {
        var mods = event.modifiers;
        var ctrl = (mods & Qt.ControlModifier) !== 0;
        var alt = (mods & Qt.AltModifier) !== 0;
        var shift = (mods & Qt.ShiftModifier) !== 0;

        var prefix = "";
        if (ctrl) prefix += "C-";
        if (alt) prefix += "A-";

        var special = {};
        special[Qt.Key_Escape] = "Esc";
        special[Qt.Key_Return] = "CR";
        special[Qt.Key_Enter] = "CR";
        special[Qt.Key_Backspace] = "BS";
        special[Qt.Key_Delete] = "Del";
        special[Qt.Key_Tab] = "Tab";
        special[Qt.Key_Backtab] = "S-Tab";
        special[Qt.Key_Up] = "Up";
        special[Qt.Key_Down] = "Down";
        special[Qt.Key_Left] = "Left";
        special[Qt.Key_Right] = "Right";
        special[Qt.Key_Home] = "Home";
        special[Qt.Key_End] = "End";
        special[Qt.Key_PageUp] = "PageUp";
        special[Qt.Key_PageDown] = "PageDown";
        special[Qt.Key_Insert] = "Insert";
        special[Qt.Key_F1] = "F1";
        special[Qt.Key_F2] = "F2";
        special[Qt.Key_F3] = "F3";
        special[Qt.Key_F4] = "F4";
        special[Qt.Key_F5] = "F5";
        special[Qt.Key_F6] = "F6";
        special[Qt.Key_F7] = "F7";
        special[Qt.Key_F8] = "F8";
        special[Qt.Key_F9] = "F9";
        special[Qt.Key_F10] = "F10";
        special[Qt.Key_F11] = "F11";
        special[Qt.Key_F12] = "F12";

        if (special[event.key] !== undefined) {
            var sp = special[event.key];
            if (sp === "S-Tab") return "<S-Tab>";
            if (shift && sp !== "Tab" && sp !== "Esc" && sp !== "CR" && sp !== "BS") {
                return "<" + prefix + "S-" + sp + ">";
            }
            return "<" + prefix + sp + ">";
        }

        // Ignore pure modifier presses
        if (event.key === Qt.Key_Shift || event.key === Qt.Key_Control ||
            event.key === Qt.Key_Alt || event.key === Qt.Key_Meta ||
            event.key === Qt.Key_AltGr || event.key === Qt.Key_CapsLock ||
            event.key === Qt.Key_Super_L || event.key === Qt.Key_Super_R) {
            return "";
        }

        // Ctrl/Alt + letter or symbol
        if (ctrl || alt) {
            var k = "";
            if (event.key >= Qt.Key_A && event.key <= Qt.Key_Z) {
                k = String.fromCharCode(event.key).toLowerCase();
                if (shift && alt) k = k.toUpperCase();
            } else if (event.key >= Qt.Key_0 && event.key <= Qt.Key_9) {
                k = String.fromCharCode(event.key);
            } else if (event.key === Qt.Key_Space) {
                k = "Space";
            } else if (event.key === Qt.Key_BracketLeft) {
                k = "[";
            } else if (event.key === Qt.Key_BracketRight) {
                k = "]";
            } else if (event.key === Qt.Key_Backslash) {
                k = "\\";
            } else if (event.key === Qt.Key_Slash) {
                k = "/";
            } else if (event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32) {
                k = event.text === "<" ? "lt" : event.text;
            }
            if (k.length > 0)
                return "<" + prefix + k + ">";
            return "";
        }

        var t = event.text || "";
        if (t === "<") return "<lt>";
        if (t === " ") return "<Space>";
        if (t.length > 0) return t;
        return "";
    }

    Rectangle {
        anchors.fill: parent
        color: root.defaultBg

        Canvas {
            id: canvas
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.topMargin: 8
            anchors.bottomMargin: 6
            renderTarget: Canvas.FramebufferObject
            renderStrategy: Canvas.Cooperative

            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()

            onPaint: {
                var ctx = getContext("2d");
                ctx.resetTransform();
                ctx.fillStyle = String(root.defaultBg);
                ctx.fillRect(0, 0, width, height);

                var cw = root.cellWidth;
                var ch = root.cellHeight;
                var data = root.rowData;
                var fontBase = root.fontSize + "px \"" + root.fontFamily + "\", monospace";
                var textYOffset = Math.floor((ch + fm.ascent - fm.descent) / 2);

                ctx.textBaseline = "alphabetic";
                ctx.textAlign = "left";

                for (var r = 0; r < data.length; r++) {
                    var row = data[r];
                    if (!row) continue;
                    var y = r * ch;
                    if (y > height) break;

                    // 1. Background highlights for this row
                    var bgs = row.bgs;
                    if (bgs && bgs.length > 0) {
                        for (var b = 0; b < bgs.length; b++) {
                            var bg = bgs[b];
                            ctx.fillStyle = bg.c;
                            ctx.fillRect(Math.floor(bg.x * cw), Math.floor(y), Math.ceil(bg.w * cw) + 0.5, Math.ceil(ch) + 0.5);
                        }
                    }

                    // 2. Styled text runs — drawn per cell so every glyph locks strictly to its grid column
                    var runs = row.runs;
                    if (runs && runs.length > 0) {
                        for (var i = 0; i < runs.length; i++) {
                            var run = runs[i];
                            var flags = run.f || 0;
                            var style = "";
                            if (flags & 2) style += "italic ";
                            if (flags & 1) style += "bold ";
                            ctx.font = style + fontBase;
                            ctx.fillStyle = run.c;

                            var txt = run.t;
                            var rx = run.x;
                            // Fast path: draw pure printable ASCII runs natively (zero gap/drift in true monospace),
                            // while positioning non-ASCII / box-drawing / Nerd Font icons cell-by-cell.
                            if (/^[\x20-\x7e]+$/.test(txt) && root.letterSpacingAdjust === 0.0) {
                                ctx.fillText(txt, rx * cw, y + textYOffset);
                            } else {
                                var colOffset = 0;
                                for (var ci = 0; ci < txt.length; ci++) {
                                    var chCode = txt.charCodeAt(ci);
                                    var glyph = txt.charAt(ci);
                                    if (chCode >= 0xD800 && chCode <= 0xDBFF && ci + 1 < txt.length) {
                                        glyph += txt.charAt(ci + 1);
                                        ci++;
                                    }
                                    if (glyph !== " ") {
                                        ctx.fillText(glyph, (rx + colOffset) * cw, y + textYOffset);
                                    }
                                    colOffset++;
                                }
                            }

                            if (flags & 4) { // underline / undercurl
                                ctx.fillRect(rx * cw, y + textYOffset + 2, txt.length * cw, 1);
                            }
                            if (flags & 8) { // strikethrough
                                ctx.fillRect(rx * cw, y + Math.round(ch * 0.5), txt.length * cw, 1);
                            }
                        }
                    }
                }

                // 3. Cursor (shape follows live Neovim mode)
                if (root.connected && root.cursorRow >= 0 && root.cursorRow < root.gridRows) {
                    var cx = Math.floor(root.cursorCol * cw);
                    var cy = Math.floor(root.cursorRow * ch);
                    var cColor = String(root.theme.modeColor(root.modeName));
                    if (root.cursorShape === "vertical") {
                        ctx.fillStyle = cColor;
                        ctx.fillRect(cx, cy, 2, Math.ceil(ch));
                    } else if (root.cursorShape === "horizontal") {
                        ctx.fillStyle = cColor;
                        ctx.fillRect(cx, cy + Math.ceil(ch) - 3, Math.ceil(cw), 3);
                    } else {
                        if (root.activeFocus) {
                            ctx.fillStyle = cColor;
                            ctx.globalAlpha = 0.85;
                            ctx.fillRect(cx, cy, Math.ceil(cw), Math.ceil(ch));
                            ctx.globalAlpha = 1.0;
                            // Re-draw character under block cursor in contrasting ink
                            var curRowObj = data[root.cursorRow];
                            var chUnder = "";
                            if (curRowObj && curRowObj.runs) {
                                for (var k = 0; k < curRowObj.runs.length; k++) {
                                    var rr = curRowObj.runs[k];
                                    if (root.cursorCol >= rr.x && root.cursorCol < rr.x + rr.t.length) {
                                        chUnder = rr.t.charAt(root.cursorCol - rr.x);
                                        break;
                                    }
                                }
                            }
                            if (chUnder && chUnder !== " ") {
                                ctx.font = fontBase;
                                ctx.fillStyle = String(root.theme.accentInk);
                                ctx.fillText(chUnder, cx, cy + textYOffset);
                            }
                        } else {
                            ctx.strokeStyle = cColor;
                            ctx.lineWidth = 1;
                            ctx.strokeRect(cx + 0.5, cy + 0.5, Math.ceil(cw) - 1, Math.ceil(ch) - 1);
                        }
                    }
                }
            }
        }

        // Empty state while Neovim boots
        Text {
            anchors.centerIn: parent
            visible: !root.connected
            text: "Starting NeoChud..."
            color: root.theme.fg3
            font.family: root.theme.uiFont
            font.pixelSize: 13
        }

        // VS Code-style floating autocomplete popup anchored beneath the cursor
        AutocompletePopup {
            id: acPopup
            theme: root.theme
            items: root.completionItems
            activePrefix: root.completionPrefix
            anchorX: 10 + Math.floor(root.cursorCol * root.cellWidth)
            anchorY: 8 + Math.floor((root.cursorRow + 1) * root.cellHeight)
            onAccepted: (word, prefix) => {
                root.sendCommand({ type: "accept_completion", word: word, prefix: prefix });
                root.clearCompletions();
                root.forceActiveFocus();
            }
            onDismissed: root.clearCompletions()
        }
    }

    // Mouse forwarding to Neovim
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        hoverEnabled: false

        function gridPos(mx, my) {
            return {
                col: Math.max(0, Math.min(root.gridCols - 1, Math.floor((mx - 10) / root.cellWidth))),
                row: Math.max(0, Math.min(root.gridRows - 1, Math.floor((my - 8) / root.cellHeight)))
            };
        }

        function btnName(b) {
            if (b === Qt.RightButton) return "right";
            if (b === Qt.MiddleButton) return "middle";
            return "left";
        }

        onPressed: function(mouse) {
            root.forceActiveFocus();
            if (!root.connected) return;
            if (mouse.button === Qt.RightButton) {
                var pR = gridPos(mouse.x, mouse.y);
                // Move Neovim cursor to click location before opening LSP menu
                root.sendCommand({ type: "mouse", button: "left", action: "press", row: pR.row, col: pR.col });
                root.sendCommand({ type: "mouse", button: "left", action: "release", row: pR.row, col: pR.col });
                editorCtxMenu.x = Math.min(root.width - editorCtxMenu.width - 6, Math.max(6, mouse.x));
                editorCtxMenu.y = Math.min(root.height - editorCtxMenu.height - 6, Math.max(6, mouse.y));
                editorCtxMenu.visible = true;
                return;
            }
            editorCtxMenu.visible = false;
            var p = gridPos(mouse.x, mouse.y);
            root.sendCommand({
                type: "mouse",
                button: btnName(mouse.button),
                action: "press",
                row: p.row,
                col: p.col
            });
        }

        onPositionChanged: function(mouse) {
            if (!root.connected || !pressed) return;
            var p = gridPos(mouse.x, mouse.y);
            root.sendCommand({
                type: "mouse",
                button: btnName(mouse.buttons & Qt.RightButton ? Qt.RightButton : (mouse.buttons & Qt.MiddleButton ? Qt.MiddleButton : Qt.LeftButton)),
                action: "drag",
                row: p.row,
                col: p.col
            });
        }

        onReleased: function(mouse) {
            if (!root.connected) return;
            var p = gridPos(mouse.x, mouse.y);
            root.sendCommand({
                type: "mouse",
                button: btnName(mouse.button),
                action: "release",
                row: p.row,
                col: p.col
            });
        }

        onWheel: function(wheel) {
            if (!root.connected) return;
            var p = gridPos(wheel.x, wheel.y);
            var action = wheel.angleDelta.y > 0 ? "up" : "down";
            root.sendCommand({
                type: "mouse",
                button: "wheel",
                action: action,
                row: p.row,
                col: p.col
            });
        }
    }

    onActiveFocusChanged: canvas.requestPaint()

    // Dismiss right-click menu on outside click
    MouseArea {
        anchors.fill: parent
        visible: editorCtxMenu.visible
        z: 39
        onClicked: editorCtxMenu.visible = false
    }

    // Editor right-click menu: LSP Navigation, Splits, Format, Reveal
    Rectangle {
        id: editorCtxMenu
        visible: false
        width: 210
        height: ctxCol.implicitHeight + 10
        radius: root.theme.radiusCard
        color: root.theme.card
        border.width: 1
        border.color: root.theme.line
        z: 40

        Column {
            id: ctxCol
            anchors.fill: parent
            anchors.margins: 5
            spacing: 2

            Repeater {
                model: [
                    { id: "lspDefinition", label: "Go to Definition",  key: "F12" },
                    { id: "lspReferences", label: "Find References",   key: "Shift+F12" },
                    { id: "lspHover",      label: "Hover Docs",        key: "K" },
                    { id: "lspRename",     label: "Rename Symbol...",  key: "F2" },
                    { id: "sep1",          sep: true },
                    { id: "formatFile",    label: "Format File",       key: "" },
                    { id: "vsplit",        label: "Split Right",       key: "" },
                    { id: "split",         label: "Split Down",        key: "" },
                    { id: "toggleBreakpoint", label: "Toggle Breakpoint", key: "F9" }
                ]
                delegate: Item {
                    required property var modelData
                    width: ctxCol.width
                    height: modelData.sep ? 7 : 25

                    Rectangle {
                        visible: Boolean(modelData.sep)
                        anchors.centerIn: parent
                        width: parent.width - 8; height: 1; color: root.theme.lineSoft
                    }

                    Rectangle {
                        visible: !modelData.sep
                        anchors.fill: parent
                        radius: root.theme.radiusControl
                        color: cmHov.containsMouse ? root.theme.hover : "transparent"

                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 8; spacing: 8
                            Text {
                                Layout.fillWidth: true; text: modelData.label || ""
                                color: cmHov.containsMouse ? root.theme.fg : root.theme.fg2
                                font.family: root.theme.uiFont; font.pixelSize: 11
                            }
                            Text {
                                visible: Boolean(modelData.key); text: modelData.key || ""
                                color: root.theme.fg3; font.family: root.theme.monoFont; font.pixelSize: 9
                            }
                        }

                        MouseArea {
                            id: cmHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var sid = modelData.id;
                                editorCtxMenu.visible = false;
                                root.shortcutTriggered(sid);
                            }
                        }
                    }
                }
            }
        }
    }

    Keys.onPressed: function(event) {
        var ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
        var shift = (event.modifiers & Qt.ShiftModifier) !== 0;

        // Focus mode toggle (always active, even while typing)
        if ((ctrl && shift && event.key === Qt.Key_Z) || event.key === Qt.Key_F11) {
            shortcutTriggered("toggleFocus");
            event.accepted = true;
            return;
        }

        // Manual autocomplete trigger: Ctrl+Space
        if (ctrl && event.key === Qt.Key_Space && root.connected && root.autocompleteEnabled) {
            root.sendCommand({ type: "complete", force: true });
            event.accepted = true;
            return;
        }

        // Intercept navigation / acceptance while autocomplete popup is open
        if (root.completionItems.length > 0) {
            if (event.key === Qt.Key_Down || (ctrl && event.key === Qt.Key_N)) {
                acPopup.moveSelection(1);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Up || (ctrl && event.key === Qt.Key_P)) {
                acPopup.moveSelection(-1);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Tab || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                acPopup.acceptCurrent();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Escape) {
                root.clearCompletions();
                event.accepted = true;
                return;
            }
        }

        // Wait for Alt+Left / Alt+Right (VS Code Back / Forward navigation)
        var alt = (event.modifiers & Qt.AltModifier) !== 0;
        if (alt && event.key === Qt.Key_Left) {
            shortcutTriggered("navBack");
            event.accepted = true;
            return;
        }
        if (alt && event.key === Qt.Key_Right) {
            shortcutTriggered("navForward");
            event.accepted = true;
            return;
        }
        if (ctrl && !shift && event.key === Qt.Key_G) {
            shortcutTriggered("gotoLine");
            event.accepted = true;
            return;
        }
        if (ctrl && shift && event.key === Qt.Key_F) {
            shortcutTriggered("searchFiles");
            event.accepted = true;
            return;
        }
        if (ctrl && shift && event.key === Qt.Key_P) {
            shortcutTriggered("commandPalette");
            event.accepted = true;
            return;
        }
        if (ctrl && shift && event.key === Qt.Key_R) {
            shortcutTriggered("runProgram");
            event.accepted = true;
            return;
        }
        if (ctrl && shift && event.key === Qt.Key_H) {
            shortcutTriggered("replaceInFiles");
            event.accepted = true;
            return;
        }
        if (ctrl && shift && event.key === Qt.Key_M) {
            shortcutTriggered("toggleProblems");
            event.accepted = true;
            return;
        }
        if (ctrl && event.key === Qt.Key_QuoteLeft) {
            shortcutTriggered("toggleTerminal");
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_F12) {
            shortcutTriggered(shift ? "lspReferences" : "lspDefinition");
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_F2) {
            shortcutTriggered("lspRename");
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_F9) {
            shortcutTriggered("toggleBreakpoint");
            event.accepted = true;
            return;
        }
        if (ctrl && !shift && event.key === Qt.Key_S) {
            shortcutTriggered("saveFile");
            event.accepted = true;
            return;
        }

        // IDE-level shortcuts
        if (ctrl && !shift && event.key === Qt.Key_P) {
            shortcutTriggered("quickOpen");
            event.accepted = true;
            return;
        }
        if (ctrl && !shift && event.key === Qt.Key_B) {
            shortcutTriggered("toggleSidebar");
            event.accepted = true;
            return;
        }
        if (ctrl && !shift && event.key === Qt.Key_N) {
            shortcutTriggered("newFile");
            event.accepted = true;
            return;
        }
        if (ctrl && shift && event.key === Qt.Key_A) {
            shortcutTriggered("openAgents");
            event.accepted = true;
            return;
        }
        if (ctrl && shift && event.key === Qt.Key_O) {
            shortcutTriggered("showOutline");
            event.accepted = true;
            return;
        }
        if (ctrl && shift && event.key === Qt.Key_S) {
            shortcutTriggered("openSnippets");
            event.accepted = true;
            return;
        }
        if (ctrl && shift && event.key === Qt.Key_K) {
            shortcutTriggered("openKeybinds");
            event.accepted = true;
            return;
        }
        if (ctrl && shift && event.key === Qt.Key_T) {
            shortcutTriggered("openTerminal");
            event.accepted = true;
            return;
        }
        if (ctrl && (event.key === Qt.Key_Equal || event.key === Qt.Key_Plus)) {
            shortcutTriggered("zoomIn");
            event.accepted = true;
            return;
        }
        if (ctrl && event.key === Qt.Key_Minus) {
            shortcutTriggered("zoomOut");
            event.accepted = true;
            return;
        }
        if (ctrl && event.key === Qt.Key_Comma) {
            shortcutTriggered("openSettings");
            event.accepted = true;
            return;
        }

        if (!root.connected) {
            event.accepted = true;
            return;
        }

        var seq = keyToNvim(event);
        if (seq.length > 0) {
            root.sendCommand({ type: "input", keys: seq });
            if (root.autocompleteEnabled && root.modeName.indexOf("insert") === 0) {
                if (event.key === Qt.Key_Escape || event.key === Qt.Key_Return || event.key === Qt.Key_Enter || seq === "<Space>") {
                    root.clearCompletions();
                } else {
                    completeTimer.restart();
                }
            } else if (root.completionItems.length > 0) {
                root.clearCompletions();
            }
            event.accepted = true;
        }
    }
}
