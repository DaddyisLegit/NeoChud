import QtQuick
import QtQuick.Layouts

// VS Code-style Find in Files overlay (Ctrl+Shift+F).
Rectangle {
    id: root

    required property var theme
    property var results: []
    property int selectedIndex: 0

    signal querySubmitted(string q)
    signal matchSelected(string path, int line)
    signal dismissed()

    color: Qt.rgba(0, 0, 0, 0.48)
    z: 30

    function open() {
        visible = true;
        selectedIndex = 0;
        input.forceActiveFocus();
        input.selectAll();
    }

    function close() {
        visible = false;
        dismissed();
    }

    Timer {
        id: debounce
        interval: 160
        repeat: false
        onTriggered: {
            if (input.text.trim().length >= 2) root.querySubmitted(input.text);
            else root.results = [];
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.close()
    }

    Rectangle {
        width: Math.min(720, parent.width - 64)
        height: Math.min(480, 96 + Math.max(1, root.results.length) * 44)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 52
        radius: 12
        color: root.theme.card
        border.width: 1
        border.color: root.theme.line

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                radius: 8
                color: root.theme.page
                border.width: 1
                border.color: root.theme.accent

                TextInput {
                    id: input
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    verticalAlignment: TextInput.AlignVCenter
                    color: root.theme.fg
                    font.family: root.theme.monoFont
                    font.pixelSize: 13
                    clip: true
                    onTextChanged: debounce.restart()

                    Text {
                        visible: input.text.length === 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Search across all workspace files..."
                        color: root.theme.fg3
                        font.family: root.theme.uiFont
                        font.pixelSize: 13
                    }

                    Keys.onEscapePressed: root.close()
                    Keys.onDownPressed: {
                        if (root.results.length > 0) {
                            root.selectedIndex = (root.selectedIndex + 1) % root.results.length;
                            list.positionViewAtIndex(root.selectedIndex, ListView.Contain);
                        }
                    }
                    Keys.onUpPressed: {
                        if (root.results.length > 0) {
                            root.selectedIndex = (root.selectedIndex - 1 + root.results.length) % root.results.length;
                            list.positionViewAtIndex(root.selectedIndex, ListView.Contain);
                        }
                    }
                    Keys.onReturnPressed: {
                        if (root.results.length > 0 && root.selectedIndex < root.results.length) {
                            var m = root.results[root.selectedIndex];
                            root.matchSelected(m.path, m.line);
                            root.close();
                        } else if (input.text.trim().length > 0) {
                            root.querySubmitted(input.text);
                        }
                    }
                }
            }

            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                model: root.results

                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    readonly property bool sel: index === root.selectedIndex
                    width: ListView.view.width
                    height: 42
                    radius: 6
                    color: sel ? root.theme.accentSoft : (mHov.containsMouse ? root.theme.hover : "transparent")

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        anchors.topMargin: 4
                        anchors.bottomMargin: 4
                        spacing: 1

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                text: modelData.rel
                                color: sel ? root.theme.accentFg : root.theme.accent
                                font.family: root.theme.uiFont
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                elide: Text.ElideLeft
                            }
                            Text {
                                text: ":" + modelData.line
                                color: sel ? root.theme.accentFg : root.theme.fg3
                                font.family: root.theme.monoFont
                                font.pixelSize: 10
                            }
                            Item { Layout.fillWidth: true }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: String(modelData.text || "").trim()
                            color: sel ? root.theme.accentFg : root.theme.fg2
                            font.family: root.theme.monoFont
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        id: mHov
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.selectedIndex = index
                        onClicked: {
                            root.matchSelected(modelData.path, modelData.line);
                            root.close();
                        }
                    }
                }
            }

            Text {
                visible: root.results.length === 0
                text: input.text.trim().length < 2 ? "Type at least 2 characters to search." : "No matches found."
                color: root.theme.fg3
                font.family: root.theme.uiFont
                font.pixelSize: 12
                Layout.alignment: Qt.AlignHCenter
                Layout.bottomMargin: 6
            }
        }
    }
}
