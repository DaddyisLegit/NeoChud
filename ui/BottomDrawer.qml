import QtQuick
import QtQuick.Layouts

// Shared docked bottom drawer hosting Problems, Terminal, Debug (nvim-dap), and Tests.
// Keeping these in one tabbed panel preserves editor space and reuses IdeTheme tokens.
Rectangle {
    id: root

    required property var theme
    property string activeTab: "problems" // "problems" | "terminal" | "debug" | "tests"

    // Problems data
    property var diagnostics: []
    property var diagCounts: ({ errors: 0, warnings: 0, info: 0, hints: 0 })
    property string problemFilter: "all" // "all" | "error" | "warning"

    // Terminal data
    property var termLines: []
    property bool termRunning: false
    property string termCwd: ""

    // Debug (nvim-dap) data
    property var dapState: ({ installed: false, active: false, status: "Idle", installHint: "", breakpoints: [], frames: [], variables: [] })

    // Tests data
    property var testsData: ({ runner: "", tests: [], summary: { pass: 0, fail: 0, skip: 0, total: 0 }, output: "" })
    property bool testsRunning: false

    signal closeRequested()
    signal jumpToLocation(string path, int line, int col)
    signal refreshProblems()
    signal explainProblem(var item)
    signal terminalStart()
    signal terminalSend(string data)
    signal terminalStop()
    signal dapAction(string action)
    signal dapRefresh()
    signal discoverTests()
    signal runAllTests()

    color: theme.page
    clip: true

    readonly property var filteredProblems: {
        if (problemFilter === "all") return diagnostics || [];
        var out = [];
        var list = diagnostics || [];
        for (var i = 0; i < list.length; i++) {
            if (list[i].severity === problemFilter) out.push(list[i]);
        }
        return out;
    }

    function appendTerminalText(chunk) {
        if (!chunk) return;
        var next = termLines.slice();
        var parts = String(chunk).split("\n");
        if (next.length === 0) next.push("");
        next[next.length - 1] = next[next.length - 1] + parts[0];
        for (var i = 1; i < parts.length; i++) {
            next.push(parts[i]);
        }
        if (next.length > 400) next = next.slice(next.length - 400);
        termLines = next;
        termList.positionViewAtEnd();
    }

    function clearTerminal() {
        termLines = [];
    }

    // Parse common error locations like `/path/file.py:42:5` or `src/main.cpp:12`
    function extractErrorLocation(lineText) {
        var m = String(lineText || "").match(/((?:\/|\.\.?\/|[A-Za-z0-9_.-]+\/)[A-Za-z0-9_./-]+\.[A-Za-z0-9]+):(\d+)(?::(\d+))?/);
        if (!m) {
            m = String(lineText || "").match(/([A-Za-z0-9_.-]+\.(?:py|lua|qml|js|mjs|ts|tsx|go|rs|c|cpp|h|hpp|kt|sh)):(\d+)(?::(\d+))?/);
        }
        if (!m) return null;
        return { path: m[1], line: parseInt(m[2], 10) || 1, col: parseInt(m[3] || "1", 10) || 1 };
    }

    function focusTerminalInput() {
        termInput.forceActiveFocus();
    }

    function severityColor(sev) {
        if (sev === "error") return theme.error;
        if (sev === "warning") return theme.tertiary;
        if (sev === "info") return theme.info;
        return theme.fg3;
    }

    function testStatusColor(st) {
        if (st === "pass") return theme.success;
        if (st === "fail") return theme.error;
        if (st === "skip") return theme.tertiary;
        return theme.fg3;
    }

    // Top hairline
    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: theme.line
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 1
        spacing: 0

        // Tab header bar
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            color: root.theme.ground

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: root.theme.lineSoft
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                spacing: 4

                Repeater {
                    model: [
                        { id: "problems", label: "Problems", badge: (root.diagCounts.errors || 0) + (root.diagCounts.warnings || 0) },
                        { id: "terminal", label: "Terminal", badge: 0 },
                        { id: "debug",    label: "Debug",    badge: (root.dapState.breakpoints || []).length },
                        { id: "tests",    label: "Tests",    badge: (root.testsData.summary && root.testsData.summary.fail) ? root.testsData.summary.fail : 0 }
                    ]

                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool sel: root.activeTab === modelData.id
                        Layout.preferredWidth: tabRow.implicitWidth + 16
                        Layout.preferredHeight: 22
                        radius: root.theme.radiusControl
                        color: sel ? root.theme.card : (tHov.containsMouse ? root.theme.hover : "transparent")
                        border.width: sel ? 1 : 0
                        border.color: root.theme.lineSoft

                        Row {
                            id: tabRow
                            anchors.centerIn: parent
                            spacing: 5

                            Text {
                                text: modelData.label
                                color: sel ? root.theme.fg : root.theme.fg3
                                font.family: root.theme.uiFont
                                font.pixelSize: 11
                                font.weight: sel ? Font.Medium : Font.Normal
                            }

                            Rectangle {
                                visible: modelData.badge > 0
                                width: bTxt.implicitWidth + 8
                                height: 14
                                radius: 7
                                color: (modelData.id === "problems" && (root.diagCounts.errors || 0) > 0) || modelData.id === "tests"
                                    ? root.theme.errorSoft
                                    : root.theme.field

                                Text {
                                    id: bTxt
                                    anchors.centerIn: parent
                                    text: modelData.badge
                                    color: (modelData.id === "problems" && (root.diagCounts.errors || 0) > 0) || modelData.id === "tests"
                                        ? root.theme.error
                                        : root.theme.fg2
                                    font.family: root.theme.monoFont
                                    font.pixelSize: 9
                                    font.bold: true
                                }
                            }
                        }

                        MouseArea {
                            id: tHov
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.activeTab = modelData.id;
                                if (modelData.id === "problems") root.refreshProblems();
                                else if (modelData.id === "terminal") {
                                    if (!root.termRunning) root.terminalStart();
                                    termInput.forceActiveFocus();
                                } else if (modelData.id === "debug") root.dapRefresh();
                                else if (modelData.id === "tests") root.discoverTests();
                            }
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                // Contextual action buttons per active tab
                Row {
                    spacing: 4
                    visible: root.activeTab === "problems"

                    Repeater {
                        model: [
                            { id: "all",     label: "All" },
                            { id: "error",   label: "Errors" },
                            { id: "warning", label: "Warnings" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool sel: root.problemFilter === modelData.id
                            width: pfLbl.implicitWidth + 12; height: 20; radius: 4
                            color: sel ? root.theme.accentSoft : "transparent"
                            Text {
                                id: pfLbl; anchors.centerIn: parent; text: modelData.label
                                color: sel ? root.theme.accentFg : root.theme.fg3
                                font.family: root.theme.uiFont; font.pixelSize: 10
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: root.problemFilter = modelData.id
                            }
                        }
                    }
                }

                Row {
                    spacing: 4
                    visible: root.activeTab === "terminal"

                    Rectangle {
                        width: 44; height: 20; radius: 4; color: root.theme.field
                        Text { anchors.centerIn: parent; text: "Ctrl+C"; color: root.theme.fg2; font.family: root.theme.monoFont; font.pixelSize: 9 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.terminalSend("\x03") }
                    }
                    Rectangle {
                        width: 42; height: 20; radius: 4; color: root.theme.field
                        Text { anchors.centerIn: parent; text: "Clear"; color: root.theme.fg2; font.family: root.theme.uiFont; font.pixelSize: 10 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.clearTerminal() }
                    }
                    Rectangle {
                        width: 52; height: 20; radius: 4; color: root.theme.field
                        Text { anchors.centerIn: parent; text: root.termRunning ? "Restart" : "Start"; color: root.theme.fg2; font.family: root.theme.uiFont; font.pixelSize: 10 }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.termRunning) root.terminalStop();
                                root.terminalStart();
                            }
                        }
                    }
                }

                Row {
                    spacing: 4
                    visible: root.activeTab === "tests"

                    Rectangle {
                        width: rtLbl.implicitWidth + 16; height: 20; radius: 4
                        color: root.testsRunning ? root.theme.field : root.theme.accent
                        Text {
                            id: rtLbl; anchors.centerIn: parent
                            text: root.testsRunning ? "Running..." : "▶ Run All"
                            color: root.testsRunning ? root.theme.fg3 : root.theme.accentInk
                            font.family: root.theme.uiFont; font.pixelSize: 10; font.bold: true
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: if (!root.testsRunning) root.runAllTests()
                        }
                    }
                }

                // Close drawer button
                Rectangle {
                    width: 22; height: 22; radius: 4
                    color: closeHov.containsMouse ? root.theme.hover : "transparent"
                    Text { anchors.centerIn: parent; text: "×"; color: root.theme.fg2; font.pixelSize: 14 }
                    MouseArea {
                        id: closeHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: root.closeRequested()
                    }
                }
            }
        }

        // TAB 1: PROBLEMS
        Item {
            visible: root.activeTab === "problems"
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                anchors.fill: parent
                anchors.margins: 6
                clip: true
                spacing: 2
                model: root.filteredProblems

                delegate: Rectangle {
                    required property var modelData
                    width: ListView.view.width
                    height: 28
                    radius: root.theme.radiusControl
                    color: pHov.containsMouse ? root.theme.hover : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8

                        Text {
                            text: modelData.severity === "error" ? "●" : (modelData.severity === "warning" ? "▲" : "ℹ")
                            color: root.severityColor(modelData.severity)
                            font.pixelSize: 10
                            Layout.preferredWidth: 12
                        }
                        Text {
                            Layout.fillWidth: true
                            text: modelData.message
                            color: root.theme.fg
                            font.family: root.theme.uiFont
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                        Text {
                            visible: Boolean(modelData.source)
                            text: modelData.source
                            color: root.theme.fg3
                            font.family: root.theme.monoFont
                            font.pixelSize: 10
                        }
                        Text {
                            text: modelData.rel + ":" + modelData.line + ":" + modelData.col
                            color: root.theme.accent
                            font.family: root.theme.monoFont
                            font.pixelSize: 10
                        }
                        Rectangle {
                            width: aiLbl.implicitWidth + 12; height: 18; radius: 4
                            color: aiHov.containsMouse ? root.theme.accentSoft : root.theme.field
                            Text {
                                id: aiLbl; anchors.centerIn: parent; text: "Explain"
                                color: aiHov.containsMouse ? root.theme.accentFg : root.theme.fg2
                                font.family: root.theme.uiFont; font.pixelSize: 9
                            }
                            MouseArea {
                                id: aiHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) { m.accepted = true; root.explainProblem(modelData); }
                            }
                        }
                    }

                    MouseArea {
                        id: pHov
                        anchors.fill: parent
                        anchors.rightMargin: 60
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (modelData.path) root.jumpToLocation(modelData.path, modelData.line, modelData.col);
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: root.filteredProblems.length === 0
                text: "No problems detected across open buffers."
                color: root.theme.fg3
                font.family: root.theme.uiFont
                font.pixelSize: 12
            }
        }

        // TAB 2: DOCKED TERMINAL (stdlib PTY with clickable error paths)
        ColumnLayout {
            visible: root.activeTab === "terminal"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            ListView {
                id: termList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                leftMargin: 10
                rightMargin: 10
                topMargin: 6
                bottomMargin: 4
                model: root.termLines

                delegate: Item {
                    required property string modelData
                    readonly property var errLoc: root.extractErrorLocation(modelData)
                    width: ListView.view.width - 20
                    height: Math.max(16, tLine.implicitHeight)

                    Text {
                        id: tLine
                        width: parent.width
                        text: modelData
                        color: errLoc ? root.theme.accent : root.theme.fg2
                        font.family: root.theme.monoFont
                        font.pixelSize: 11
                        wrapMode: Text.WrapAnywhere
                        font.underline: errLoc !== null && errMouse.containsMouse
                    }

                    MouseArea {
                        id: errMouse
                        anchors.fill: parent
                        visible: errLoc !== null
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (errLoc) root.jumpToLocation(errLoc.path, errLoc.line, errLoc.col);
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                color: root.theme.card

                Rectangle {
                    anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                    height: 1; color: root.theme.lineSoft
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 6

                    Text {
                        text: "❯"
                        color: root.termRunning ? root.theme.accent : root.theme.fg3
                        font.family: root.theme.monoFont
                        font.pixelSize: 12
                    }

                    TextInput {
                        id: termInput
                        Layout.fillWidth: true
                        color: root.theme.fg
                        font.family: root.theme.monoFont
                        font.pixelSize: 12
                        clip: true

                        Text {
                            visible: termInput.text.length === 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.termRunning ? "Type shell command and press Enter (click file:line errors to jump)..." : "Click Start to open docked shell..."
                            color: root.theme.fg3
                            font.family: root.theme.uiFont
                            font.pixelSize: 11
                        }

                        Keys.onReturnPressed: {
                            var cmd = termInput.text;
                            termInput.text = "";
                            root.terminalSend(cmd + "\n");
                        }
                        Keys.onPressed: function(event) {
                            if ((event.modifiers & Qt.ControlModifier) !== 0 && event.key === Qt.Key_C && termInput.selectedText.length === 0) {
                                root.terminalSend("\x03");
                                event.accepted = true;
                            }
                        }
                    }
                }
            }
        }

        // TAB 3: DEBUGGER (nvim-dap optional integration)
        ColumnLayout {
            visible: root.activeTab === "debug"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 10
                Layout.rightMargin: 10
                Layout.topMargin: 6
                spacing: 6

                Repeater {
                    model: [
                        { id: "toggle_breakpoint", label: "● Breakpoint" },
                        { id: "continue",          label: "▶ Continue" },
                        { id: "step_over",         label: "↷ Over" },
                        { id: "step_into",         label: "↓ Into" },
                        { id: "step_out",          label: "↑ Out" },
                        { id: "stop",              label: "■ Stop" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        width: dLbl.implicitWidth + 14; height: 24; radius: 5
                        color: root.dapState.installed ? (dHov.containsMouse ? root.theme.hover : root.theme.field) : root.theme.card
                        opacity: root.dapState.installed ? 1.0 : 0.55
                        Text {
                            id: dLbl; anchors.centerIn: parent; text: modelData.label
                            color: root.theme.fg; font.family: root.theme.uiFont; font.pixelSize: 10
                        }
                        MouseArea {
                            id: dHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: root.dapAction(modelData.id)
                        }
                    }
                }

                Item { Layout.fillWidth: true }
                Text {
                    text: root.dapState.status || "Idle"
                    color: root.dapState.active ? root.theme.success : root.theme.fg3
                    font.family: root.theme.monoFont; font.pixelSize: 10
                }
            }

            // Missing nvim-dap graceful hint
            Text {
                visible: !root.dapState.installed
                Layout.fillWidth: true
                Layout.leftMargin: 12
                Layout.rightMargin: 12
                text: (root.dapState.installHint || "Install mfussenegger/nvim-dap to enable breakpoints, stepping, and variable inspection.")
                color: root.theme.fg2
                font.family: root.theme.uiFont
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }

            RowLayout {
                visible: Boolean(root.dapState.installed)
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: 10
                Layout.rightMargin: 10
                Layout.bottomMargin: 6
                spacing: 10

                // Breakpoints column
                ColumnLayout {
                    Layout.preferredWidth: 220
                    Layout.fillHeight: true
                    spacing: 4
                    Text { text: "BREAKPOINTS"; color: root.theme.fg3; font.family: root.theme.uiFont; font.pixelSize: 9; font.bold: true }
                    ListView {
                        Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: 2
                        model: root.dapState.breakpoints || []
                        delegate: Rectangle {
                            required property var modelData
                            width: ListView.view.width; height: 22; radius: 4; color: root.theme.card
                            Text {
                                anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.leftMargin: 8
                                text: modelData.name + ":" + modelData.line
                                color: root.theme.fg2; font.family: root.theme.monoFont; font.pixelSize: 10
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: if (modelData.path) root.jumpToLocation(modelData.path, modelData.line, 1)
                            }
                        }
                    }
                }

                // Variables column
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 4
                    Text { text: "VARIABLES"; color: root.theme.fg3; font.family: root.theme.uiFont; font.pixelSize: 9; font.bold: true }
                    ListView {
                        Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: 2
                        model: root.dapState.variables || []
                        delegate: RowLayout {
                            required property var modelData
                            width: ListView.view.width; height: 20; spacing: 8
                            Text { text: modelData.name; color: root.theme.accent; font.family: root.theme.monoFont; font.pixelSize: 10 }
                            Text { Layout.fillWidth: true; text: modelData.value; color: root.theme.fg2; font.family: root.theme.monoFont; font.pixelSize: 10; elide: Text.ElideRight }
                        }
                    }
                }
            }

            Item { visible: !root.dapState.installed; Layout.fillHeight: true }
        }

        // TAB 4: TEST EXPLORER
        ColumnLayout {
            visible: root.activeTab === "tests"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 10
                Layout.rightMargin: 10
                Layout.topMargin: 6
                spacing: 10

                Text {
                    text: root.testsData.runner ? ("Runner: " + root.testsData.runner) : "No tests detected"
                    color: root.theme.fg2; font.family: root.theme.monoFont; font.pixelSize: 10
                }
                Text {
                    visible: Boolean(root.testsData.summary && root.testsData.summary.total > 0)
                    text: "Pass: " + (root.testsData.summary ? (root.testsData.summary.pass || 0) : 0)
                        + "  Fail: " + (root.testsData.summary ? (root.testsData.summary.fail || 0) : 0)
                        + "  Skip: " + (root.testsData.summary ? (root.testsData.summary.skip || 0) : 0)
                    color: (root.testsData.summary && root.testsData.summary.fail > 0) ? root.theme.error : root.theme.success
                    font.family: root.theme.monoFont; font.pixelSize: 10; font.bold: true
                }
                Item { Layout.fillWidth: true }
            }

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                leftMargin: 8
                rightMargin: 8
                bottomMargin: 6
                spacing: 2
                model: root.testsData.tests || []

                delegate: Rectangle {
                    required property var modelData
                    width: ListView.view.width - 16
                    height: 24
                    radius: 4
                    color: teHov.containsMouse ? root.theme.hover : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8

                        Text {
                            text: modelData.status === "pass" ? "✓" : (modelData.status === "fail" ? "✗" : (modelData.status === "skip" ? "○" : "·"))
                            color: root.testStatusColor(modelData.status)
                            font.family: root.theme.monoFont
                            font.pixelSize: 11
                            font.bold: true
                            Layout.preferredWidth: 14
                        }
                        Text {
                            Layout.fillWidth: true
                            text: modelData.name
                            color: root.theme.fg
                            font.family: root.theme.monoFont
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                        Text {
                            text: modelData.file + ":" + modelData.line
                            color: root.theme.fg3
                            font.family: root.theme.monoFont
                            font.pixelSize: 10
                        }
                    }

                    MouseArea {
                        id: teHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: if (modelData.path) root.jumpToLocation(modelData.path, modelData.line, 1)
                    }
                }
            }
        }
    }
}
