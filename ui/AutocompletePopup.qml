import QtQuick
import QtQuick.Layouts

// VS Code-style floating autocomplete popup anchored to the live Neovim cursor.
// Supports keyboard navigation (Up/Down/Tab/Enter/Esc) and click acceptance.
Rectangle {
    id: root

    required property var theme
    property var items: []
    property string activePrefix: ""
    property int selectedIndex: 0
    property real anchorX: 20
    property real anchorY: 20
    property real maxWidth: 340

    signal accepted(string word, string prefix)
    signal dismissed()

    visible: items && items.length > 0
    width: Math.min(maxWidth, Math.max(220, (parent ? parent.width - 24 : 300)))
    height: Math.min(240, Math.max(28, (items ? items.length : 0) * 26 + 8))
    x: parent ? Math.max(6, Math.min(parent.width - width - 6, anchorX)) : anchorX
    y: {
        if (!parent) return anchorY;
        // Flip above cursor if near bottom edge of editor viewport
        if (anchorY + height + 8 > parent.height) {
            return Math.max(6, anchorY - height - 24);
        }
        return anchorY;
    }

    radius: theme.radiusCard
    color: theme.card
    border.width: 1
    border.color: theme.line
    clip: true
    z: 25

    function moveSelection(delta) {
        if (!items || items.length === 0) return;
        selectedIndex = (selectedIndex + delta + items.length) % items.length;
        listView.positionViewAtIndex(selectedIndex, ListView.Contain);
    }

    function acceptCurrent() {
        if (!items || items.length === 0 || selectedIndex < 0 || selectedIndex >= items.length) return;
        var item = items[selectedIndex];
        var word = item.word || item.label || "";
        if (word.length > 0) {
            accepted(word, activePrefix);
        }
    }

    function kindBadge(kind) {
        if (kind === "lsp") return "λ";
        if (kind === "kw") return "K";
        if (kind === "path") return "/";
        return "v";
    }

    function kindColor(kind) {
        if (kind === "lsp") return theme.accent;
        if (kind === "kw") return theme.tertiary;
        if (kind === "path") return theme.success;
        return theme.info;
    }

    onItemsChanged: {
        selectedIndex = 0;
        listView.positionViewAtBeginning();
    }

    ListView {
        id: listView
        anchors.fill: parent
        anchors.margins: 4
        clip: true
        spacing: 1
        model: root.items

        delegate: Rectangle {
            required property var modelData
            required property int index
            readonly property bool sel: index === root.selectedIndex
            width: ListView.view.width
            height: 25
            radius: root.theme.radiusControl - 1
            color: sel ? root.theme.accentSoft : (itemMouse.containsMouse ? root.theme.hover : "transparent")

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 6
                anchors.rightMargin: 8
                spacing: 7

                Rectangle {
                    width: 16
                    height: 16
                    radius: 3
                    color: root.theme.field

                    Text {
                        anchors.centerIn: parent
                        text: root.kindBadge(modelData.kind)
                        color: root.kindColor(modelData.kind)
                        font.family: root.theme.monoFont
                        font.pixelSize: 10
                        font.bold: true
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: modelData.label || modelData.word || ""
                    color: sel ? root.theme.accentFg : root.theme.fg
                    font.family: root.theme.monoFont
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }

                Text {
                    text: modelData.detail || ""
                    color: sel ? root.theme.accentFg : root.theme.fg3
                    opacity: sel ? 0.8 : 1.0
                    font.family: root.theme.uiFont
                    font.pixelSize: 10
                    elide: Text.ElideLeft
                }
            }

            MouseArea {
                id: itemMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: root.selectedIndex = index
                onClicked: {
                    root.selectedIndex = index;
                    root.acceptCurrent();
                }
            }
        }
    }
}
