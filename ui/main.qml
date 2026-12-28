import QtQuick 2.15
import QtQuick.Controls 2.15

ApplicationWindow {
    id: appWindow
    width: 1000
    height: 700
    visible: true
    title: "Ryoku Neovim IDE"
    color: "#1e1e1e"

    // Ensure the window grabs keyboard focus immediately
    Component.onCompleted: {
        appWindow.requestActivate()
        editorInput.forceActiveFocus()
    }

    Rectangle {
        anchors.fill: parent
        color: "#1e1e1e"

        // Status bar at the bottom
        Rectangle {
            id: myStatusBar
            height: 30
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            color: "#007acc"

            Text {
                anchors.centerIn: parent
                text: "NORMAL | ryoku-neovim-ide | Connected to Neovim Socket"
                color: "white"
                font.pixelSize: 13
            }
        }

        // Sidebar on the left
        Rectangle {
            id: mySidebar
            width: 220
            anchors.top: parent.top
            anchors.bottom: myStatusBar.top
            anchors.left: parent.left
            color: "#252526"

            Column {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 10

                Text {
                    text: "EXPLORER"
                    color: "#bbbbbb"
                    font.bold: true
                    font.pixelSize: 11
                }
                Text {
                    text: "📁 Radioactive/Linux_Stuff"
                    color: "#cccccc"
                    font.pixelSize: 12
                }
                Text {
                    text: "   📄 src/ui/main.qml"
                    color: "#ce9178"
                    font.pixelSize: 12
                }
            }
        }

        // Center Area: Interactive Editor View
        Rectangle {
            anchors.top: parent.top
            anchors.bottom: myStatusBar.top
            anchors.left: mySidebar.right
            anchors.right: parent.right
            color: "#1e1e1e"

            // Hidden or visible text input to capture typing directly inside the window
            TextInput {
                id: editorInput
                anchors.fill: parent
                anchors.margins: 20
                color: "#dcdcaa"
                font.family: "Monospace"
                font.pixelSize: 14
                focus: true
                wrapMode: TextInput.Wrap
                text: "// Start typing here... Your keystrokes are captured in the Ryoku IDE window.
// Connected to Neovim backend socket at
/tmp/ryoku-neovim-ide.sock"

                Keys.onPressed: function(event) {
                    // Here you can capture special keys or forward them to Neovim via RPC
                    console.log("Key pressed: " + event.text)
                }
            }
        }
    }
}
