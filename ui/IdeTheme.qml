import QtQuick
import Quickshell
import Quickshell.Io

// Live Ryoku Linux system theme reader for NeoChud.
//
// Follows Ryoku's exact Scheme.qml resolution order so NeoChud mirrors the
// desktop's active theme automatically (wallpaper-follow, named theme, or live
// preview) in both dark and light mode:
//   1. $XDG_RUNTIME_DIR/ryoku-wall-preview.json  (live preview while picking)
//   2. shell.json -> themePalette                (fixed named system theme)
//   3. $XDG_CACHE_HOME/ryoku/colors.json         (wallpaper colors when followWallpaper != false)
//   4. Built-in warm Lithic fallback palette
Item {
    id: root
    visible: false

    property var previewRoles: ({})
    property var namedRoles: null
    property var wallRoles: ({})
    property bool followWallpaper: true
    property string themeSource: "fallback"

    signal themeReloaded()

    function usable(v) {
        return typeof v === "string" && /^#[0-9a-fA-F]{6}$/.test(v);
    }

    function role(key, fallback) {
        if (previewRoles && usable(previewRoles[key]))
            return previewRoles[key];
        if (namedRoles && usable(namedRoles[key]))
            return namedRoles[key];
        if (followWallpaper && wallRoles && usable(wallRoles[key]))
            return wallRoles[key];
        return fallback;
    }

    function isLightHex(hex) {
        var s = String(hex || "");
        if (!/^#[0-9a-fA-F]{6}$/.test(s)) return false;
        var r = parseInt(s.slice(1, 3), 16) / 255.0;
        var g = parseInt(s.slice(3, 5), 16) / 255.0;
        var b = parseInt(s.slice(5, 7), 16) / 255.0;
        return (0.2126 * r + 0.7152 * g + 0.0722 * b) > 0.55;
    }

    readonly property color resolvedSurface: role("surfaceContainerLow", role("surface", "#14100f"))
    readonly property bool isLight: isLightHex(resolvedSurface)

    // Layered surfaces (Lithic rule: side, page, card are distinct tones)
    readonly property color ground:     role("surfaceContainerLowest",  isLight ? "#ece7e5" : "#090505")
    readonly property color sidebar:    role("surfaceContainerLowest",  isLight ? "#e8e2e0" : "#0c0808")
    readonly property color page:       role("surfaceContainerLow",     isLight ? "#f8f4f2" : "#14100f")
    readonly property color card:       role("surfaceContainer",        isLight ? "#ffffff" : "#1e1616")
    readonly property color hover:      role("surfaceContainerHigh",    isLight ? "#eae4e2" : "#2a2221")
    readonly property color field:      role("surfaceContainerHighest", isLight ? "#ded7d4" : "#362c2b")

    // Borders & hairlines
    readonly property color line:       role("outlineVariant", isLight ? "#cbc2be" : "#4c3d3c")
    readonly property color lineSoft:   Qt.rgba(fg.r, fg.g, fg.b, isLight ? 0.12 : 0.10)
    readonly property color lineMuted:  role("outline", isLight ? "#7b706d" : "#9c8886")

    // Ink ramp
    readonly property color fg:         role("onSurface",        isLight ? "#211a19" : "#f0dddb")
    readonly property color fg2:        role("onSurfaceVariant", isLight ? "#524341" : "#d6c0bd")
    readonly property color fg3:        role("outline",          isLight ? "#7b706d" : "#9c8886")

    // Accent & semantic roles
    readonly property color accent:     role("primary",            isLight ? "#8f4a45" : "#fdb1ab")
    readonly property color accentInk:  role("onPrimary",          isLight ? "#ffffff" : "#4b1a17")
    readonly property color accentSoft: role("primaryContainer",   isLight ? "#ffdad6" : "#6a2f2b")
    readonly property color accentFg:   role("onPrimaryContainer", isLight ? "#3b0907" : "#fed9d5")
    readonly property color secondary:  role("secondary",          isLight ? "#775653" : "#e5bbb7")
    readonly property color tertiary:   role("tertiary",           isLight ? "#715b2e" : "#debf8a")
    readonly property color error:      role("error",              isLight ? "#ba1a1a" : "#fcb2a9")
    readonly property color errorSoft:  role("errorContainer",     isLight ? "#ffdad6" : "#810008")
    readonly property color success:    role("color2",             isLight ? "#3f6936" : "#a9cf9b")
    readonly property color info:       role("color12",            isLight ? "#375d8c" : "#9abce8")

    // Typography & geometry
    // Classic system monospace ("monospace") matches default terminal Neovim cleanly
    readonly property string uiFont:     "Geologica"
    readonly property string monoFont:   "monospace"
    readonly property int radiusPage:    10
    readonly property int radiusCard:    6
    readonly property int radiusControl: 4

    function modeColor(modeName) {
        var m = String(modeName || "NORMAL").toUpperCase();
        if (m.indexOf("INSERT") === 0) return success;
        if (m.indexOf("VISUAL") === 0 || m.indexOf("V-") === 0 || m.indexOf("SELECT") === 0) return tertiary;
        if (m.indexOf("REPLACE") === 0) return error;
        if (m.indexOf("COMMAND") === 0 || m.indexOf("EX") === 0) return secondary;
        if (m.indexOf("TERM") === 0) return info;
        return accent;
    }

    function updateSource() {
        if (previewRoles && Object.keys(previewRoles).length > 0)
            themeSource = "preview";
        else if (namedRoles && Object.keys(namedRoles).length > 0)
            themeSource = "shell.json:themePalette";
        else if (followWallpaper && wallRoles && Object.keys(wallRoles).length > 0)
            themeSource = "colors.json";
        else
            themeSource = "fallback";
    }

    function refreshAll() {
        refreshWall();
        refreshNamed();
        refreshMatch();
        refreshPreview();
        updateSource();
        themeReloaded();
    }

    function reload() {
        wallFile.reload();
        shellFile.reload();
        themeFile.reload();
        previewFile.reload();
    }

    function safeParse(txt) {
        if (!txt || txt.trim().length === 0) return null;
        try {
            var p = JSON.parse(txt);
            return (p && typeof p === "object") ? p : null;
        } catch (e) {
            return null;
        }
    }

    function refreshWall() {
        wallRoles = safeParse(wallFile.text()) || ({});
        updateSource();
    }

    function refreshNamed() {
        var o = safeParse(shellFile.text());
        namedRoles = (o && typeof o.themePalette === "object" && o.themePalette !== null) ? o.themePalette : null;
        updateSource();
    }

    function refreshMatch() {
        var o = safeParse(themeFile.text());
        followWallpaper = (o && typeof o.followWallpaper === "boolean") ? o.followWallpaper : true;
        updateSource();
    }

    function refreshPreview() {
        previewRoles = safeParse(previewFile.text()) || ({});
        updateSource();
    }

    FileView {
        id: wallFile
        path: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/ryoku/colors.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { root.refreshWall(); root.themeReloaded(); }
    }

    FileView {
        id: shellFile
        path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/ryoku/shell.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { root.refreshNamed(); root.themeReloaded(); }
    }

    FileView {
        id: themeFile
        path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/ryoku/theme.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { root.refreshMatch(); root.themeReloaded(); }
    }

    FileView {
        id: previewFile
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/dev/null") + "/ryoku-wall-preview.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { root.refreshPreview(); root.themeReloaded(); }
    }

    Component.onCompleted: {
        refreshWall();
        refreshNamed();
        refreshMatch();
        refreshPreview();
    }
}
