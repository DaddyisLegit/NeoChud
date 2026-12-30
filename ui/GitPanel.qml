import QtQuick
import QtQuick.Layouts

// Integrated Git panel rendered inside the Sidebar's Git tab.
// Supports status lists, diff view, stage/unstage, commit, and confirmed push.
ColumnLayout {
    id: root

    required property var theme
    property var gitData: ({ isRepo: false, branch: "", ahead: 0, behind: 0, staged: [], unstaged: [], untracked: [], error: "" })

    signal refreshGit()
    signal stagePath(string path)
    signal unstagePath(string path)
    signal viewDiff(string path, bool staged)
    signal commitChanges(string message)
    signal requestPush()
    signal openFile(string path)

    spacing: 8

    function clearCommitBox() {
        commitInput.text = "";
    }

    // Header row: branch + refresh + stage all
    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            Layout.fillWidth: true
            text: root.gitData.isRepo
                ? ("⌥ " + (root.gitData.branch || "HEAD")
                    + ((root.gitData.ahead || 0) > 0 ? (" ↑" + root.gitData.ahead) : "")
                    + ((root.gitData.behind || 0) > 0 ? (" ↓" + root.gitData.behind) : ""))
                : "Not a Git repo"
            color: root.gitData.isRepo ? root.theme.fg : root.theme.fg3
            font.family: root.theme.monoFont
            font.pixelSize: 11
            font.bold: true
            elide: Text.ElideRight
        }

        Rectangle {
            visible: Boolean(root.gitData.isRepo)
            width: 22; height: 22; radius: 4
            color: gRefHov.containsMouse ? root.theme.hover : "transparent"
            Text { anchors.centerIn: parent; text: "↻"; color: root.theme.fg2; font.pixelSize: 12 }
            MouseArea {
                id: gRefHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: root.refreshGit()
            }
        }
    }

    // Commit message + Commit / Push buttons
    ColumnLayout {
        visible: Boolean(root.gitData.isRepo)
        Layout.fillWidth: true
        spacing: 6

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            radius: root.theme.radiusControl
            color: root.theme.card
            border.width: 1
            border.color: commitInput.activeFocus ? root.theme.accent : root.theme.lineSoft

            TextInput {
                id: commitInput
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                color: root.theme.fg
                font.family: root.theme.uiFont
                font.pixelSize: 11
                clip: true

                Text {
                    visible: commitInput.text.length === 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Commit message..."
                    color: root.theme.fg3
                    font.family: root.theme.uiFont
                    font.pixelSize: 11
                }

                Keys.onReturnPressed: {
                    var msg = commitInput.text.trim();
                    if (msg.length > 0) {
                        root.commitChanges(msg);
                        commitInput.text = "";
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 26
                radius: root.theme.radiusControl
                color: (root.gitData.staged || []).length > 0 && commitInput.text.trim().length > 0
                    ? root.theme.accent
                    : root.theme.field

                Text {
                    anchors.centerIn: parent
                    text: "Commit"
                    color: (root.gitData.staged || []).length > 0 && commitInput.text.trim().length > 0
                        ? root.theme.accentInk
                        : root.theme.fg3
                    font.family: root.theme.uiFont
                    font.pixelSize: 11
                    font.bold: true
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var msg = commitInput.text.trim();
                        if (msg.length > 0) {
                            root.commitChanges(msg);
                            commitInput.text = "";
                        }
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 64
                Layout.preferredHeight: 26
                radius: root.theme.radiusControl
                color: pushHov.containsMouse ? root.theme.hover : root.theme.card
                border.width: 1
                border.color: root.theme.lineSoft

                Text {
                    anchors.centerIn: parent
                    text: "Push ↑"
                    color: root.theme.fg2
                    font.family: root.theme.uiFont
                    font.pixelSize: 11
                }
                MouseArea {
                    id: pushHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.requestPush()
                }
            }
        }
    }

    // Scrollable file sections
    Flickable {
        visible: Boolean(root.gitData.isRepo)
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentHeight: secCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: secCol
            width: parent.width
            spacing: 10

            // STAGED
            Column {
                width: secCol.width
                spacing: 2
                visible: (root.gitData.staged || []).length > 0

                RowLayout {
                    width: parent.width
                    Text {
                        Layout.fillWidth: true
                        text: "STAGED (" + (root.gitData.staged || []).length + ")"
                        color: root.theme.success; font.family: root.theme.uiFont; font.pixelSize: 9; font.bold: true
                    }
                    Text {
                        text: "Unstage all"
                        color: root.theme.fg3; font.family: root.theme.uiFont; font.pixelSize: 9
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.unstagePath("") }
                    }
                }

                Repeater {
                    model: root.gitData.staged || []
                    delegate: Rectangle {
                        required property var modelData
                        width: secCol.width; height: 24; radius: 4
                        color: stHov.containsMouse ? root.theme.hover : "transparent"

                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 4; anchors.rightMargin: 4; spacing: 5
                            Text {
                                Layout.fillWidth: true; text: modelData.name
                                color: root.theme.fg; font.family: root.theme.uiFont; font.pixelSize: 11; elide: Text.ElideRight
                            }
                            Text { text: "−"; color: root.theme.fg2; font.pixelSize: 13; MouseArea { width: 16; height: 20; anchors.centerIn: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.unstagePath(modelData.rel) } }
                            Text { text: "Δ"; color: root.theme.accent; font.pixelSize: 10; MouseArea { width: 16; height: 20; anchors.centerIn: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.viewDiff(modelData.rel, true) } }
                            Text { text: modelData.status; color: root.theme.success; font.family: root.theme.monoFont; font.pixelSize: 10; font.bold: true }
                        }
                        MouseArea {
                            id: stHov; anchors.fill: parent; anchors.rightMargin: 52; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: root.viewDiff(modelData.rel, true)
                        }
                    }
                }
            }

            // CHANGES (UNSTAGED + UNTRACKED)
            Column {
                id: changesCol
                width: secCol.width
                spacing: 2
                readonly property var allChanges: (root.gitData.unstaged || []).concat(root.gitData.untracked || [])
                visible: allChanges.length > 0

                RowLayout {
                    width: parent.width
                    Text {
                        Layout.fillWidth: true
                        text: "CHANGES (" + changesCol.allChanges.length + ")"
                        color: root.theme.tertiary; font.family: root.theme.uiFont; font.pixelSize: 9; font.bold: true
                    }
                    Text {
                        text: "Stage all"
                        color: root.theme.fg3; font.family: root.theme.uiFont; font.pixelSize: 9
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.stagePath("") }
                    }
                }

                Repeater {
                    model: changesCol.allChanges
                    delegate: Rectangle {
                        required property var modelData
                        width: secCol.width; height: 24; radius: 4
                        color: uHov.containsMouse ? root.theme.hover : "transparent"

                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 4; anchors.rightMargin: 4; spacing: 5
                            Text {
                                Layout.fillWidth: true; text: modelData.name
                                color: root.theme.fg2; font.family: root.theme.uiFont; font.pixelSize: 11; elide: Text.ElideRight
                            }
                            Text { text: "+"; color: root.theme.success; font.pixelSize: 13; MouseArea { width: 16; height: 20; anchors.centerIn: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.stagePath(modelData.rel) } }
                            Text { text: "Δ"; color: root.theme.accent; font.pixelSize: 10; MouseArea { width: 16; height: 20; anchors.centerIn: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.viewDiff(modelData.rel, false) } }
                            Text {
                                text: modelData.status
                                color: modelData.status === "U" ? root.theme.success : root.theme.tertiary
                                font.family: root.theme.monoFont; font.pixelSize: 10; font.bold: true
                            }
                        }
                        MouseArea {
                            id: uHov; anchors.fill: parent; anchors.rightMargin: 52; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: root.viewDiff(modelData.rel, false)
                        }
                    }
                }
            }

            Text {
                visible: (root.gitData.staged || []).length === 0
                    && (root.gitData.unstaged || []).length === 0
                    && (root.gitData.untracked || []).length === 0
                text: "Working tree clean."
                color: root.theme.fg3
                font.family: root.theme.uiFont
                font.pixelSize: 11
            }
        }
    }

    Text {
        visible: !root.gitData.isRepo
        text: root.gitData.error || "Initialize a Git repository to view diffs, stage, commit, and push."
        color: root.theme.fg3
        font.family: root.theme.uiFont
        font.pixelSize: 11
        wrapMode: Text.Wrap
        Layout.fillWidth: true
    }

    Item { visible: !root.gitData.isRepo; Layout.fillHeight: true }
}
