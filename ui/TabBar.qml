import QtQuick
import QtQuick.Layouts

// Buffer tab strip + quick IDE action buttons.
Rectangle {
    id: root

    required property var theme
    property var buffers: []
    property bool sidebarVisible: true
    property bool settingsTabOpen: false
    property bool settingsTabActive: false
    property int windowCount: 1

    signal activateBuffer(int id)
    signal closeBuffer(int id)
    signal activateSettingsTab()
    signal closeSettingsTab()
    signal toggleSidebar()
    signal openQuickOpen()
    signal saveFile()
    signal openTerminal()
    signal openSettings()
    signal splitVertical()
    signal splitHorizontal()
    signal splitClose()
    signal splitEqual()

    implicitHeight: 36
    color: theme.page

    // Bottom hairline separating tabs from the Neovim grid
    Rectangle {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: theme.lineSoft
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 6
        anchors.rightMargin: 8
        spacing: 2

        // Sidebar toggle
        Rectangle {
            Layout.preferredWidth: 28
            Layout.preferredHeight: 26
            radius: root.theme.radiusControl
            color: sbHover.containsMouse ? root.theme.hover : "transparent"

            Text {
                anchors.centerIn: parent
                text: root.sidebarVisible ? "◧" : "◫"
                color: sbHover.containsMouse ? root.theme.fg : root.theme.fg2
                font.pixelSize: 13
            }

            MouseArea {
                id: sbHover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleSidebar()
            }
        }

        // Scrollable buffer tabs
        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: tabRow.implicitWidth
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Row {
                id: tabRow
                height: parent.height
                spacing: 2

                Repeater {
                    model: root.buffers

                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isActive: !root.settingsTabActive && Boolean(modelData.active)
                        width: Math.max(96, Math.min(200, tabContent.implicitWidth + 24))
                        height: tabRow.height - 5
                        anchors.verticalCenter: parent.verticalCenter
                        radius: root.theme.radiusControl
                        color: isActive
                            ? root.theme.card
                            : (tabMouse.containsMouse ? root.theme.hover : "transparent")
                        border.width: isActive ? 1 : 0
                        border.color: root.theme.lineSoft

                        // Top accent indicator on active tab
                        Rectangle {
                            visible: parent.isActive
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            height: 2
                            radius: 1
                            color: root.theme.accent
                        }

                        RowLayout {
                            id: tabContent
                            anchors.centerIn: parent
                            spacing: 6
                            width: Math.min(implicitWidth, parent.width - 14)

                            Text {
                                Layout.fillWidth: true
                                text: modelData.name || "[No Name]"
                                color: isActive ? root.theme.fg : root.theme.fg2
                                font.family: root.theme.uiFont
                                font.pixelSize: 12
                                font.weight: isActive ? Font.Medium : Font.Normal
                                elide: Text.ElideMiddle
                            }

                            // Modified dot or close glyph
                            Rectangle {
                                Layout.preferredWidth: 16
                                Layout.preferredHeight: 16
                                radius: 3
                                color: closeMouse.containsMouse ? root.theme.field : "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: (modelData.modified && !closeMouse.containsMouse) ? "●" : "×"
                                    color: (modelData.modified && !closeMouse.containsMouse)
                                        ? root.theme.tertiary
                                        : root.theme.fg3
                                    font.pixelSize: (modelData.modified && !closeMouse.containsMouse) ? 9 : 13
                                }

                                MouseArea {
                                    id: closeMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(mouse) {
                                        mouse.accepted = true;
                                        root.closeBuffer(modelData.id);
                                    }
                                }
                            }
                        }

                        MouseArea {
                            id: tabMouse
                            anchors.fill: parent
                            anchors.rightMargin: 24
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.activateBuffer(modelData.id)
                        }
                    }
                }

                // Dedicated VS Code-style Settings tab
                Rectangle {
                    visible: root.settingsTabOpen
                    width: 118
                    height: tabRow.height - 5
                    anchors.verticalCenter: parent.verticalCenter
                    radius: root.theme.radiusControl
                    color: root.settingsTabActive
                        ? root.theme.card
                        : (stMouse.containsMouse ? root.theme.hover : "transparent")
                    border.width: root.settingsTabActive ? 1 : 0
                    border.color: root.theme.lineSoft

                    Rectangle {
                        visible: root.settingsTabActive
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        height: 2
                        radius: 1
                        color: root.theme.accent
                    }

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 6
                        width: parent.width - 14

                        Text {
                            Layout.fillWidth: true
                            text: "⚙ Settings"
                            color: root.settingsTabActive ? root.theme.fg : root.theme.fg2
                            font.family: root.theme.uiFont
                            font.pixelSize: 12
                            font.weight: root.settingsTabActive ? Font.Medium : Font.Normal
                        }

                        Rectangle {
                            Layout.preferredWidth: 16
                            Layout.preferredHeight: 16
                            radius: 3
                            color: stCloseMouse.containsMouse ? root.theme.field : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "×"
                                color: root.theme.fg3
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: stCloseMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) {
                                    m.accepted = true;
                                    root.closeSettingsTab();
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: stMouse
                        anchors.fill: parent
                        anchors.rightMargin: 22
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.activateSettingsTab()
                    }
                }
            }
        }

        // Right-hand split & quick action buttons
        Row {
            spacing: 2

            Repeater {
                model: [
                    { label: "◫",    hint: "Split Right", id: "vsplit" },
                    { label: "⬓",    hint: "Split Down",  id: "hsplit" },
                    { label: "=",    hint: "Equalize",    id: "eq",   vis: root.windowCount > 1 },
                    { label: "×S",   hint: "Close Split", id: "cs",   vis: root.windowCount > 1 },
                    { label: "Find", hint: "Ctrl+P",      id: "find" },
                    { label: "Save", hint: "Ctrl+S",      id: "save" },
                    { label: "Term", hint: "Ctrl+`",      id: "term" },
                    { label: "Prefs", hint: "Ctrl+,",     id: "prefs" }
                ]

                delegate: Rectangle {
                    required property var modelData
                    visible: modelData.vis === undefined ? true : Boolean(modelData.vis)
                    width: btnText.implicitWidth + 12
                    height: 24
                    radius: root.theme.radiusControl
                    color: actMouse.containsMouse ? root.theme.hover : "transparent"

                    Text {
                        id: btnText
                        anchors.centerIn: parent
                        text: modelData.label
                        color: actMouse.containsMouse ? root.theme.fg : root.theme.fg3
                        font.family: root.theme.uiFont
                        font.pixelSize: 11
                    }

                    MouseArea {
                        id: actMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (modelData.id === "vsplit") root.splitVertical();
                            else if (modelData.id === "hsplit") root.splitHorizontal();
                            else if (modelData.id === "eq") root.splitEqual();
                            else if (modelData.id === "cs") root.splitClose();
                            else if (modelData.id === "find") root.openQuickOpen();
                            else if (modelData.id === "save") root.saveFile();
                            else if (modelData.id === "term") root.openTerminal();
                            else if (modelData.id === "prefs") root.openSettings();
                        }
                    }
                }
            }
        }
    }
}
