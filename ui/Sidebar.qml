import QtQuick
import QtQuick.Layouts

// VS Code-style Explorer + Outline/Buffers sidebar (`ground` plane).
// Supports creating files/folders, inline rename, context menu, and delete confirmation.
Rectangle {
    id: root

    required property var theme
    property string workspaceName: "Workspace"
    property string workspaceRoot: ""
    property string activeFilePath: ""
    property string activeTab: "explorer" // "explorer" | "outline" | "git"
    property var gitData: ({ isRepo: false, branch: "", ahead: 0, behind: 0, staged: [], unstaged: [], untracked: [], error: "" })

    property var dirCache: ({})
    property var expandedDirs: ({})
    property var flatTree: []
    property var outlineItems: []
    property var buffers: []
    property string filterText: ""

    // Inline create / rename state
    property string createMode: ""      // "" | "file" | "dir"
    property string createBaseDir: ""
    property string renamingPath: ""
    property var ctxTarget: null        // { name, path, rel, isDir }

    signal requestDir(string path)
    signal openFile(string path)
    signal gotoLine(int line)
    signal activateBuffer(int id)
    signal createNewFile(string path)
    signal createNewDir(string path)
    signal renamePath(string oldPath, string newPath)
    signal requestDelete(string path, string name, bool isDir)
    signal copyPath(string path)
    signal revealInRyoFiles(string path)
    signal refreshTree()
    signal gitRefresh()
    signal gitStage(string path)
    signal gitUnstage(string path)
    signal gitDiff(string path, bool staged)
    signal gitCommit(string message)
    signal gitPush()

    color: theme.ground

    function setDirEntries(path, entries) {
        var next = Object.assign({}, dirCache);
        next[path] = entries || [];
        dirCache = next;
        rebuildFlatTree();
    }

    function toggleDir(path) {
        var next = Object.assign({}, expandedDirs);
        var nowOpen = !Boolean(next[path]);
        next[path] = nowOpen;
        expandedDirs = next;
        if (nowOpen && !dirCache[path]) {
            requestDir(path);
        } else {
            rebuildFlatTree();
        }
    }

    function collapseAll() {
        var exp = {};
        if (workspaceRoot) exp[workspaceRoot] = true;
        expandedDirs = exp;
        rebuildFlatTree();
    }

    function resetRoot(path) {
        workspaceRoot = path;
        var exp = Object.assign({}, expandedDirs);
        exp[path] = true;
        expandedDirs = exp;
        dirCache = ({});
        for (var k in exp) {
            if (exp[k]) requestDir(k);
        }
    }

    function startNewFile(baseDir) {
        activeTab = "explorer";
        renamingPath = "";
        createBaseDir = baseDir || workspaceRoot;
        createMode = "file";
        if (createBaseDir && !expandedDirs[createBaseDir]) {
            var exp = Object.assign({}, expandedDirs);
            exp[createBaseDir] = true;
            expandedDirs = exp;
            requestDir(createBaseDir);
        }
        createInput.text = "";
        createInput.forceActiveFocus();
    }

    function startNewDir(baseDir) {
        activeTab = "explorer";
        renamingPath = "";
        createBaseDir = baseDir || workspaceRoot;
        createMode = "dir";
        createInput.text = "";
        createInput.forceActiveFocus();
    }

    function startRename(item) {
        if (!item) return;
        activeTab = "explorer";
        createMode = "";
        renamingPath = item.path;
        rebuildFlatTree();
    }

    function dirOf(p) {
        if (!p) return workspaceRoot;
        var i = p.lastIndexOf("/");
        return i > 0 ? p.slice(0, i) : workspaceRoot;
    }

    function relOf(p) {
        if (!workspaceRoot || !p) return p;
        if (p === workspaceRoot) return "";
        if (p.indexOf(workspaceRoot + "/") === 0) return p.slice(workspaceRoot.length + 1);
        return p;
    }

    function rebuildFlatTree() {
        if (!workspaceRoot) {
            flatTree = [];
            return;
        }
        var out = [];
        var q = filterText.trim().toLowerCase();

        function walk(dirPath, depth) {
            var list = dirCache[dirPath] || [];
            for (var i = 0; i < list.length; i++) {
                var e = list[i];
                var matches = q.length === 0 ||
                    e.name.toLowerCase().indexOf(q) >= 0 ||
                    (e.rel && e.rel.toLowerCase().indexOf(q) >= 0);
                var isOpen = Boolean(expandedDirs[e.path]);
                if (e.isDir) {
                    if (matches || isOpen || q.length > 0) {
                        out.push({
                            name: e.name, path: e.path, rel: e.rel,
                            isDir: true, depth: depth, expanded: isOpen, git: e.git || ""
                        });
                    }
                    if (isOpen) walk(e.path, depth + 1);
                } else if (matches) {
                    out.push({
                        name: e.name, path: e.path, rel: e.rel,
                        isDir: false, depth: depth, expanded: false, git: e.git || ""
                    });
                }
            }
        }

        walk(workspaceRoot, 0);
        flatTree = out;
    }

    onFilterTextChanged: rebuildFlatTree()

    function gitColor(flag) {
        if (flag === "U" || flag === "A") return theme.success;
        if (flag === "M") return theme.tertiary;
        if (flag === "D") return theme.error;
        return theme.fg3;
    }

    function commitCreate() {
        var raw = createInput.text.trim();
        if (raw.length === 0) {
            createMode = "";
            return;
        }
        var full = (createBaseDir && raw.charAt(0) !== "/") ? (createBaseDir + "/" + raw) : raw;
        if (createMode === "dir") root.createNewDir(full);
        else root.createNewFile(full);
        createInput.text = "";
        createMode = "";
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 10
        anchors.leftMargin: 10
        anchors.rightMargin: 8
        anchors.bottomMargin: 8
        spacing: 8

        // Workspace header + VS Code-style action toolbar
        RowLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: root.workspaceName
                color: root.theme.fg
                font.family: root.theme.uiFont
                font.pixelSize: 12
                font.bold: true
                elide: Text.ElideRight
            }

            Repeater {
                model: root.activeTab === "explorer" ? [
                    { id: "newFile",  glyph: "+F", tip: "New File" },
                    { id: "newDir",   glyph: "+D", tip: "New Folder" },
                    { id: "refresh",  glyph: "↻",  tip: "Refresh" },
                    { id: "collapse", glyph: "⊟",  tip: "Collapse All" }
                ] : []

                delegate: Rectangle {
                    required property var modelData
                    width: 22; height: 22
                    radius: root.theme.radiusControl
                    color: tbHov.containsMouse ? root.theme.hover : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: modelData.glyph
                        color: tbHov.containsMouse ? root.theme.fg : root.theme.fg3
                        font.family: root.theme.monoFont
                        font.pixelSize: 10
                    }
                    MouseArea {
                        id: tbHov
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (modelData.id === "newFile") root.startNewFile(root.workspaceRoot);
                            else if (modelData.id === "newDir") root.startNewDir(root.workspaceRoot);
                            else if (modelData.id === "refresh") root.refreshTree();
                            else if (modelData.id === "collapse") root.collapseAll();
                        }
                    }
                }
            }
        }

        // Segmented switch: Explorer / Outline
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            radius: root.theme.radiusControl
            color: root.theme.card

            RowLayout {
                anchors.fill: parent
                anchors.margins: 2
                spacing: 2

                Repeater {
                    model: [
                        { id: "explorer", label: "Explorer" },
                        { id: "outline",  label: "Outline" },
                        { id: "git",      label: "Git" }
                    ]

                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool sel: root.activeTab === modelData.id
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: root.theme.radiusControl - 1
                        color: sel ? root.theme.field : (tabHov.containsMouse ? root.theme.hover : "transparent")

                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            color: sel ? root.theme.fg : root.theme.fg3
                            font.family: root.theme.uiFont
                            font.pixelSize: 11
                            font.weight: sel ? Font.Medium : Font.Normal
                        }
                        MouseArea {
                            id: tabHov
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.activeTab = modelData.id;
                                if (modelData.id === "git") root.gitRefresh();
                            }
                        }
                    }
                }
            }
        }

        // Inline New File / New Folder box
        Rectangle {
            visible: root.activeTab === "explorer" && root.createMode.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            radius: root.theme.radiusControl
            color: root.theme.card
            border.width: 1
            border.color: root.theme.accent

            TextInput {
                id: createInput
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                color: root.theme.fg
                font.family: root.theme.monoFont
                font.pixelSize: 11
                clip: true

                Text {
                    visible: createInput.text.length === 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.createMode === "dir"
                        ? ("Folder in " + (root.relOf(root.createBaseDir) || "/"))
                        : ("File in " + (root.relOf(root.createBaseDir) || "/"))
                    color: root.theme.fg3
                    font.family: root.theme.monoFont
                    font.pixelSize: 10
                }
                Keys.onReturnPressed: root.commitCreate()
                Keys.onEscapePressed: {
                    createInput.text = "";
                    root.createMode = "";
                }
            }
        }

        // Filter box
        Rectangle {
            visible: root.activeTab === "explorer"
            Layout.fillWidth: true
            Layout.preferredHeight: 26
            radius: root.theme.radiusControl
            color: root.theme.card
            border.width: 1
            border.color: filterInput.activeFocus ? root.theme.accent : root.theme.lineSoft

            TextInput {
                id: filterInput
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                color: root.theme.fg
                font.family: root.theme.uiFont
                font.pixelSize: 11
                clip: true
                onTextChanged: root.filterText = text

                Text {
                    visible: filterInput.text.length === 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Filter files..."
                    color: root.theme.fg3
                    font.family: root.theme.uiFont
                    font.pixelSize: 11
                }
                Keys.onEscapePressed: {
                    filterInput.text = "";
                    filterInput.focus = false;
                }
            }
        }

        // EXPLORER LIST with hover actions, inline rename & right-click menu
        ListView {
            id: treeList
            visible: root.activeTab === "explorer"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 1
            model: root.flatTree

            delegate: Rectangle {
                id: rowItem
                required property var modelData
                readonly property bool isCurrent: !modelData.isDir && modelData.path === root.activeFilePath
                readonly property bool isRenaming: root.renamingPath === modelData.path
                width: ListView.view.width
                height: 25
                radius: root.theme.radiusControl
                color: isCurrent
                    ? root.theme.accentSoft
                    : (rowMouse.containsMouse ? root.theme.hover : "transparent")

                RowLayout {
                    visible: !rowItem.isRenaming
                    anchors.fill: parent
                    anchors.leftMargin: 6 + modelData.depth * 12
                    anchors.rightMargin: 6
                    spacing: 4

                    Text {
                        text: modelData.isDir ? (modelData.expanded ? "▾" : "▸") : "·"
                        color: modelData.isDir ? root.theme.fg2 : root.theme.fg3
                        font.pixelSize: 11
                        Layout.preferredWidth: 10
                    }

                    Text {
                        Layout.fillWidth: true
                        text: modelData.name
                        color: rowItem.isCurrent
                            ? root.theme.accentFg
                            : (modelData.isDir ? root.theme.fg : root.theme.fg2)
                        font.family: root.theme.uiFont
                        font.pixelSize: 12
                        font.weight: modelData.isDir ? Font.Medium : Font.Normal
                        elide: Text.ElideRight
                    }

                    // Hover quick actions (VS Code style)
                    Row {
                        visible: rowMouse.containsMouse
                        spacing: 2

                        Rectangle {
                            visible: modelData.isDir
                            width: 17; height: 17; radius: 3
                            color: addFileHov.containsMouse ? root.theme.field : "transparent"
                            Text { anchors.centerIn: parent; text: "+"; color: root.theme.fg2; font.pixelSize: 12 }
                            MouseArea {
                                id: addFileHov
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) { m.accepted = true; root.startNewFile(modelData.path); }
                            }
                        }
                        Rectangle {
                            width: 17; height: 17; radius: 3
                            color: renHov.containsMouse ? root.theme.field : "transparent"
                            Text { anchors.centerIn: parent; text: "✎"; color: root.theme.fg2; font.pixelSize: 10 }
                            MouseArea {
                                id: renHov
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) { m.accepted = true; root.startRename(modelData); }
                            }
                        }
                        Rectangle {
                            width: 17; height: 17; radius: 3
                            color: delHov.containsMouse ? root.theme.errorSoft : "transparent"
                            Text { anchors.centerIn: parent; text: "×"; color: root.theme.error; font.pixelSize: 12 }
                            MouseArea {
                                id: delHov
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: function(m) {
                                    m.accepted = true;
                                    root.requestDelete(modelData.path, modelData.name, modelData.isDir);
                                }
                            }
                        }
                    }

                    Text {
                        visible: !rowMouse.containsMouse && Boolean(modelData.git)
                        text: modelData.git
                        color: root.gitColor(modelData.git)
                        font.family: root.theme.monoFont
                        font.pixelSize: 10
                        font.bold: true
                    }
                }

                // Inline rename input
                TextInput {
                    visible: rowItem.isRenaming
                    anchors.fill: parent
                    anchors.leftMargin: 18 + modelData.depth * 12
                    anchors.rightMargin: 6
                    verticalAlignment: TextInput.AlignVCenter
                    color: root.theme.fg
                    font.family: root.theme.monoFont
                    font.pixelSize: 11
                    clip: true
                    text: modelData.name
                    onVisibleChanged: {
                        if (visible) {
                            text = modelData.name;
                            forceActiveFocus();
                            selectAll();
                        }
                    }
                    Keys.onReturnPressed: {
                        var nn = text.trim();
                        if (nn.length > 0 && nn !== modelData.name) {
                            var parentDir = root.dirOf(modelData.path);
                            root.renamePath(modelData.path, parentDir + "/" + nn);
                        }
                        root.renamingPath = "";
                    }
                    Keys.onEscapePressed: root.renamingPath = ""
                }

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    anchors.rightMargin: containsMouse ? (modelData.isDir ? 58 : 40) : 0
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function(mouse) {
                        if (rowItem.isRenaming) return;
                        if (mouse.button === Qt.RightButton) {
                            root.ctxTarget = modelData;
                            var pt = rowMouse.mapToItem(root, mouse.x, mouse.y);
                            ctxMenu.x = Math.min(root.width - ctxMenu.width - 4, Math.max(4, pt.x));
                            ctxMenu.y = Math.min(root.height - ctxMenu.height - 4, Math.max(4, pt.y));
                            ctxMenu.visible = true;
                            return;
                        }
                        ctxMenu.visible = false;
                        if (modelData.isDir) root.toggleDir(modelData.path);
                        else root.openFile(modelData.path);
                    }
                }
            }
        }

        // OUTLINE & OPEN BUFFERS
        ColumnLayout {
            visible: root.activeTab === "outline"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            Text {
                text: "SYMBOLS"
                color: root.theme.fg3
                font.family: root.theme.uiFont
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 0.8
            }

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 1
                model: root.outlineItems

                delegate: Rectangle {
                    required property var modelData
                    width: ListView.view.width
                    height: 24
                    radius: root.theme.radiusControl
                    color: symHov.containsMouse ? root.theme.hover : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 8
                        spacing: 6

                        Text {
                            text: modelData.kind === "class" ? "C" : (modelData.kind === "heading" ? "H" : (modelData.kind === "prop" ? "P" : "f"))
                            color: modelData.kind === "class" ? root.theme.tertiary : root.theme.accent
                            font.family: root.theme.monoFont
                            font.pixelSize: 10
                            font.bold: true
                            Layout.preferredWidth: 12
                        }
                        Text {
                            Layout.fillWidth: true
                            text: modelData.name
                            color: root.theme.fg2
                            font.family: root.theme.monoFont
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                        Text {
                            text: ":" + modelData.line
                            color: root.theme.fg3
                            font.family: root.theme.monoFont
                            font.pixelSize: 10
                        }
                    }
                    MouseArea {
                        id: symHov
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.gotoLine(modelData.line)
                    }
                }
            }

            Text {
                visible: root.outlineItems.length === 0
                text: "No symbols detected in current buffer."
                color: root.theme.fg3
                font.family: root.theme.uiFont
                font.pixelSize: 11
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: root.theme.lineSoft }

            Text {
                text: "OPEN BUFFERS"
                color: root.theme.fg3
                font.family: root.theme.uiFont
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 0.8
            }

            ListView {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(160, Math.max(28, root.buffers.length * 25))
                clip: true
                spacing: 1
                model: root.buffers

                delegate: Rectangle {
                    required property var modelData
                    width: ListView.view.width
                    height: 24
                    radius: root.theme.radiusControl
                    color: modelData.active ? root.theme.accentSoft : (bufHov.containsMouse ? root.theme.hover : "transparent")

                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 8
                        verticalAlignment: Text.AlignVCenter
                        text: modelData.name + (modelData.modified ? " ●" : "")
                        color: modelData.active ? root.theme.accentFg : root.theme.fg2
                        font.family: root.theme.uiFont
                        font.pixelSize: 11
                        elide: Text.ElideMiddle
                    }
                    MouseArea {
                        id: bufHov
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.activateBuffer(modelData.id)
                    }
                }
            }
        }
        // GIT PANEL
        GitPanel {
            visible: root.activeTab === "git"
            Layout.fillWidth: true
            Layout.fillHeight: true
            theme: root.theme
            gitData: root.gitData
            onRefreshGit: root.gitRefresh()
            onStagePath: p => root.gitStage(p)
            onUnstagePath: p => root.gitUnstage(p)
            onViewDiff: (p, staged) => root.gitDiff(p, staged)
            onCommitChanges: msg => root.gitCommit(msg)
            onRequestPush: root.gitPush()
            onOpenFile: p => root.openFile(p)
        }
    }

    // Dismiss right-click menu on outside click
    MouseArea {
        anchors.fill: parent
        visible: ctxMenu.visible
        z: 49
        onClicked: ctxMenu.visible = false
    }

    // VS Code-style Explorer context menu
    Rectangle {
        id: ctxMenu
        visible: false
        width: 170
        height: ctxCol.implicitHeight + 10
        radius: root.theme.radiusCard
        color: root.theme.card
        border.width: 1
        border.color: root.theme.line
        z: 50

        Column {
            id: ctxCol
            anchors.fill: parent
            anchors.margins: 5
            spacing: 2

            Repeater {
                model: [
                    { id: "newFile", label: "New File..." },
                    { id: "newDir",  label: "New Folder..." },
                    { id: "rename",  label: "Rename" },
                    { id: "delete",  label: "Delete", danger: true },
                    { id: "reveal",  label: "Reveal in RyoFiles" },
                    { id: "copy",    label: "Copy Path" },
                    { id: "refresh", label: "Refresh" }
                ]

                delegate: Rectangle {
                    required property var modelData
                    width: ctxCol.width
                    height: 25
                    radius: root.theme.radiusControl
                    color: cItemHov.containsMouse ? (modelData.danger ? root.theme.errorSoft : root.theme.hover) : "transparent"

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        text: modelData.label
                        color: modelData.danger ? root.theme.error : (cItemHov.containsMouse ? root.theme.fg : root.theme.fg2)
                        font.family: root.theme.uiFont
                        font.pixelSize: 11
                    }
                    MouseArea {
                        id: cItemHov
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var tgt = root.ctxTarget;
                            ctxMenu.visible = false;
                            if (!tgt) return;
                            var base = tgt.isDir ? tgt.path : root.dirOf(tgt.path);
                            if (modelData.id === "newFile") root.startNewFile(base);
                            else if (modelData.id === "newDir") root.startNewDir(base);
                            else if (modelData.id === "rename") root.startRename(tgt);
                            else if (modelData.id === "delete") root.requestDelete(tgt.path, tgt.name, tgt.isDir);
                            else if (modelData.id === "reveal") root.revealInRyoFiles(tgt.path);
                            else if (modelData.id === "copy") root.copyPath(tgt.path);
                            else if (modelData.id === "refresh") root.refreshTree();
                        }
                    }
                }
            }
        }
    }
}
