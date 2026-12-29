import QtQuick
import QtQuick.Layouts

// Reusable VS Code-style modal for input prompts (Save As / New File / Rename)
// and destructive confirmations (Delete file or folder).
Rectangle {
    id: root

    required property var theme
    property string mode: "input" // "input" | "confirm"
    property string titleText: ""
    property string messageText: ""
    property string placeholderText: ""
    property string initialValue: ""
    property string confirmLabel: "Confirm"
    property bool destructive: false
    property string actionTag: ""
    property var payload: ({})

    signal submitted(string actionTag, string value, var payload)
    signal dismissed()

    color: Qt.rgba(0, 0, 0, 0.48)
    z: 40

    function openInput(tag, title, placeholder, value, btnLabel, extra) {
        mode = "input";
        actionTag = tag;
        titleText = title;
        messageText = "";
        placeholderText = placeholder || "";
        initialValue = value || "";
        confirmLabel = btnLabel || "OK";
        destructive = false;
        payload = extra || ({});
        visible = true;
        inputBox.text = initialValue;
        inputBox.forceActiveFocus();
        inputBox.selectAll();
    }

    function openConfirm(tag, title, message, btnLabel, isDanger, extra) {
        mode = "confirm";
        actionTag = tag;
        titleText = title;
        messageText = message;
        confirmLabel = btnLabel || "Delete";
        destructive = Boolean(isDanger);
        payload = extra || ({});
        visible = true;
        root.forceActiveFocus();
    }

    function close() {
        visible = false;
        dismissed();
    }

    function commit() {
        var val = mode === "input" ? inputBox.text.trim() : "";
        if (mode === "input" && val.length === 0) return;
        var tag = actionTag;
        var pl = payload;
        visible = false;
        submitted(tag, val, pl);
    }

    Keys.onEscapePressed: root.close()
    Keys.onReturnPressed: {
        if (mode === "confirm") root.commit();
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.close()
    }

    Rectangle {
        width: Math.min(440, parent.width - 60)
        height: col.implicitHeight + 36
        anchors.centerIn: parent
        radius: root.theme.radiusPage
        color: root.theme.card
        border.width: 1
        border.color: root.destructive ? root.theme.error : root.theme.line

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: col
            anchors.fill: parent
            anchors.margins: 18
            spacing: 12

            Text {
                Layout.fillWidth: true
                text: root.titleText
                color: root.theme.fg
                font.family: root.theme.uiFont
                font.pixelSize: 15
                font.bold: true
            }

            Text {
                visible: root.messageText.length > 0
                Layout.fillWidth: true
                text: root.messageText
                color: root.theme.fg2
                font.family: root.theme.uiFont
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }

            Rectangle {
                visible: root.mode === "input"
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                radius: root.theme.radiusControl
                color: root.theme.page
                border.width: 1
                border.color: inputBox.activeFocus ? root.theme.accent : root.theme.lineSoft

                TextInput {
                    id: inputBox
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    color: root.theme.fg
                    font.family: root.theme.monoFont
                    font.pixelSize: 12
                    clip: true

                    Text {
                        visible: inputBox.text.length === 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.placeholderText
                        color: root.theme.fg3
                        font.family: root.theme.monoFont
                        font.pixelSize: 12
                    }

                    Keys.onReturnPressed: root.commit()
                    Keys.onEscapePressed: root.close()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Item { Layout.fillWidth: true }

                Rectangle {
                    width: cancelLbl.implicitWidth + 24
                    height: 30
                    radius: root.theme.radiusControl
                    color: cHov.containsMouse ? root.theme.hover : root.theme.field

                    Text {
                        id: cancelLbl
                        anchors.centerIn: parent
                        text: "Cancel"
                        color: root.theme.fg2
                        font.family: root.theme.uiFont
                        font.pixelSize: 12
                    }
                    MouseArea {
                        id: cHov
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.close()
                    }
                }

                Rectangle {
                    width: okLbl.implicitWidth + 26
                    height: 30
                    radius: root.theme.radiusControl
                    color: root.destructive ? root.theme.error : root.theme.accent

                    Text {
                        id: okLbl
                        anchors.centerIn: parent
                        text: root.confirmLabel
                        color: root.destructive ? root.theme.ground : root.theme.accentInk
                        font.family: root.theme.uiFont
                        font.pixelSize: 12
                        font.bold: true
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.commit()
                    }
                }
            }
        }
    }
}
