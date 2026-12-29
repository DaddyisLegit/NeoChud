import QtQuick
import QtQuick.Layouts

// Xcode-inspired Developer Tools & Previewer hub:
//   - Run active file (Python, Lua, JS/TS, Go, Rust, Bash, C/C++, QML)
//   - UI Frontend Previewer (Vite, Next.js, Astro, Svelte, React, static HTML)
//   - Vercel App Previewer (`vercel dev`, preview deploy, custom URL opener)
//   - Test runner & code formatter
Rectangle {
    id: root

    required property var theme
    property var projectInfo: ({})
    property string activeFileName: "[No Name]"
    property string activeFilePath: ""
    property string workspaceName: "Workspace"

    signal refreshProject()
    signal runActiveFile()
    signal runShellCommand(string shellCmd, string label)
    signal formatActiveFile()
    signal openUrl(string url)
    signal dismissed()

    color: Qt.rgba(0, 0, 0, 0.50)
    z: 30

    function open() {
        visible = true;
        refreshProject();
        urlInput.forceActiveFocus();
    }

    function close() {
        visible = false;
        dismissed();
    }

    readonly property bool hasPkg: Boolean(projectInfo && projectInfo.hasPackageJson)
    readonly property string framework: (projectInfo && projectInfo.framework) ? projectInfo.framework : ""
    readonly property string devScript: (projectInfo && projectInfo.devScript) ? projectInfo.devScript : ""
    readonly property string pkgMgr: (projectInfo && projectInfo.nodeManager) ? projectInfo.nodeManager : "npm"
    readonly property bool hasStaticHtml: Boolean(projectInfo && projectInfo.hasStaticHtml)
    readonly property string staticEntry: (projectInfo && projectInfo.staticEntry) ? projectInfo.staticEntry : "index.html"
    readonly property bool hasVercel: Boolean(projectInfo && projectInfo.hasVercel)
    readonly property bool vercelCli: Boolean(projectInfo && projectInfo.vercelCli)
    readonly property string testCmd: (projectInfo && projectInfo.testCmd) ? projectInfo.testCmd : ""

    MouseArea {
        anchors.fill: parent
        onClicked: root.close()
    }

    Rectangle {
        width: Math.min(760, parent.width - 64)
        height: mainCol.implicitHeight + 36
        anchors.centerIn: parent
        radius: 14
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
                    text: "Dev Tools & Previewers"
                    color: root.theme.fg
                    font.family: root.theme.uiFont
                    font.pixelSize: 16
                    font.bold: true
                }

                Text {
                    text: root.workspaceName + (root.framework ? ("  ·  " + root.framework) : "")
                    color: root.theme.fg3
                    font.family: root.theme.monoFont
                    font.pixelSize: 11
                }

                Rectangle {
                    width: 26; height: 26; radius: 6
                    color: refHov.containsMouse ? root.theme.hover : "transparent"
                    Text { anchors.centerIn: parent; text: "↻"; color: root.theme.fg2; font.pixelSize: 13 }
                    MouseArea {
                        id: refHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: root.refreshProject()
                    }
                }

                Rectangle {
                    width: 26; height: 26; radius: 6
                    color: xHov.containsMouse ? root.theme.hover : "transparent"
                    Text { anchors.centerIn: parent; text: "×"; color: root.theme.fg2; font.pixelSize: 16 }
                    MouseArea {
                        id: xHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: root.close()
                    }
                }
            }

            // Row 1: Run Program + Format + Tests
            GridLayout {
                Layout.fillWidth: true
                columns: 3
                columnSpacing: 10
                rowSpacing: 10

                // Run active file card
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 96
                    radius: 10
                    color: root.theme.page
                    border.width: 1
                    border.color: root.theme.lineSoft

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 6

                        Text { text: "▶  Run Program"; color: root.theme.fg; font.family: root.theme.uiFont; font.pixelSize: 13; font.bold: true }
                        Text {
                            Layout.fillWidth: true
                            text: root.activeFilePath ? root.activeFileName : "Open a source file first"
                            color: root.theme.fg3; font.family: root.theme.monoFont; font.pixelSize: 10; elide: Text.ElideMiddle
                        }
                        Item { Layout.fillHeight: true }
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 26; radius: 6
                            color: root.activeFilePath ? root.theme.accent : root.theme.field
                            Text {
                                anchors.centerIn: parent; text: "Run (Ctrl+Shift+R)"
                                color: root.activeFilePath ? root.theme.accentInk : root.theme.fg3
                                font.family: root.theme.uiFont; font.pixelSize: 11; font.bold: true
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: root.activeFilePath ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: { if (root.activeFilePath) { root.runActiveFile(); root.close(); } }
                            }
                        }
                    }
                }

                // UI Frontend Previewer card
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 96
                    radius: 10
                    color: root.theme.page
                    border.width: 1
                    border.color: root.theme.lineSoft

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 6

                        Text { text: "◉  Frontend Preview"; color: root.theme.fg; font.family: root.theme.uiFont; font.pixelSize: 13; font.bold: true }
                        Text {
                            Layout.fillWidth: true
                            text: root.hasPkg && root.devScript
                                ? ((root.framework || "Web") + " · " + root.pkgMgr + " run " + root.devScript)
                                : (root.hasStaticHtml ? ("Static · " + root.staticEntry) : "Serves workspace on :5173")
                            color: root.theme.fg3; font.family: root.theme.monoFont; font.pixelSize: 10; elide: Text.ElideRight
                        }
                        Item { Layout.fillHeight: true }
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 26; radius: 6
                            color: feHov.containsMouse ? root.theme.hover : root.theme.field
                            Text {
                                anchors.centerIn: parent; text: "Start & Preview"
                                color: root.theme.fg; font.family: root.theme.uiFont; font.pixelSize: 11; font.weight: Font.Medium
                            }
                            MouseArea {
                                id: feHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.hasPkg && root.devScript) {
                                        root.runShellCommand(root.pkgMgr + " run " + root.devScript, "Frontend dev server");
                                    } else {
                                        root.runShellCommand("python3 -m http.server 5173 & sleep 0.6; xdg-open http://localhost:5173/" + (root.hasStaticHtml ? root.staticEntry : "") + "; wait", "Static preview :5173");
                                    }
                                    root.close();
                                }
                            }
                        }
                    }
                }

                // Tests & Formatter card
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 96
                    radius: 10
                    color: root.theme.page
                    border.width: 1
                    border.color: root.theme.lineSoft

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 6

                        Text { text: "✓  Tests & Format"; color: root.theme.fg; font.family: root.theme.uiFont; font.pixelSize: 13; font.bold: true }
                        Text {
                            Layout.fillWidth: true
                            text: root.testCmd ? ("Detected: " + root.testCmd) : "Format active file or run suite"
                            color: root.theme.fg3; font.family: root.theme.monoFont; font.pixelSize: 10; elide: Text.ElideRight
                        }
                        Item { Layout.fillHeight: true }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Rectangle {
                                Layout.fillWidth: true; Layout.preferredHeight: 26; radius: 6
                                color: tHov.containsMouse ? root.theme.hover : root.theme.field
                                Text { anchors.centerIn: parent; text: "Run Tests"; color: root.theme.fg; font.family: root.theme.uiFont; font.pixelSize: 11 }
                                MouseArea {
                                    id: tHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.runShellCommand(root.testCmd || "echo 'No test script detected; edit or run manually.'", "Test suite");
                                        root.close();
                                    }
                                }
                            }
                            Rectangle {
                                Layout.fillWidth: true; Layout.preferredHeight: 26; radius: 6
                                color: fHov.containsMouse ? root.theme.hover : root.theme.field
                                Text { anchors.centerIn: parent; text: "Format"; color: root.theme.fg; font.family: root.theme.uiFont; font.pixelSize: 11 }
                                MouseArea {
                                    id: fHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { root.formatActiveFile(); root.close(); }
                                }
                            }
                        }
                    }
                }
            }

            // Row 2: Vercel App Previewer + URL launcher
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: vCol.implicitHeight + 24
                radius: 10
                color: root.theme.page
                border.width: 1
                border.color: root.hasVercel ? root.theme.line : root.theme.lineSoft

                ColumnLayout {
                    id: vCol
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text { text: "▲  Vercel App Previewer"; color: root.theme.fg; font.family: root.theme.uiFont; font.pixelSize: 13; font.bold: true }
                        Rectangle {
                            height: 18; width: vbLbl.implicitWidth + 10; radius: 4
                            color: root.vercelCli ? root.theme.accentSoft : root.theme.field
                            Text {
                                id: vbLbl; anchors.centerIn: parent
                                text: root.vercelCli ? (root.hasVercel ? "CONFIGURED" : "CLI READY") : "INSTALL CLI"
                                color: root.vercelCli ? root.theme.accentFg : root.theme.fg3
                                font.family: root.theme.monoFont; font.pixelSize: 9; font.bold: true
                            }
                        }
                        Item { Layout.fillWidth: true }

                        Rectangle {
                            width: vdLbl.implicitWidth + 20; height: 26; radius: 6
                            color: vdHov.containsMouse ? root.theme.hover : root.theme.field
                            Text { id: vdLbl; anchors.centerIn: parent; text: "vercel dev"; color: root.theme.fg; font.family: root.theme.monoFont; font.pixelSize: 11 }
                            MouseArea {
                                id: vdHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.runShellCommand(root.vercelCli ? "vercel dev" : "npx --yes vercel dev", "Vercel dev server");
                                    root.close();
                                }
                            }
                        }

                        Rectangle {
                            width: vpLbl.implicitWidth + 20; height: 26; radius: 6
                            color: root.theme.accent
                            Text { id: vpLbl; anchors.centerIn: parent; text: "Deploy Preview"; color: root.theme.accentInk; font.family: root.theme.uiFont; font.pixelSize: 11; font.bold: true }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.runShellCommand(root.vercelCli ? "vercel" : "npx --yes vercel", "Vercel preview deploy");
                                    root.close();
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 32; radius: 7
                            color: root.theme.card; border.width: 1
                            border.color: urlInput.activeFocus ? root.theme.accent : root.theme.lineSoft

                            TextInput {
                                id: urlInput
                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                color: root.theme.fg; font.family: root.theme.monoFont; font.pixelSize: 12
                                text: "http://localhost:3000"
                                clip: true
                                Keys.onEscapePressed: root.close()
                                Keys.onReturnPressed: {
                                    root.openUrl(urlInput.text.trim());
                                    root.close();
                                }
                            }
                        }

                        Rectangle {
                            width: oLbl.implicitWidth + 22; height: 32; radius: 7
                            color: oHov.containsMouse ? root.theme.hover : root.theme.field
                            Text { id: oLbl; anchors.centerIn: parent; text: "Open Preview URL"; color: root.theme.fg; font.family: root.theme.uiFont; font.pixelSize: 11; font.weight: Font.Medium }
                            MouseArea {
                                id: oHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { root.openUrl(urlInput.text.trim()); root.close(); }
                            }
                        }
                    }
                }
            }
        }
    }
}
