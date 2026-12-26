.pragma library

// ============================================================================
// FLUX design tokens
// Imported everywhere as:  import "Theme.js" as Theme   (or "components/Theme.js")
// ============================================================================

// Black canvas, with progressively lighter surfaces for controls and menus.
var bg           = "#000000"
var bgRaised     = "#09090B"
var surface      = "#101013"
var surfaceHi    = "#1B1B20"
var surfaceHover = "#24242B"
var surfaceTop   = "#2E2E37"
var border       = "#29292F"
var borderHi     = "#52525F"
var borderHover  = "#777787"
var overlay      = "#F208080A"

var text         = "#F7F7FA"
var textDim      = "#BDBDC8"
var textMute     = "#9898A6"

// Brighter accents for text and focus, deeper fills behind white labels.
var accent        = "#A29AFF"
var accentHover   = "#C1BBFF"
var accentSoft    = "#269B90FF"
var accentRing    = "#B39B90FF"
var primary       = "#5949D8"
var primaryHover  = "#6857E2"
var primaryPressed = "#4535B4"
var secondary     = "#1C1C22"
var secondaryHover = "#2B2B34"
var secondaryPressed = "#131317"

var success       = "#50D89A"
var warning       = "#FFC463"
var danger        = "#FF7686"
var dangerFill    = "#B52540"
var dangerHover   = "#CB304B"
var dangerPressed = "#941C33"

// Search uses softer borders and headings across the dense filter grid.
var searchSurface = "#0D0D10"
var searchBorder = "#1C1C22"
var searchHeading = "#D3D2DE"

// ---- Typography --------------------------------------------------------------
var fontFamily = "Segoe UI"
var monoFamily = "Consolas"

// ---- Poster palette ----------------------------------------------------------
// [top, bottom] pairs. Rich, deep tones so generated poster art always looks
// cinematic. A title always maps to the same pair.
var posterPalette = [
    ["#8A1C2B", "#16070B"],
    ["#1F3A6E", "#070B16"],
    ["#4B2380", "#0C0716"],
    ["#0E5A57", "#041211"],
    ["#8A4B14", "#150B04"],
    ["#7A1F5C", "#14060F"],
    ["#1B5E86", "#06111A"],
    ["#6B6A12", "#121105"],
    ["#2C6B2A", "#08130A"],
    ["#8C2A3F", "#150810"],
    ["#3A3F9E", "#0A0B1A"],
    ["#A0521C", "#180B04"]
]

// ---- Helpers -----------------------------------------------------------------

// Deterministic string hash (Java-style), always a non-negative integer.
function hash(str) {
    var h = 0
    var s = str ? String(str) : ""
    for (var i = 0; i < s.length; i++) {
        h = ((h << 5) - h + s.charCodeAt(i)) | 0
    }
    return Math.abs(h)
}

function paletteIndex(key) {
    return hash(key) % posterPalette.length
}

// Tiles include 7 px on each side, so adjacent tiles already have a 14 px gutter.
var posterInset = 7
function posterColumns(width) { return Math.max(2, Math.floor(width / 160)) }
function posterWidth(width) { return Math.floor(width / posterColumns(width)) }
function posterHeight(width) { return Math.round(posterWidth(width) * 1.5) }

function posterTop(key) {
    return posterPalette[paletteIndex(key)][0]
}

// Which of the 6 decorative poster compositions this title gets (stable per title)
function posterStyle(key) {
    return Math.floor(hash(String(key) + "#") / 7) % 6
}

function posterBottom(key) {
    return posterPalette[paletteIndex(key)][1]
}

// "#RRGGBB" + alpha(0..1)  ->  "#AARRGGBB"
function alpha(hex, a) {
    var h = String(hex).replace("#", "")
    if (h.length === 8) h = h.substring(2)
    var v = Math.round(Math.max(0, Math.min(1, a)) * 255).toString(16)
    if (v.length < 2) v = "0" + v
    return "#" + v + h
}

function clamp(v, lo, hi) {
    return Math.max(lo, Math.min(hi, v))
}

// QML color -> CSS rgba() string (for Canvas 2D contexts)
function css(c) {
    return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + ","
           + Math.round(c.b * 255) + "," + c.a + ")"
}

// milliseconds -> "m:ss" or "h:mm:ss"
function formatTime(ms) {
    if (!ms || ms < 0 || isNaN(ms)) ms = 0
    var total = Math.floor(ms / 1000)
    var h = Math.floor(total / 3600)
    var m = Math.floor((total % 3600) / 60)
    var s = total % 60
    var mm = (m < 10 ? "0" : "") + m
    var ss = (s < 10 ? "0" : "") + s
    return h > 0 ? (h + ":" + mm + ":" + ss) : (mm + ":" + ss)
}

// Video dimensions -> badge label ("4K", "1080p", ...)
function qualityLabel(w, h) {
    if (!w || w <= 0) return ""
    if (w >= 3200 || h >= 2000) return "4K"
    if (w >= 2400 || h >= 1400) return "1440p"
    if (w >= 1800 || h >= 1000) return "1080p"
    if (w >= 1200 || h >= 700)  return "720p"
    return "SD"
}
