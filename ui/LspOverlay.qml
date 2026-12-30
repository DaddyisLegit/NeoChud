import QtQuick
import QtQuick.Layouts

// Overlay for LSP Hover documentation and Go-to-Definition / Find References pickers.
Rectangle {
    id: root

    required property var theme
    property string mode: "hover" // "hover" | "locations"
    property string titleText: ""
    property string hoverText: ""
    property var locations: []
    property int selectedIndex: 0

    signal locationSelected(string path, int line, int col)
    signal dismissed()

    color: Qt.rgba(0, 0, 0, 0.42)
    z: 35

    function showHover(symbol, text) {
        mode = "hover";
        titleText = symbol ? ("Hover: " + symbol) : "Documentation";
        hoverText = text || "";
        visible = true;
        root.forceActiveFocus();
    }

    function showLocations(title, items) {
        mode = "locations";
        titleText = title || "Locations";
        locations = items || [];
        selectedIndex = 0;
        visible = true;
        root.forceActiveFocus();
    }

    function close() {
        visible = false;
        dismissed();
    }

    Keys.onEscapePressed: root.close()
    Keys.onDownPressed: {
        if (mode === "locations" && locations.length > 0) {
            selectedIndex = (selectedIndex + 1) % locations.length;
            locList.positionViewAtIndex(selectedIndex, ListView.Contain);
        }
    }
    Keys.onUpPressed: {
        if (mode === "locations" && locations.length > 0) {
            selectedIndex = (selectedIndex - 1 + locations.length) % locations.length;
            locList.positionViewAtIndex(selectedIndex, ListView.Contain);
        }
    }
    Keys.onReturnPressed: {
        if (mode === "locations" && locations.length > 0 && selectedIndex < locations.length) {
            var it = locations[selectedIndex];
            close();
            locationSelected(it.path, it.line, it.col || 1);
        }
    }

    MouseArea { anchors.fill: parent; onClicked: root.close() }

    Rectangle {
        width: Math.min(680, parent.width - 72)
        height: root.mode === "hover" ? Math.min(420, Math.max(150, hTxt.implicitHeight + 90)) : Math.min(460, 84 + Math.max(1, root.locations.length) * 42)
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
                Text {
                    Layout.fillWidth: true
                    text: root.titleText
                    color: root.theme.fg
                    font.family: root.theme.uiFont
                    font.pixelSize: 13
                    font.bold: true
                }
                Rectangle {
                    width: 24; height: 24; radius: 5; color: xHov.containsMouse ? root.theme.hover : "transparent"
                    Text { anchors.centerIn: parent; text: "×"; color: root.theme.fg2; font.pixelSize: 16 }
                    MouseArea { id: xHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.close() }
                }
            }

            Flickable {
                visible: root.mode === "hover"
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentHeight: hTxt.implicitHeight
                clip: true

                Text {
                    id: hTxt
                    width: parent.width
                    text: root.hoverText
                    color: root.theme.fg2
                    font.family: root.theme.monoFont
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                }
            }

            ListView {
                id: locList
                visible: root.mode === "locations"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                model: root.locations

                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    readonly property bool sel: index === root.selectedIndex
                    width: ListView.view.width
                    height: 40
                    radius: 6
                    color: sel ? root.theme.accentSoft : (lHov.containsMouse ? root.theme.hover : root.theme.page)

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        anchors.topMargin: 4
                        anchors.bottomMargin: 4
                        spacing: 1

                        Text {
                            text: modelData.rel + ":" + modelData.line + ":" + (modelData.col || 1)
                            color: sel ? root.theme.accentFg : root.theme.accent
                            font.family: root.theme.monoFont
                            font.pixelSize: 10
                            font.bold: true
                        }
                        Text {
                            Layout.fillWidth: true
                            text: modelData.text || ""
                            color: sel ? root.theme.accentFg : root.theme.fg2
                            font.family: root.theme.monoFont
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        id: lHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onEntered: root.selectedIndex = index
                        onClicked: {
                            root.close();
                            root.locationSelected(modelData.path, modelData.line, modelData.col || 1);
                        }
                    }
                }
            }
        }
    }
}
