# Art

Drawings of Dana's items and the settings icons, as SVG. `swift scripts/make-art.swift`
turns them into `Sources/Saibar/Art.swift`, so the app has no resource files to load.
Run it after any change here.

## `dana/`: things Dana wears

Each item is one or more layers named `<item>-<layer>.svg`, using the item's `id`
from `DanaItem.all` in `Wardrobe.swift`:

| Layer | Drawn | Moves with |
|---|---|---|
| `back` | behind the shell | nothing |
| `crest` | on top of the shell | the shell opening and closing |
| `face` | over the pearl | the pearl, and hidden when the shell is closed |
| `front` | in front of everything | nothing |

Every layer uses `viewBox="-26 -24 252 240"`, the same grid as Dana: the pearl's
center is at (100, 106) with a radius of 38, and the shell's bottom is at about
y = 170. Copy an existing layer to start. Friends stand on Dana's left, from x = -26
to about 40.

Special days use the same layers, named after the day: `national`, `ramadan` and
`eid`. Items Dana wears by herself are `phones` (music), `hourglass` (timer) and
`nightcap` (after midnight).

Keep drawings to plain shapes, gradients and text. They are drawn by macOS's own
SVG support, which ignores filters, masks and CSS.

## `icons/`: settings icons

40 × 40 rounded tiles: a two-color gradient, a soft shine on top, and a white
line drawing with a 2 px stroke. Copy one and change its colors and drawing.
