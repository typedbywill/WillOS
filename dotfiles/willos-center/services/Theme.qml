pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Paleta Material You gerada pelo Caelestia a partir do wallpaper.
// Recarrega sozinha quando o esquema muda.
Singleton {
    id: root

    property var scheme: ({})
    property bool light: false

    function col(name: string, fallback: string): color {
        const v = scheme[name];
        return v ? `#${v}` : fallback;
    }

    function alpha(c: color, a: real): color {
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    readonly property color background: col("background", "#0c0e12")
    readonly property color surface: col("surface", "#0c0e12")
    readonly property color surfaceContainerLowest: col("surfaceContainerLowest", "#000000")
    readonly property color surfaceContainerLow: col("surfaceContainerLow", "#111318")
    readonly property color surfaceContainer: col("surfaceContainer", "#161a1f")
    readonly property color surfaceContainerHigh: col("surfaceContainerHigh", "#1c2026")
    readonly property color surfaceContainerHighest: col("surfaceContainerHighest", "#22262d")
    readonly property color fg: col("onSurface", "#e2e5ef")
    readonly property color fgMuted: col("onSurfaceVariant", "#a7abb4")
    readonly property color inverseSurface: col("inverseSurface", "#f9f9fe")
    readonly property color outline: col("outline", "#71757e")
    readonly property color outlineVariant: col("outlineVariant", "#444850")
    readonly property color primary: col("primary", "#b1c8ec")
    readonly property color fgPrimary: col("onPrimary", "#2b415f")
    readonly property color primaryContainer: col("primaryContainer", "#3d5472")
    readonly property color fgPrimaryContainer: col("onPrimaryContainer", "#d5e4ff")
    readonly property color secondaryContainer: col("secondaryContainer", "#3c4758")
    readonly property color fgSecondaryContainer: col("onSecondaryContainer", "#d8e3f8")
    readonly property color tertiary: col("tertiary", "#d6bee4")
    readonly property color tertiaryContainer: col("tertiaryContainer", "#52405f")
    readonly property color fgTertiaryContainer: col("onTertiaryContainer", "#f1dbff")
    readonly property color error: col("error", "#ffb4ab")
    readonly property color fgError: col("onError", "#690005")
    readonly property color errorContainer: col("errorContainer", "#93000a")
    readonly property color fgErrorContainer: col("onErrorContainer", "#ffdad6")
    readonly property color success: col("success", "#9fd49a")

    readonly property string font: "SF Pro Display"
    readonly property string mono: "CaskaydiaCove Nerd Font"
    readonly property string icons: "Material Symbols Rounded"

    readonly property real radiusLarge: 28
    readonly property real radius: 20
    readonly property real radiusSmall: 12
    readonly property real spacing: 16

    readonly property int anim: 220
    readonly property int easing: Easing.OutCubic

    FileView {
        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/caelestia/scheme.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const data = JSON.parse(text());
                root.scheme = data.colours ?? {};
                root.light = data.mode === "light";
            } catch (e) {
                root.scheme = {};
                root.light = false;
            }
        }
    }
}
