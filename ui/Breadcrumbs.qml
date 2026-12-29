import QtQuick
import QtQuick.Layouts

// Xcode-style jump bar / VS Code breadcrumbs strip.
// Provides Back/Forward jump history buttons, path segments, and quick actions
// cleanly above the Neovim editor canvas (never overlapping buffer text).
Rectangle {
    id: root

    required property var theme
    property string workspaceRoot: ""
    property string workspaceName: "Workspace"
    property string activeFilePath: ""
    property string activeFileName: "[No Name]"
    property string filetype: "text"
    property int line: 1

    signal navBack()
    signal navForward()
    signal openQuickOpen()
    signal gotoLine()
    signal revealPath(string path)
    signal formatFile()

    implicitHeight: 26
    color: theme.page

    readonly property var segments: {
        var parts = [workspaceName];
        if (activeFilePath && workspaceRoot && activeFilePath.indexOf(workspaceRoot + "/") === 0) {
            var rel = activeFilePath.slice(workspaceRoot.length + 1);
            var split = rel.split("/").filter(Boolean);
            for (var i = 0; i < split.length; i++) parts.push(split[i]);
        } else if (activeFileName && activeFileName !== "[No Name]") {
            parts.push(activeFileName);
        }
        return parts;
    }

    Rectangle {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: theme.lineSoft
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 10
        spacing: 4

        // Xcode / VS Code Navigate Back & Forward
        Row {
            spacing: 2

            Repeater {
                model: [
                    { id: "back", glyph: "‹", tip: "Back (Alt+Left)" },
                    { id: "fwd",  glyph: "›", tip: "Forward (Alt+Right)" }
                ]

                delegate: Rectangle {
                    required property var modelData
                    width: 20
                    height: 18
                    radius: 4
                    color: navMouse.containsMouse ? root.theme.hover : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: modelData.glyph
                        color: navMouse.containsMouse ? root.theme.fg : root.theme.fg3
                        font.pixelSize: 15
                        font.bold: true
                    }

                    MouseArea {
                        id: navMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (modelData.id === "back") root.navBack();
                            else root.navForward();
                        }
                    }
                }
            }
        }

        Rectangle {
            width: 1
            height: 12
            color: root.theme.lineSoft
            Layout.leftMargin: 2
            Layout.rightMargin: 2
        }

        // Breadcrumb path segments
        Row {
            spacing: 4
            clip: true
            Layout.fillWidth: true

            Repeater {
                model: root.segments

                delegate: Row {
                    required property string modelData
                    required property int index
                    spacing: 4

                    Text {
                        visible: index > 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: "›"
                        color: root.theme.fg3
                        font.pixelSize: 11
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData
                        color: index === root.segments.length - 1 ? root.theme.fg : root.theme.fg3
                        font.family: root.theme.uiFont
                        font.pixelSize: 11
                        font.weight: index === root.segments.length - 1 ? Font.Medium : Font.Normal

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (index === root.segments.length - 1) root.openQuickOpen();
                                else root.revealPath(root.activeFilePath || root.workspaceRoot);
                            }
                        }
                    }
                }
            }
        }

        // Quick right-side actions (Format + Go to Line)
        Rectangle {
            visible: root.activeFilePath.length > 0
            width: fmtLbl.implicitWidth + 12
            height: 18
            radius: 4
            color: fmtHov.containsMouse ? root.theme.hover : "transparent"

            Text {
                id: fmtLbl
                anchors.centerIn: parent
                text: "Format"
                color: fmtHov.containsMouse ? root.theme.fg : root.theme.fg3
                font.family: root.theme.uiFont
                font.pixelSize: 10
            }
            MouseArea {
                id: fmtHov
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.formatFile()
            }
        }

        Rectangle {
            width: lnLbl.implicitWidth + 12
            height: 18
            radius: 4
            color: lnHov.containsMouse ? root.theme.hover : "transparent"

            Text {
                id: lnLbl
                anchors.centerIn: parent
                text: ":" + root.line
                color: lnHov.containsMouse ? root.theme.fg : root.theme.fg3
                font.family: root.theme.monoFont
                font.pixelSize: 10
            }
            MouseArea {
                id: lnHov
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.gotoLine()
            }
        }
    }
}
