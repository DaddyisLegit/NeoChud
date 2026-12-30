import QtQuick
import QtQuick.Layouts

// VS Code-style Find & Replace across files overlay (Ctrl+Shift+F / Ctrl+Shift+H).
// Supports case-sensitive, whole-word, regex toggles, live before/after line previews,
// per-match selection, and confirmation-gated Replace.
Rectangle {
    id: root

    required property var theme
    property var results: []
    property string errorMessage: ""
    property int selectedIndex: 0
    property bool showReplace: false
    property bool caseSensitive: false
    property bool wholeWord: false
    property bool isRegex: false
    property var uncheckedIds: ({})

    signal querySubmitted(var opts)
    signal requestReplace(var opts)
    signal matchSelected(string path, int line)
    signal dismissed()

    color: Qt.rgba(0, 0, 0, 0.48)
    z: 30

    function currentQueryOpts() {
        return {
            query: input.text,
            replace: showReplace ? replaceInput.text : null,
            caseSensitive: caseSensitive,
            wholeWord: wholeWord,
            isRegex: isRegex
        };
    }

    function selectedIds() {
        var ids = [];
        for (var i = 0; i < results.length; i++) {
            var rid = results[i].id;
            if (!uncheckedIds[rid]) ids.push(rid);
        }
        return ids;
    }

    function toggleId(rid) {
        var next = Object.assign({}, uncheckedIds);
        next[rid] = !Boolean(next[rid]);
        uncheckedIds = next;
    }

    function open(withReplace) {
        showReplace = Boolean(withReplace);
        visible = true;
        selectedIndex = 0;
        uncheckedIds = ({});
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
            if (input.text.length >= 2 || (root.isRegex && input.text.length >= 1)) {
                root.uncheckedIds = ({});
                root.querySubmitted(root.currentQueryOpts());
            } else {
                root.results = [];
                root.errorMessage = "";
            }
        }
    }

    MouseArea { anchors.fill: parent; onClicked: root.close() }

    Rectangle {
        width: Math.min(780, parent.width - 56)
        height: Math.min(540, (root.showReplace ? 156 : 112) + Math.max(1, root.results.length) * (root.showReplace ? 54 : 44))
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 48
        radius: 12
        color: root.theme.card
        border.width: 1
        border.color: root.theme.line

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            // Search input + mode toggles
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    radius: 8
                    color: root.theme.page
                    border.width: 1
                    border.color: input.activeFocus ? root.theme.accent : root.theme.lineSoft

                    TextInput {
                        id: input
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        color: root.theme.fg
                        font.family: root.theme.monoFont
                        font.pixelSize: 12
                        clip: true
                        onTextChanged: debounce.restart()

                        Text {
                            visible: input.text.length === 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Search across workspace files..."
                            color: root.theme.fg3
                            font.family: root.theme.uiFont
                            font.pixelSize: 12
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
                            } else if (input.text.length > 0) {
                                root.querySubmitted(root.currentQueryOpts());
                            }
                        }
                    }
                }

                Repeater {
                    model: [
                        { id: "case", label: "Aa", active: root.caseSensitive },
                        { id: "word", label: "ab", active: root.wholeWord },
                        { id: "rx",   label: ".*", active: root.isRegex },
                        { id: "repl", label: "⇄",  active: root.showReplace }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        width: 30; height: 34; radius: 7
                        color: modelData.active ? root.theme.accentSoft : root.theme.page
                        border.width: 1
                        border.color: modelData.active ? root.theme.accent : root.theme.lineSoft

                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            color: modelData.active ? root.theme.accentFg : root.theme.fg2
                            font.family: root.theme.monoFont
                            font.pixelSize: 11
                            font.bold: modelData.active
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (modelData.id === "case") root.caseSensitive = !root.caseSensitive;
                                else if (modelData.id === "word") root.wholeWord = !root.wholeWord;
                                else if (modelData.id === "rx") root.isRegex = !root.isRegex;
                                else if (modelData.id === "repl") root.showReplace = !root.showReplace;
                                debounce.restart();
                            }
                        }
                    }
                }
            }

            // Replace row
            RowLayout {
                visible: root.showReplace
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    radius: 8
                    color: root.theme.page
                    border.width: 1
                    border.color: replaceInput.activeFocus ? root.theme.accent : root.theme.lineSoft

                    TextInput {
                        id: replaceInput
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        color: root.theme.fg
                        font.family: root.theme.monoFont
                        font.pixelSize: 12
                        clip: true
                        onTextChanged: debounce.restart()

                        Text {
                            visible: replaceInput.text.length === 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Replace with..."
                            color: root.theme.fg3
                            font.family: root.theme.uiFont
                            font.pixelSize: 12
                        }

                        Keys.onEscapePressed: root.close()
                    }
                }

                Rectangle {
                    readonly property int count: root.selectedIds().length
                    width: rBtnLbl.implicitWidth + 22
                    height: 34
                    radius: 7
                    color: count > 0 && input.text.length > 0 ? root.theme.accent : root.theme.field

                    Text {
                        id: rBtnLbl
                        anchors.centerIn: parent
                        text: "Replace (" + parent.count + ")"
                        color: parent.count > 0 && input.text.length > 0 ? root.theme.accentInk : root.theme.fg3
                        font.family: root.theme.uiFont
                        font.pixelSize: 11
                        font.bold: true
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var ids = root.selectedIds();
                            if (ids.length === 0 || input.text.length === 0) return;
                            root.requestReplace({
                                query: input.text,
                                replace: replaceInput.text,
                                selectedIds: ids,
                                caseSensitive: root.caseSensitive,
                                wholeWord: root.wholeWord,
                                isRegex: root.isRegex
                            });
                        }
                    }
                }
            }

            Text {
                visible: root.errorMessage.length > 0
                text: root.errorMessage
                color: root.theme.error
                font.family: root.theme.monoFont
                font.pixelSize: 10
            }

            // Results with live before/after preview when Replace is open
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
                    readonly property bool checked: !Boolean(root.uncheckedIds[modelData.id])
                    width: ListView.view.width
                    height: root.showReplace ? 52 : 42
                    radius: 6
                    color: sel ? root.theme.accentSoft : (mHov.containsMouse ? root.theme.hover : "transparent")

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 10
                        spacing: 8

                        // Selection checkbox in replace mode
                        Rectangle {
                            visible: root.showReplace
                            width: 15; height: 15; radius: 3
                            color: checked ? root.theme.accent : root.theme.page
                            border.width: 1
                            border.color: checked ? root.theme.accent : root.theme.line

                            Text {
                                visible: checked
                                anchors.centerIn: parent
                                text: "✓"
                                color: root.theme.accentInk
                                font.pixelSize: 10
                                font.bold: true
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) { m.accepted = true; root.toggleId(modelData.id); }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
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
                                text: (root.showReplace ? "− " : "") + String(modelData.text || "").trim()
                                color: root.showReplace ? root.theme.error : (sel ? root.theme.accentFg : root.theme.fg2)
                                font.family: root.theme.monoFont
                                font.pixelSize: 10
                                elide: Text.ElideRight
                            }

                            Text {
                                visible: root.showReplace && Boolean(modelData.preview !== undefined)
                                Layout.fillWidth: true
                                text: "+ " + String(modelData.preview || "").trim()
                                color: root.theme.success
                                font.family: root.theme.monoFont
                                font.pixelSize: 10
                                elide: Text.ElideRight
                            }
                        }
                    }

                    MouseArea {
                        id: mHov
                        anchors.fill: parent
                        anchors.leftMargin: root.showReplace ? 28 : 0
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
                visible: root.results.length === 0 && root.errorMessage.length === 0
                text: input.text.length < 2 ? "Type at least 2 characters to search." : "No matches found."
                color: root.theme.fg3
                font.family: root.theme.uiFont
                font.pixelSize: 12
                Layout.alignment: Qt.AlignHCenter
                Layout.bottomMargin: 6
            }
        }
    }
}
