import QtQuick
import QtQuick.Layouts

// Color-coded unified Git diff viewer modal.
Rectangle {
    id: root

    required property var theme
    property string filePath: ""
    property bool staged: false
    property var lines: []

    signal openSource(string path)
    signal dismissed()

    color: Qt.rgba(0, 0, 0, 0.50)
    z: 35

    function showDiff(path, isStaged, diffText) {
        filePath = path || "";
        staged = Boolean(isStaged);
        lines = String(diffText || "").split("\n");
        visible = true;
        root.forceActiveFocus();
    }

    function close() {
        visible = false;
        dismissed();
    }

    Keys.onEscapePressed: root.close()

    MouseArea { anchors.fill: parent; onClicked: root.close() }

    Rectangle {
        width: Math.min(860, parent.width - 64)
        height: Math.min(580, parent.height - 88)
        anchors.centerIn: parent
        radius: root.theme.radiusPage
        color: root.theme.card
        border.width: 1
        border.color: root.theme.line

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: (root.filePath || "Workspace Diff") + (root.staged ? "  (staged)" : "  (working tree)")
                    color: root.theme.fg
                    font.family: root.theme.monoFont
                    font.pixelSize: 12
                    font.bold: true
                    elide: Text.ElideMiddle
                }

                Rectangle {
                    visible: root.filePath.length > 0
                    width: oLbl.implicitWidth + 16; height: 24; radius: 5; color: root.theme.field
                    Text { id: oLbl; anchors.centerIn: parent; text: "Open File"; color: root.theme.fg; font.family: root.theme.uiFont; font.pixelSize: 11 }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: { root.openSource(root.filePath); root.close(); }
                    }
                }

                Rectangle {
                    width: 24; height: 24; radius: 5; color: xHov.containsMouse ? root.theme.hover : "transparent"
                    Text { anchors.centerIn: parent; text: "×"; color: root.theme.fg2; font.pixelSize: 16 }
                    MouseArea { id: xHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.close() }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: root.theme.radiusCard
                color: root.theme.page
                border.width: 1
                border.color: root.theme.lineSoft
                clip: true

                ListView {
                    anchors.fill: parent
                    anchors.margins: 6
                    clip: true
                    model: root.lines

                    delegate: Rectangle {
                        required property string modelData
                        readonly property bool isAdd: modelData.indexOf("+") === 0 && modelData.indexOf("+++") !== 0
                        readonly property bool isDel: modelData.indexOf("-") === 0 && modelData.indexOf("---") !== 0
                        readonly property bool isHunk: modelData.indexOf("@@") === 0
                        width: ListView.view.width
                        height: Math.max(17, dTxt.implicitHeight + 2)
                        color: isAdd ? Qt.rgba(root.theme.success.r, root.theme.success.g, root.theme.success.b, 0.14)
                            : (isDel ? Qt.rgba(root.theme.error.r, root.theme.error.g, root.theme.error.b, 0.14)
                            : (isHunk ? Qt.rgba(root.theme.info.r, root.theme.info.g, root.theme.info.b, 0.12) : "transparent"))

                        Text {
                            id: dTxt
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData
                            color: parent.isAdd ? root.theme.success
                                : (parent.isDel ? root.theme.error
                                : (parent.isHunk ? root.theme.info : root.theme.fg2))
                            font.family: root.theme.monoFont
                            font.pixelSize: 11
                            wrapMode: Text.NoWrap
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
