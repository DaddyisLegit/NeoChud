import QtQuick
import QtQuick.Layouts

// Clean Xcode-inspired NeoChud start view shown only over an empty unmodified
// [No Name] buffer in Normal mode, replacing Neovim's default intro screen.
// Disappears automatically the instant the user starts editing or opens a file.
Rectangle {
    id: root

    required property var theme
    property string workspaceName: "Workspace"

    signal actionSelected(string actionId)

    color: theme.page

    // Forward click directly to Neovim editor canvas if user clicks outside cards
    MouseArea {
        anchors.fill: parent
        onClicked: root.actionSelected("focusEditor")
    }

    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(620, parent.width - 64)
        spacing: 26

        // Hero mark + tagline
        ColumnLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 12

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                width: 64
                height: 64
                radius: 16
                color: root.theme.card
                border.width: 1
                border.color: root.theme.line

                Text {
                    anchors.centerIn: parent
                    text: "N"
                    color: root.theme.accent
                    font.family: root.theme.monoFont
                    font.pixelSize: 34
                    font.bold: true
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "NEOCHUD"
                color: root.theme.fg
                font.family: root.theme.uiFont
                font.pixelSize: 28
                font.bold: true
                font.letterSpacing: 3.5
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                text: "NEOCHUD  -  Everyone's a chud until a real chud walks in"
                color: root.theme.fg2
                font.family: root.theme.uiFont
                font.pixelSize: 13
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
            }
        }

        // Xcode-inspired quick action grid
        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 10
            rowSpacing: 10

            Repeater {
                model: [
                    { id: "newFile",        title: "New File",            sub: "Create a file in " + root.workspaceName, key: "Ctrl+N" },
                    { id: "quickOpen",      title: "Open File",           sub: "Fuzzy jump across the workspace",        key: "Ctrl+P" },
                    { id: "searchFiles",    title: "Find in Files",       sub: "Search text across all project files",   key: "Ctrl+Shift+F" },
                    { id: "devTools",       title: "Dev Tools & Preview", sub: "Run code, frontend & Vercel previews",   key: "Ctrl+Shift+R" },
                    { id: "agents",         title: "AI Agents",           sub: "Open Antigravity or Claude Code",        key: "Ctrl+Shift+A" },
                    { id: "commandPalette", title: "Command Palette",     sub: "Browse every NeoChud action",            key: "Ctrl+Shift+P" }
                ]

                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 62
                    radius: 10
                    color: cardMouse.containsMouse ? root.theme.hover : root.theme.card
                    border.width: 1
                    border.color: cardMouse.containsMouse ? root.theme.line : root.theme.lineSoft

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 12
                        spacing: 10

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                text: modelData.title
                                color: root.theme.fg
                                font.family: root.theme.uiFont
                                font.pixelSize: 13
                                font.weight: Font.Medium
                            }

                            Text {
                                text: modelData.sub
                                color: root.theme.fg3
                                font.family: root.theme.uiFont
                                font.pixelSize: 11
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        Rectangle {
                            width: kText.implicitWidth + 10
                            height: 20
                            radius: 5
                            color: root.theme.field

                            Text {
                                id: kText
                                anchors.centerIn: parent
                                text: modelData.key
                                color: root.theme.fg2
                                font.family: root.theme.monoFont
                                font.pixelSize: 9
                            }
                        }
                    }

                    MouseArea {
                        id: cardMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.actionSelected(modelData.id)
                    }
                }
            }
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: "Press i to start editing directly  ·  Ctrl+Shift+Z for Focus Mode"
            color: root.theme.fg3
            font.family: root.theme.uiFont
            font.pixelSize: 11
        }
    }
}
