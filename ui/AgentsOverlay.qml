import QtQuick
import QtQuick.Layouts

// AI Agents hub for Claude Code and Antigravity.
// Launches each agent directly with safe argv arrays in the active workspace.
Rectangle {
    id: root

    required property var theme
    property var agents: ({})
    property string workspaceName: "Workspace"
    property string activeFileName: ""
    property string activeFilePath: ""
    property string customPrompt: ""

    signal launchAgent(string agentId, string action, string promptText)
    signal refreshAgents()
    signal dismissed()

    color: Qt.rgba(0, 0, 0, 0.50)
    z: 30

    function info(id) {
        return (agents && agents[id]) ? agents[id] : { available: false, path: "", mode: "missing", label: id };
    }

    function openWithPrompt(text) {
        visible = true;
        refreshAgents();
        promptInput.text = text || "";
        customPrompt = text || "";
        promptInput.forceActiveFocus();
    }

    function open() {
        visible = true;
        refreshAgents();
        promptInput.forceActiveFocus();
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
        width: Math.min(720, parent.width - 64)
        height: mainCol.implicitHeight + 36
        anchors.centerIn: parent
        radius: root.theme.radiusPage
        color: root.theme.card
        border.width: 1
        border.color: root.theme.line

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: mainCol
            anchors.fill: parent
            anchors.margins: 18
            spacing: 14

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: "AI Agents"
                    color: root.theme.fg
                    font.family: root.theme.uiFont
                    font.pixelSize: 16
                    font.bold: true
                }

                Text {
                    text: root.workspaceName
                    color: root.theme.fg3
                    font.family: root.theme.monoFont
                    font.pixelSize: 11
                }

                Rectangle {
                    width: 26; height: 26
                    radius: root.theme.radiusControl
                    color: refHov.containsMouse ? root.theme.hover : "transparent"
                    Text { anchors.centerIn: parent; text: "↻"; color: root.theme.fg2; font.pixelSize: 13 }
                    MouseArea {
                        id: refHov
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.refreshAgents()
                    }
                }

                Rectangle {
                    width: 26; height: 26
                    radius: root.theme.radiusControl
                    color: xHov.containsMouse ? root.theme.hover : "transparent"
                    Text { anchors.centerIn: parent; text: "×"; color: root.theme.fg2; font.pixelSize: 16 }
                    MouseArea {
                        id: xHov
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.close()
                    }
                }
            }

            // Two agent cards: Antigravity + Claude Code
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Repeater {
                    model: [
                        {
                            id: "antigravity",
                            name: "Antigravity",
                            desc: "Open this workspace or active file in Antigravity (or agy CLI when available).",
                            primaryBtn: "Open Workspace",
                            secondaryBtn: "Open Active File"
                        },
                        {
                            id: "claude",
                            name: "Claude Code",
                            desc: "Launch Claude Code in this workspace inside Kitty, with optional prompt forwarding.",
                            primaryBtn: "Open Claude Code",
                            secondaryBtn: "Explain Active File"
                        }
                    ]

                    delegate: Rectangle {
                        id: card
                        required property var modelData
                        readonly property var meta: root.info(modelData.id)
                        readonly property bool avail: Boolean(meta.available)

                        Layout.fillWidth: true
                        Layout.preferredHeight: cardCol.implicitHeight + 28
                        radius: root.theme.radiusCard
                        color: root.theme.page
                        border.width: 1
                        border.color: avail ? root.theme.line : root.theme.lineSoft

                        ColumnLayout {
                            id: cardCol
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Rectangle {
                                    width: 9; height: 9
                                    radius: 5
                                    color: card.avail ? root.theme.success : root.theme.fg3
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.name
                                    color: root.theme.fg
                                    font.family: root.theme.uiFont
                                    font.pixelSize: 14
                                    font.bold: true
                                }

                                Rectangle {
                                    height: 18
                                    width: badgeLbl.implicitWidth + 12
                                    radius: 3
                                    color: card.avail ? root.theme.accentSoft : root.theme.field

                                    Text {
                                        id: badgeLbl
                                        anchors.centerIn: parent
                                        text: card.avail ? (card.meta.mode === "cli" ? "CLI" : "APP") : "MISSING"
                                        color: card.avail ? root.theme.accentFg : root.theme.fg3
                                        font.family: root.theme.monoFont
                                        font.pixelSize: 9
                                        font.bold: true
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: modelData.desc
                                color: root.theme.fg2
                                font.family: root.theme.uiFont
                                font.pixelSize: 11
                                wrapMode: Text.Wrap
                            }

                            Text {
                                Layout.fillWidth: true
                                text: card.avail ? card.meta.path : "Not found in PATH"
                                color: root.theme.fg3
                                font.family: root.theme.monoFont
                                font.pixelSize: 10
                                elide: Text.ElideMiddle
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 30
                                    radius: root.theme.radiusControl
                                    color: card.avail ? root.theme.accent : root.theme.field

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.primaryBtn
                                        color: card.avail ? root.theme.accentInk : root.theme.fg3
                                        font.family: root.theme.uiFont
                                        font.pixelSize: 11
                                        font.bold: true
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: card.avail ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: {
                                            if (!card.avail) return;
                                            root.launchAgent(modelData.id, "open", "");
                                            root.close();
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 30
                                    radius: root.theme.radiusControl
                                    color: secHov.containsMouse ? root.theme.hover : root.theme.field
                                    opacity: (card.avail && root.activeFilePath.length > 0) ? 1.0 : 0.45

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.secondaryBtn
                                        color: root.theme.fg
                                        font.family: root.theme.uiFont
                                        font.pixelSize: 11
                                    }
                                    MouseArea {
                                        id: secHov
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: (card.avail && root.activeFilePath.length > 0) ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: {
                                            if (!card.avail || root.activeFilePath.length === 0) return;
                                            root.launchAgent(modelData.id, modelData.id === "claude" ? "explain" : "file", "");
                                            root.close();
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Quick prompts for Claude Code
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "QUICK PROMPT (CLAUDE CODE)"
                    color: root.theme.fg3
                    font.family: root.theme.uiFont
                    font.pixelSize: 10
                    font.bold: true
                    font.letterSpacing: 0.8
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: [
                            { label: "Review git diff",   prompt: "Review the current git diff for bugs and improvements." },
                            { label: "Fix active file",   prompt: "Check the active file for bugs or edge cases and fix them." },
                            { label: "Refactor & clean",  prompt: "Clean up redundant code in the active file without changing behavior." }
                        ]

                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 26
                            radius: root.theme.radiusControl
                            color: qpHov.containsMouse ? root.theme.hover : root.theme.page
                            border.width: 1
                            border.color: root.theme.lineSoft

                            Text {
                                anchors.centerIn: parent
                                text: modelData.label
                                color: root.theme.fg2
                                font.family: root.theme.uiFont
                                font.pixelSize: 11
                            }
                            MouseArea {
                                id: qpHov
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    var prompt = modelData.prompt;
                                    if (root.activeFilePath.length > 0 && modelData.label !== "Review git diff") {
                                        prompt = prompt + " Target file: " + root.activeFilePath;
                                    }
                                    root.launchAgent("claude", "prompt", prompt);
                                    root.close();
                                }
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: root.theme.radiusControl
                        color: root.theme.page
                        border.width: 1
                        border.color: promptInput.activeFocus ? root.theme.accent : root.theme.lineSoft

                        TextInput {
                            id: promptInput
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            color: root.theme.fg
                            font.family: root.theme.uiFont
                            font.pixelSize: 12
                            clip: true
                            onTextChanged: root.customPrompt = text

                            Text {
                                visible: promptInput.text.length === 0
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Ask Claude Code anything about this workspace..."
                                color: root.theme.fg3
                                font.family: root.theme.uiFont
                                font.pixelSize: 12
                            }

                            Keys.onEscapePressed: root.close()
                            Keys.onReturnPressed: {
                                var p = promptInput.text.trim();
                                if (p.length > 0) {
                                    root.launchAgent("claude", "prompt", p);
                                    promptInput.text = "";
                                    root.close();
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: sendLbl.implicitWidth + 24
                        height: 34
                        radius: root.theme.radiusControl
                        color: root.customPrompt.trim().length > 0 ? root.theme.accent : root.theme.field

                        Text {
                            id: sendLbl
                            anchors.centerIn: parent
                            text: "Send"
                            color: root.customPrompt.trim().length > 0 ? root.theme.accentInk : root.theme.fg3
                            font.family: root.theme.uiFont
                            font.pixelSize: 12
                            font.bold: true
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var p = promptInput.text.trim();
                                if (p.length > 0) {
                                    root.launchAgent("claude", "prompt", p);
                                    promptInput.text = "";
                                    root.close();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
