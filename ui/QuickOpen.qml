import QtQuick
import QtQuick.Layouts

// Ctrl+P Quick Open fuzzy file finder overlay.
Rectangle {
    id: root

    required property var theme
    property var items: []
    property int selectedIndex: 0

    signal queryChanged(string q)
    signal fileSelected(string path)
    signal dismissed()

    color: Qt.rgba(0, 0, 0, 0.45)

    function open() {
        visible = true;
        selectedIndex = 0;
        searchBox.text = "";
        searchBox.forceActiveFocus();
        queryChanged("");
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
        id: card
        width: Math.min(580, parent.width - 80)
        height: Math.min(400, 56 + Math.max(1, root.items.length) * 30 + 16)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 56
        radius: root.theme.radiusPage
        color: root.theme.card
        border.width: 1
        border.color: root.theme.line

        MouseArea {
            anchors.fill: parent
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                radius: root.theme.radiusCard
                color: root.theme.page
                border.width: 1
                border.color: root.theme.accent

                TextInput {
                    id: searchBox
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    verticalAlignment: TextInput.AlignVCenter
                    color: root.theme.fg
                    font.family: root.theme.monoFont
                    font.pixelSize: 13
                    clip: true

                    onTextChanged: {
                        root.selectedIndex = 0;
                        root.queryChanged(text);
                    }

                    Text {
                        visible: searchBox.text.length === 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Open file by name..."
                        color: root.theme.fg3
                        font.family: root.theme.uiFont
                        font.pixelSize: 13
                    }

                    Keys.onEscapePressed: root.close()
                    Keys.onDownPressed: {
                        if (root.items.length > 0) {
                            root.selectedIndex = (root.selectedIndex + 1) % root.items.length;
                            resultList.positionViewAtIndex(root.selectedIndex, ListView.Contain);
                        }
                    }
                    Keys.onUpPressed: {
                        if (root.items.length > 0) {
                            root.selectedIndex = (root.selectedIndex - 1 + root.items.length) % root.items.length;
                            resultList.positionViewAtIndex(root.selectedIndex, ListView.Contain);
                        }
                    }
                    Keys.onReturnPressed: {
                        if (root.items.length > 0 && root.selectedIndex < root.items.length) {
                            var picked = root.items[root.selectedIndex];
                            root.fileSelected(picked.path);
                            root.close();
                        }
                    }
                }
            }

            ListView {
                id: resultList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                model: root.items

                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    readonly property bool sel: index === root.selectedIndex
                    width: ListView.view.width
                    height: 28
                    radius: root.theme.radiusControl
                    color: sel ? root.theme.accentSoft : (rHov.containsMouse ? root.theme.hover : "transparent")

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Text {
                            text: modelData.name
                            color: sel ? root.theme.accentFg : root.theme.fg
                            font.family: root.theme.uiFont
                            font.pixelSize: 12
                            font.weight: sel ? Font.Medium : Font.Normal
                        }

                        Text {
                            Layout.fillWidth: true
                            text: modelData.rel
                            color: sel ? root.theme.accentFg : root.theme.fg3
                            opacity: sel ? 0.8 : 1.0
                            font.family: root.theme.monoFont
                            font.pixelSize: 11
                            elide: Text.ElideLeft
                            horizontalAlignment: Text.AlignRight
                        }
                    }

                    MouseArea {
                        id: rHov
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.selectedIndex = index
                        onClicked: {
                            root.fileSelected(modelData.path);
                            root.close();
                        }
                    }
                }
            }
        }
    }
}
