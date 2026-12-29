import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Persistent Command & Code Snippets library overlay.
// Save, edit, filter, delete, insert code at cursor, or execute saved commands.
Rectangle {
    id: root

    required property var theme
    property var snippets: []
    property string filterText: ""
    property string kindFilter: "all" // "all" | "code" | "command"
    property int selectedIdx: 0

    // Editor form state
    property string editId: ""
    property string editTitle: ""
    property string editTag: ""
    property string editKind: "code"
    property string editBody: ""

    signal saveSnippets(var nextList)
    signal insertSnippet(string text)
    signal runCommandSnippet(string command)
    signal runShellSnippet(string command)
    signal dismissed()

    color: Qt.rgba(0, 0, 0, 0.50)

    readonly property var filteredSnippets: {
        var q = filterText.trim().toLowerCase();
        var out = [];
        for (var i = 0; i < snippets.length; i++) {
            var s = snippets[i];
            if (kindFilter !== "all" && s.kind !== kindFilter) continue;
            if (q.length > 0) {
                var hay = ((s.title || "") + " " + (s.tag || "") + " " + (s.body || "")).toLowerCase();
                if (hay.indexOf(q) < 0) continue;
            }
            out.push(s);
        }
        return out;
    }

    function loadIntoEditor(item) {
        if (!item) {
            editId = "";
            editTitle = "";
            editTag = "";
            editKind = "code";
            editBody = "";
            return;
        }
        editId = item.id || "";
        editTitle = item.title || "";
        editTag = item.tag || "";
        editKind = item.kind || "code";
        editBody = item.body || "";
    }

    function startNew() {
        editId = "";
        editTitle = "";
        editTag = "";
        editKind = "code";
        editBody = "";
        titleInput.forceActiveFocus();
    }

    function saveCurrent() {
        var t = editTitle.trim();
        var b = editBody;
        if (t.length === 0 || b.trim().length === 0) return;

        var id = editId || ("snip-" + Date.now());
        var entry = {
            id: id,
            title: t,
            tag: editTag.trim(),
            kind: editKind,
            body: b
        };

        var next = snippets.slice();
        var found = false;
        for (var i = 0; i < next.length; i++) {
            if (next[i].id === id) {
                next[i] = entry;
                found = true;
                break;
            }
        }
        if (!found) {
            next.unshift(entry);
        }
        editId = id;
        saveSnippets(next);
    }

    function deleteCurrent() {
        if (!editId) return;
        var next = [];
        for (var i = 0; i < snippets.length; i++) {
            if (snippets[i].id !== editId) next.push(snippets[i]);
        }
        saveSnippets(next);
        if (next.length > 0) loadIntoEditor(next[0]);
        else loadIntoEditor(null);
    }

    function open() {
        visible = true;
        filterText = "";
        searchInput.text = "";
        if (filteredSnippets.length > 0 && !editId) {
            selectedIdx = 0;
            loadIntoEditor(filteredSnippets[0]);
        }
        searchInput.forceActiveFocus();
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
        width: Math.min(860, parent.width - 64)
        height: Math.min(560, parent.height - 88)
        anchors.centerIn: parent
        radius: root.theme.radiusPage
        color: root.theme.card
        border.width: 1
        border.color: root.theme.line

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 12

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: "Command Snippets"
                    color: root.theme.fg
                    font.family: root.theme.uiFont
                    font.pixelSize: 16
                    font.bold: true
                }

                Rectangle {
                    width: newLbl.implicitWidth + 20
                    height: 28
                    radius: root.theme.radiusControl
                    color: root.theme.accent

                    Text {
                        id: newLbl
                        anchors.centerIn: parent
                        text: "+ New Snippet"
                        color: root.theme.accentInk
                        font.family: root.theme.uiFont
                        font.pixelSize: 11
                        font.bold: true
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.startNew()
                    }
                }

                Rectangle {
                    width: 28; height: 28
                    radius: root.theme.radiusControl
                    color: xMouse.containsMouse ? root.theme.hover : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: "×"
                        color: root.theme.fg2
                        font.pixelSize: 16
                    }
                    MouseArea {
                        id: xMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.close()
                    }
                }
            }

            // Body: list on left + editor on right
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 14

                // Left pane: search, kind filter, snippet list
                ColumnLayout {
                    Layout.preferredWidth: 270
                    Layout.fillHeight: true
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: root.theme.radiusControl
                        color: root.theme.page
                        border.width: 1
                        border.color: searchInput.activeFocus ? root.theme.accent : root.theme.lineSoft

                        TextInput {
                            id: searchInput
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            color: root.theme.fg
                            font.family: root.theme.uiFont
                            font.pixelSize: 12
                            onTextChanged: root.filterText = text

                            Text {
                                visible: searchInput.text.length === 0
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Search snippets..."
                                color: root.theme.fg3
                                font.family: root.theme.uiFont
                                font.pixelSize: 12
                            }
                            Keys.onEscapePressed: root.close()
                        }
                    }

                    // Kind filter pills
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Repeater {
                            model: [
                                { id: "all",     label: "All" },
                                { id: "code",    label: "Code" },
                                { id: "command", label: "Command" }
                            ]

                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool sel: root.kindFilter === modelData.id
                                Layout.fillWidth: true
                                Layout.preferredHeight: 24
                                radius: root.theme.radiusControl
                                color: sel ? root.theme.field : root.theme.page

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    color: sel ? root.theme.fg : root.theme.fg3
                                    font.family: root.theme.uiFont
                                    font.pixelSize: 11
                                    font.weight: sel ? Font.Medium : Font.Normal
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.kindFilter = modelData.id
                                }
                            }
                        }
                    }

                    // Saved snippets list
                    ListView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 4
                        model: root.filteredSnippets

                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            readonly property bool sel: modelData.id === root.editId
                            width: ListView.view.width
                            height: 52
                            radius: root.theme.radiusControl
                            color: sel ? root.theme.accentSoft : (sHov.containsMouse ? root.theme.hover : root.theme.page)
                            border.width: sel ? 1 : 0
                            border.color: root.theme.accent

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 8
                                spacing: 2

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.title || "Untitled"
                                        color: sel ? root.theme.accentFg : root.theme.fg
                                        font.family: root.theme.uiFont
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        text: modelData.kind === "command" ? "CMD" : (modelData.tag || "CODE").toUpperCase()
                                        color: modelData.kind === "command" ? root.theme.tertiary : root.theme.accent
                                        font.family: root.theme.monoFont
                                        font.pixelSize: 9
                                        font.bold: true
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: String(modelData.body || "").replace(/\n/g, " ")
                                    color: sel ? root.theme.accentFg : root.theme.fg3
                                    opacity: sel ? 0.8 : 1.0
                                    font.family: root.theme.monoFont
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                id: sHov
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.selectedIdx = index;
                                    root.loadIntoEditor(modelData);
                                }
                                onDoubleClicked: {
                                    root.loadIntoEditor(modelData);
                                    if (modelData.kind === "command") {
                                        root.runCommandSnippet(modelData.body);
                                    } else {
                                        root.insertSnippet(modelData.body);
                                    }
                                    root.close();
                                }
                            }
                        }
                    }

                    Text {
                        visible: root.filteredSnippets.length === 0
                        text: "No snippets found. Click + New Snippet to save one."
                        color: root.theme.fg3
                        font.family: root.theme.uiFont
                        font.pixelSize: 11
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }
                }

                // Vertical hairline divider
                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.fillHeight: true
                    color: root.theme.lineSoft
                }

                // Right pane: snippet editor + actions
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: root.theme.radiusControl
                            color: root.theme.page
                            border.width: 1
                            border.color: titleInput.activeFocus ? root.theme.accent : root.theme.lineSoft

                            TextInput {
                                id: titleInput
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                color: root.theme.fg
                                font.family: root.theme.uiFont
                                font.pixelSize: 12
                                text: root.editTitle
                                onTextEdited: root.editTitle = text

                                Text {
                                    visible: titleInput.text.length === 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Snippet title (e.g. Lua module boilerplate)"
                                    color: root.theme.fg3
                                    font.family: root.theme.uiFont
                                    font.pixelSize: 12
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 110
                            Layout.preferredHeight: 32
                            radius: root.theme.radiusControl
                            color: root.theme.page
                            border.width: 1
                            border.color: tagInput.activeFocus ? root.theme.accent : root.theme.lineSoft

                            TextInput {
                                id: tagInput
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                color: root.theme.fg
                                font.family: root.theme.monoFont
                                font.pixelSize: 11
                                text: root.editTag
                                onTextEdited: root.editTag = text

                                Text {
                                    visible: tagInput.text.length === 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "tag / lang"
                                    color: root.theme.fg3
                                    font.family: root.theme.monoFont
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }

                    // Kind selector
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: "Type:"
                            color: root.theme.fg3
                            font.family: root.theme.uiFont
                            font.pixelSize: 11
                        }

                        Repeater {
                            model: [
                                { id: "code",    label: "Code Snippet (insert at cursor)" },
                                { id: "command", label: "Command (Neovim Ex or Shell)" }
                            ]

                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool sel: root.editKind === modelData.id
                                Layout.preferredWidth: kLbl.implicitWidth + 18
                                Layout.preferredHeight: 26
                                radius: root.theme.radiusControl
                                color: sel ? root.theme.accentSoft : root.theme.page
                                border.width: sel ? 1 : 0
                                border.color: root.theme.accent

                                Text {
                                    id: kLbl
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    color: sel ? root.theme.accentFg : root.theme.fg2
                                    font.family: root.theme.uiFont
                                    font.pixelSize: 11
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.editKind = modelData.id
                                }
                            }
                        }
                        Item { Layout.fillWidth: true }
                    }

                    // Multi-line snippet body
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: root.theme.radiusCard
                        color: root.theme.page
                        border.width: 1
                        border.color: bodyInput.activeFocus ? root.theme.accent : root.theme.lineSoft
                        clip: true

                        ScrollView {
                            anchors.fill: parent
                            anchors.margins: 8

                            TextArea {
                                id: bodyInput
                                color: root.theme.fg
                                font.family: root.theme.monoFont
                                font.pixelSize: 12
                                wrapMode: TextArea.NoWrap
                                selectByMouse: true
                                text: root.editBody
                                background: Item {}
                                placeholderText: root.editKind === "command"
                                    ? "e.g. set spell!  or  git status"
                                    : "Paste or write reusable code here..."
                                placeholderTextColor: root.theme.fg3
                                onTextChanged: {
                                    if (text !== root.editBody) root.editBody = text;
                                }
                            }
                        }
                    }

                    // Bottom action bar
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            visible: root.editId.length > 0
                            width: delLbl.implicitWidth + 20
                            height: 30
                            radius: root.theme.radiusControl
                            color: delHov.containsMouse ? root.theme.errorSoft : root.theme.page
                            border.width: 1
                            border.color: root.theme.lineSoft

                            Text {
                                id: delLbl
                                anchors.centerIn: parent
                                text: "Delete"
                                color: root.theme.error
                                font.family: root.theme.uiFont
                                font.pixelSize: 12
                            }
                            MouseArea {
                                id: delHov
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.deleteCurrent()
                            }
                        }

                        Item { Layout.fillWidth: true }

                        // Save button
                        Rectangle {
                            width: saveLbl.implicitWidth + 22
                            height: 30
                            radius: root.theme.radiusControl
                            color: saveHov.containsMouse ? root.theme.hover : root.theme.field

                            Text {
                                id: saveLbl
                                anchors.centerIn: parent
                                text: "Save"
                                color: root.theme.fg
                                font.family: root.theme.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }
                            MouseArea {
                                id: saveHov
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.saveCurrent()
                            }
                        }

                        // Shell run button for command snippets
                        Rectangle {
                            visible: root.editKind === "command" && root.editBody.trim().length > 0
                            width: shLbl.implicitWidth + 22
                            height: 30
                            radius: root.theme.radiusControl
                            color: shHov.containsMouse ? root.theme.hover : root.theme.page
                            border.width: 1
                            border.color: root.theme.line

                            Text {
                                id: shLbl
                                anchors.centerIn: parent
                                text: "Run in Kitty"
                                color: root.theme.tertiary
                                font.family: root.theme.uiFont
                                font.pixelSize: 12
                            }
                            MouseArea {
                                id: shHov
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.runShellSnippet(root.editBody.trim());
                                    root.close();
                                }
                            }
                        }

                        // Primary action: Insert code / Run Ex command
                        Rectangle {
                            width: actLbl.implicitWidth + 24
                            height: 30
                            radius: root.theme.radiusControl
                            color: root.editBody.trim().length > 0 ? root.theme.accent : root.theme.field

                            Text {
                                id: actLbl
                                anchors.centerIn: parent
                                text: root.editKind === "command" ? "Run in Neovim" : "Insert at Cursor"
                                color: root.editBody.trim().length > 0 ? root.theme.accentInk : root.theme.fg3
                                font.family: root.theme.uiFont
                                font.pixelSize: 12
                                font.bold: true
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.editBody.trim().length === 0) return;
                                    if (root.editKind === "command") {
                                        root.runCommandSnippet(root.editBody.trim());
                                    } else {
                                        root.insertSnippet(root.editBody);
                                    }
                                    root.close();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
