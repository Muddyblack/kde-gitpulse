// The one place a semantic tone becomes a colour.
//
// Contract.js only ever emits tone names; nothing in the UI hard-codes a hex
// value, so the widget follows the user's colour scheme and Plasma 6 accent
// (including accent-from-wallpaper) for free.
import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid

QtObject {
    id: tones

    readonly property color positive: Kirigami.Theme.positiveTextColor
    readonly property color negative: Kirigami.Theme.negativeTextColor
    readonly property color neutral: Kirigami.Theme.neutralTextColor
    readonly property color muted: Kirigami.Theme.disabledTextColor

    // ── the rest of the shared theme contract ──────────────────────────────
    //
    // hyprland/Theme.qml's shape, so this doubles as the `theme` object every
    // package/contents/ui/shared/*.qml component expects — one interface,
    // two implementations, instead of the components themselves forking.
    readonly property color text: Kirigami.Theme.textColor
    readonly property color textDim: Kirigami.Theme.disabledTextColor
    readonly property color textFaint: Qt.rgba(Kirigami.Theme.disabledTextColor.r, Kirigami.Theme.disabledTextColor.g, Kirigami.Theme.disabledTextColor.b, 0.7)
    readonly property color line: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.12)
    readonly property color surface: Kirigami.Theme.backgroundColor
    /** A bar floating over a list: opaque, or the row under it reads through. */
    readonly property color raised: Kirigami.Theme.alternateBackgroundColor
    /**
     * The unfilled part of a bar, ring or heatmap cell.
     *
     * Derived from the text colour rather than being a hardcoded white wash —
     * the shared components used to paint rgba(1,1,1,0.07), which is invisible
     * on every light Plasma colour scheme.
     */
    readonly property color track: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.08)
    /** The edge of a button or a field. */
    readonly property color outline: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.26)
    readonly property int radiusSmall: Kirigami.Units.cornerRadius
    readonly property int spacing: Kirigami.Units.smallSpacing
    readonly property int spacingSmall: Math.round(Kirigami.Units.smallSpacing / 2)
    readonly property int shortDuration: Kirigami.Units.shortDuration
    readonly property int longDuration: Kirigami.Units.longDuration
    readonly property int fontSize: Kirigami.Theme.defaultFont.pixelSize
    readonly property int captionSize: Kirigami.Theme.smallFont.pixelSize
    readonly property int titleSize: Math.round(Kirigami.Theme.defaultFont.pixelSize * 1.35)
    /** Baseline for small chrome text (pills, captions) — tracks the user's
     *  actual font/DPI scale, unlike a component hardcoding a raw pixel size. */
    readonly property int smallFontSize: Math.round(Kirigami.Theme.smallFont.pixelSize * 0.82)

    /**
     * The system accent by default — including Plasma 6's accent-from-wallpaper
     * — with an opt-in override for people who want this one widget to differ.
     */
    readonly property color accent: Plasmoid.configuration.accentMode === "custom" && Plasmoid.configuration.customAccent !== "" ? Plasmoid.configuration.customAccent : Kirigami.Theme.highlightColor

    /** Relative luminance, for picking readable text on an arbitrary accent or tone. */
    function luminance(c) {
        var lin = function (v) {
            return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        };
        return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
    }

    /** Readable text on top of a filled accent block, whichever accent it is. */
    readonly property color accentText: tones.luminance(tones.accent) > 0.45 ? Qt.rgba(0.07, 0.08, 0.1, 1) : Qt.rgba(1, 1, 1, 1)

    function of(tone) {
        switch (tone) {
        case "positive":
            return tones.positive;
        case "negative":
            return tones.negative;
        case "neutral":
            return tones.neutral;
        case "accent":
            return tones.accent;
        default:
            return tones.muted;
        }
    }

    function onTone(tone) {
        var c = tones.of(tone);
        return tones.luminance(c) > 0.45 ? Qt.rgba(0.07, 0.08, 0.1, 1) : Qt.rgba(1, 1, 1, 1);
    }

    /** Same colour at low alpha, for pill and icon-circle backgrounds. */
    function wash(tone, alpha) {
        var c = tones.of(tone);
        return Qt.rgba(c.r, c.g, c.b, alpha === undefined ? 0.15 : alpha);
    }
}
