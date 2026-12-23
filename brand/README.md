# Saibar brand

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="logo-dark.svg">
  <img src="logo-light.svg" alt="Saibar سيبار" width="420">
</picture>

On Gulf pearling boats the *saib* (سيب) held the diver's rope and pulled them up
when they tugged. Saibar does that for your AI agents, from the bar at the top of
your screen. Its pet is Dana (دانة), a precious pearl.

## Files

| File | Use it for |
|---|---|
| `logo-light.svg`, `logo-dark.svg` | The main logo: icon and name, on light or dark backgrounds |
| `wordmark-light.svg`, `wordmark-dark.svg` | The name alone, where the icon is already shown |
| `icon.svg` | The app icon |
| `menu-bar.svg` | The menu bar icon. One color only: macOS colors it |
| `social-preview.html` | The card shown when the repository is linked. Edit the text, then render it at 1280 × 640 |
| `png/` | PNG copies of all of the above, for places that don't take SVG |

To change the icons or logos, edit the SVG files, then run `swift scripts/make-icon.swift`
from the project folder. It remakes the app's icons and the PNG copies.

## Colors

| Name | Hex | Where |
|---|---|---|
| Bahrain red | `#E0213A` to `#B00D22` | Icon background, social preview |
| Flag white | `#FFFFFF` | The zigzag edge |
| Notch black | `#08090B` | The notch |
| Pearl | `#FFFFFF` to `#D3B9D6` | Dana, and the dots in سيبار |
| Shell pink | `#FFD9CF` to `#E79BAC` | Dana's shell |
| Deep sea | `#0C3038` | The name on light backgrounds |
| Lagoon | `#73DBD1` | Highlights in the app, like the next prayer |

## Type

- **Logo:** Baloo Bhaijaan 2, Bold, by Ek Type, under the SIL Open Font License. The
  logo files already contain the letters as shapes, so the font isn't needed to use them.
- **App:** the Mac's own font, SF Pro.

## Writing the name

- **Saibar** in English and **سيبار** in Arabic. Not "SaiBar", "Sai Bar" or "SAIBAR".
- The pet is **Dana** (دانة).
- Don't call the app a "Dynamic Island", which is Apple's name for an iPhone feature.

## Using the logo

- Leave space around it, at least as wide as the notch in the icon is tall.
- Use the light version on light backgrounds and the dark version on dark ones.
- Don't stretch it, recolor it, add effects or move its parts around.
- Below 32 pixels, use the icon without the name.
