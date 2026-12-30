import QtQuick
import QtQuick.Layouts

// Beginner project template wizard for Python, C++, and Kotlin.
Rectangle {
    id: root

    required property var theme
    property var tools: ({ python: true, cpp: false, kotlin: false })
    property string selectedTemplate: "python"

    signal createProject(string templateId, string projectName)
    signal dismissed()

    color: Qt.rgba(0, 0, 0, 0.48)
    z: 35

    function open() {
        visible = true;
        nameInput.text = "";
        nameInput.forceActiveFocus();
    }

    function close() {
        visible = false;
        dismissed();
    }

    Keys.onEscapePressed: root.close()

    MouseArea { anchors.fill: parent; onClicked: root.close() }

    Rectangle {
        width: Math.min(540, parent.width - 64)
        height: col.implicitHeight + 36
        anchors.centerIn: parent
        radius: root.theme.radiusPage
        color: root.theme.card
        border.width: 1
        border.color: root.theme.line

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: col
            anchors.fill: parent
            anchors.margins: 18
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: "New Project from Template"
                    color: root.theme.fg
                    font.family: root.theme.uiFont
                    font.pixelSize: 16
                    font.bold: true
                }
                Rectangle {
                    width: 24; height: 24; radius: 5; color: xHov.containsMouse ? root.theme.hover : "transparent"
                    Text { anchors.centerIn: parent; text: "×"; color: root.theme.fg2; font.pixelSize: 16 }
                    MouseArea { id: xHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.close() }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Repeater {
                    model: [
                        { id: "python", title: "Python", desc: "src/main.py + unittest", available: Boolean(root.tools.python) },
                        { id: "cpp",    title: "C++",    desc: "C++20 + Makefile",       available: Boolean(root.tools.cpp) },
                        { id: "kotlin", title: "Kotlin", desc: "src/Main.kt starter",    available: Boolean(root.tools.kotlin) }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool sel: root.selectedTemplate === modelData.id
                        Layout.fillWidth: true
                        Layout.preferredHeight: 68
                        radius: root.theme.radiusCard
                        color: sel ? root.theme.accentSoft : root.theme.page
                        border.width: 1
                        border.color: sel ? root.theme.accent : root.theme.lineSoft

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 2
                            Text {
                                text: modelData.title
                                color: sel ? root.theme.accentFg : root.theme.fg
                                font.family: root.theme.uiFont
                                font.pixelSize: 13
                                font.bold: true
                            }
                            Text {
                                text: modelData.desc
                                color: sel ? root.theme.accentFg : root.theme.fg3
                                font.family: root.theme.uiFont
                                font.pixelSize: 10
                            }
                            Text {
                                text: modelData.available ? "Toolchain ready" : "Compiler missing"
                                color: modelData.available ? root.theme.success : root.theme.tertiary
                                font.family: root.theme.monoFont
                                font.pixelSize: 9
                            }
                        }

                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectedTemplate = modelData.id
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                radius: root.theme.radiusControl
                color: root.theme.page
                border.width: 1
                border.color: nameInput.activeFocus ? root.theme.accent : root.theme.lineSoft

                TextInput {
                    id: nameInput
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    color: root.theme.fg
                    font.family: root.theme.monoFont
                    font.pixelSize: 12
                    clip: true

                    Text {
                        visible: nameInput.text.length === 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Project folder name (e.g. my_app)"
                        color: root.theme.fg3
                        font.family: root.theme.monoFont
                        font.pixelSize: 12
                    }

                    Keys.onReturnPressed: {
                        var nm = nameInput.text.trim();
                        if (nm.length > 0) {
                            root.createProject(root.selectedTemplate, nm);
                            root.close();
                        }
                    }
                    Keys.onEscapePressed: root.close()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                Rectangle {
                    width: crLbl.implicitWidth + 28; height: 30; radius: root.theme.radiusControl
                    color: nameInput.text.trim().length > 0 ? root.theme.accent : root.theme.field
                    Text {
                        id: crLbl; anchors.centerIn: parent; text: "Create Project"
                        color: nameInput.text.trim().length > 0 ? root.theme.accentInk : root.theme.fg3
                        font.family: root.theme.uiFont; font.pixelSize: 12; font.bold: true
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var nm = nameInput.text.trim();
                            if (nm.length > 0) {
                                root.createProject(root.selectedTemplate, nm);
                                root.close();
                            }
                        }
                    }
                }
            }
        }
    }
}
