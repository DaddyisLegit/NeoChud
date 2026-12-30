import QtQuick
import QtQuick.Layouts

// Live Neovim IDE status bar.
// Shows mode, active file, git branch, diagnostic counts, cursor position, and socket status.
Rectangle {
    id: root

    required property var theme
    property bool connected: false
    property string mode: "NORMAL"
    property string fileName: "[No Name]"
    property bool modified: false
    property string gitBranch: ""
    property int diagErrors: 0
    property int diagWarnings: 0
    property int diagInfo: 0
    property string filetype: "text"
    property string encoding: "utf-8"
    property int line: 1
    property int col: 1
    property int totalLines: 1
    property int percent: 0
    property string statusMessage: ""
    property bool showBeginnerHints: true
    property bool drawerOpen: false

    signal diagnosticsClicked()
    signal terminalClicked()
    signal gitClicked()

    function modeHint(m) {
        var u = String(m || "NORMAL").toUpperCase();
        if (u.indexOf("INSERT") === 0) return "Typing · Esc Normal · Ctrl+Space Complete";
        if (u.indexOf("VISUAL") === 0 || u.indexOf("V-") === 0) return "y Yank · d Delete · Esc Normal";
        if (u.indexOf("COMMAND") === 0 || u.indexOf("EX") === 0) return ":w Save · :q Quit · Esc Cancel";
        if (u.indexOf("REPLACE") === 0) return "Overwriting · Esc Normal";
        return "i Insert · / Find · :w Save · u Undo";
    }

    implicitHeight: 28
    color: theme.ground

    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: theme.lineSoft
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 12
        spacing: 12

        // Live Mode Badge
        Rectangle {
            Layout.preferredHeight: 20
            Layout.preferredWidth: modeLabel.implicitWidth + 14
            radius: root.theme.radiusControl
            color: root.connected ? root.theme.modeColor(root.mode) : root.theme.field

            Text {
                id: modeLabel
                anchors.centerIn: parent
                text: root.connected ? root.mode : "OFFLINE"
                color: root.connected ? root.theme.accentInk : root.theme.fg3
                font.family: root.theme.monoFont
                font.pixelSize: 10
                font.bold: true
            }
        }

        // Git branch (clickable → opens Git panel)
        MouseArea {
            visible: root.gitBranch.length > 0
            width: gitRow.implicitWidth
            height: 20
            cursorShape: Qt.PointingHandCursor
            onClicked: root.gitClicked()

            Row {
                id: gitRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Text {
                    text: "⌥"
                    color: root.theme.accent
                    font.pixelSize: 11
                }
                Text {
                    text: root.gitBranch
                    color: root.theme.fg2
                    font.family: root.theme.monoFont
                    font.pixelSize: 11
                }
            }
        }

        // Active file + modified state
        Text {
            text: root.fileName + (root.modified ? " ●" : "")
            color: root.modified ? root.theme.tertiary : root.theme.fg
            font.family: root.theme.uiFont
            font.pixelSize: 11
            elide: Text.ElideMiddle
            Layout.maximumWidth: 260
        }

        // Diagnostics counters
        Row {
            spacing: 8
            visible: root.connected

            MouseArea {
                width: diagRow.implicitWidth
                height: 20
                cursorShape: Qt.PointingHandCursor
                onClicked: root.diagnosticsClicked()

                Row {
                    id: diagRow
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Text {
                        text: "E:" + root.diagErrors
                        color: root.diagErrors > 0 ? root.theme.error : root.theme.fg3
                        font.family: root.theme.monoFont
                        font.pixelSize: 11
                        font.bold: root.diagErrors > 0
                    }
                    Text {
                        text: "W:" + root.diagWarnings
                        color: root.diagWarnings > 0 ? root.theme.tertiary : root.theme.fg3
                        font.family: root.theme.monoFont
                        font.pixelSize: 11
                        font.bold: root.diagWarnings > 0
                    }
                    Text {
                        visible: root.diagInfo > 0
                        text: "I:" + root.diagInfo
                        color: root.theme.info
                        font.family: root.theme.monoFont
                        font.pixelSize: 11
                    }
                }
            }
        }

        // Beginner-friendly mode hint OR transient toast message
        Text {
            Layout.fillWidth: true
            text: root.statusMessage.length > 0
                ? root.statusMessage
                : (root.showBeginnerHints && root.connected ? root.modeHint(root.mode) : "")
            color: root.statusMessage.length > 0 ? root.theme.tertiary : root.theme.fg3
            font.family: root.theme.uiFont
            font.pixelSize: 11
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
        }

        // Quick docked terminal button
        Rectangle {
            visible: root.connected
            width: termLbl.implicitWidth + 10
            height: 18
            radius: 4
            color: root.drawerOpen ? root.theme.accentSoft : "transparent"

            Text {
                id: termLbl
                anchors.centerIn: parent
                text: ">_"
                color: root.drawerOpen ? root.theme.accentFg : root.theme.fg3
                font.family: root.theme.monoFont
                font.pixelSize: 10
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.terminalClicked()
            }
        }

        // Filetype & encoding
        Text {
            text: root.filetype
            color: root.theme.fg2
            font.family: root.theme.monoFont
            font.pixelSize: 11
        }
        Text {
            text: root.encoding.toUpperCase()
            color: root.theme.fg3
            font.family: root.theme.monoFont
            font.pixelSize: 10
        }

        // Live cursor position
        Text {
            text: "Ln " + root.line + ", Col " + root.col + "  " + root.percent + "%"
            color: root.theme.fg2
            font.family: root.theme.monoFont
            font.pixelSize: 11
        }

        // Socket indicator dot
        Rectangle {
            width: 7
            height: 7
            radius: 4
            color: root.connected ? root.theme.success : root.theme.error
        }
    }
}
