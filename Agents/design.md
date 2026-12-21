# FLUX desktop design guide

Use this guide when building or updating FLUX desktop screens in Qt Quick. The [episode and season drawer](../qml/components/EpisodesPanel.qml) is the visual reference. Follow the same pattern for pickers, settings, menus, and other text lists. Keep poster grids and cinematic artwork in their existing formats.

## The episode list pattern

Place rows directly on a shared dark surface. Align labels along one left edge. Let whitespace separate groups and reserve the strongest contrast for the current choice. The whole row is clickable.

| State | Row background | Label | Weight |
| --- | --- | --- | --- |
| Default | Transparent | `#CCCCCC` | Normal |
| Watched | Transparent | `#909090` | Normal |
| Hover | `#1D1D1D` | `#FFFFFF` | Normal |
| Selected or playing | `#252525` | `#FFFFFF` | DemiBold |

Selection takes priority over hover. Hover takes priority over watched styling. Keep the highlight when the pointer leaves. Animate background color over 120 ms without moving or scaling the row.

- Use full-width, square-edged rows with zero spacing. Omit outlines, dividers, shadows, and individual card backgrounds.
- Use 56 px rows and 16 px labels for episodes and seasons. In compact audio and subtitle menus, use 46 px rows and 15 px labels. Settings navigation uses 52 px rows.
- Vertically center the label with 14 px left padding and 16 px right padding. Reserve 48 px on the right when a trailing icon is present.
- Keep episode titles on one line. Use `Text.ElideMiddle` so the show name and episode code both survive truncation. Keep the existing title formatter and normalization preference.
- Show one quiet indicator when useful. Use an 18 px speaker for the playing episode or a 16 px check for a selected track. Omit separate episode numbers, file sizes, and status badges.
- Keep keyboard focus visible and preserve existing shortcuts, scrolling, tooltips, and selection handlers.

## Surfaces and headings

Use black (`#000000`) for the page canvas, `#121212` for a solid sidebar, and `#F5121212` for a player drawer or popup. Qt reads eight-digit colors as `#AARRGGBB`. The episode drawer uses a `#66000000` scrim over the video.

Use the app font. Set drawer titles in 17 px bold white and supporting counts in 12 px muted text. Give headings about 20 px of horizontal inset. Place a disclosure chevron 6 px after the title when more choices are available. Hide it for a single choice.

For a settings page, use a 22 px bold page heading, 17 px semibold section headings, 15 px setting labels, and 13 px muted descriptions. Allow descriptions to wrap. Align controls on the right and keep related settings together without boxed sections.

## Accent and shape

| Element | Treatment |
| --- | --- |
| List selection | Neutral gray highlight with white text. Keep lavender out of selected rows and borders. |
| Primary settings action, enabled switch, navigation underline | `#5B4FD6`. Use white action labels and white switch knobs. |
| Status text on a dark surface | `Theme.accent` (`#A29AFF`) for readability. Keep success dots green and errors red. |
| Settings switch | 42 × 22 px rounded track, 16 px circular knob, 3 px inset. Off track is `#414141`. |
| Media Server controls | Rounded selector and test buttons. Individual latency buttons use `#383838`. |
| Player controls | Bare Back and Play/Pause icons, circular seek handle, rounded time preview. |

Keep rounding local to these controls. Preserve sharp corners on rows, panels, and posters. Reuse [Theme.js](../qml/components/Theme.js) when a matching token exists. Avoid changing global colors to style one screen.

## Reusable QML row

This delegate expects a model with a `name` field. Bind the list's `currentIndex` to the selected item and connect `onActivated` to the existing selection handler. For playback, derive the playing state from the player so browsing another season leaves playback unchanged.

```qml
import QtQuick
import QtQuick.Controls

ItemDelegate {
    id: row
    required property var modelData
    required property int index
    signal activated(int rowIndex)

    width: ListView.view.width
    height: 56
    padding: 0
    leftPadding: 14
    rightPadding: 16
    hoverEnabled: true
    text: modelData.name
    onClicked: activated(index)

    background: Rectangle {
        color: row.ListView.isCurrentItem ? "#252525"
             : row.hovered || row.visualFocus ? "#1D1D1D" : "transparent"
        Behavior on color { ColorAnimation { duration: 120 } }
    }
    contentItem: Text {
        text: row.text
        color: row.ListView.isCurrentItem || row.hovered || row.visualFocus
               ? "#FFFFFF" : "#CCCCCC"
        font.pixelSize: 16
        font.weight: row.ListView.isCurrentItem ? Font.DemiBold : Font.Normal
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideMiddle
    }
}
```

## References for future changes

- [EpisodesPanel.qml](../qml/components/EpisodesPanel.qml) covers row states, season selection, and the playing indicator.
- [PlaybackControls.qml](../qml/components/PlaybackControls.qml) covers compact track lists, subtitle delay, and seek controls.
- [PlayerView.qml](../qml/PlayerView.qml) covers media details and borderless playback icons.
- [SettingsPage.qml](../qml/SettingsPage.qml) covers sidebar navigation, settings rows, switches, and action colors.

When applying this style, preserve the screen's behavior. Account for long labels, empty lists, disabled actions, loading, and errors. Keep the selected item distinguishable from a hovered neighbor even without accent color.
