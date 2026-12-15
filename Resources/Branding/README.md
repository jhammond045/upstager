# Upstager branding

Two warm spotlights cross on an empty stage framed by crimson curtains. The arc of footlights marks the boundary between what the audience sees and what stays backstage. At 16 and 32 px, the beams widen and four larger lamps replace seven so each light stays distinct.

## Palette

| Element | Hex values |
| --- | --- |
| Velvet backdrop and curtains | `#400510`, `#720819`, `#B5102D`, `#C11836` |
| Spotlight beams and overlap | `#FFFBE5`, `#FFF0B8`, `#FFD17D`, `#FFFFE8` |
| Stage floor and apron | `#FFCA61`, `#FF9737`, `#B54419`, `#390A16` |
| Footlights and glow | `#FFFFF2`, `#FFE177`, `#FF7828` |
| Wordmark | `#3A0F1C` |
| Menu templates | `#000000` with alpha |

## Assets

| Source | Export and use |
| --- | --- |
| [icon.svg](icon.svg) | App icon master for `png/icon_64.png`, `icon_128.png`, `icon_256.png`, `icon_512.png` and `icon_1024.png`. The 1024 × 1024 canvas includes a 100 px transparent margin around an 824 × 824 plate with 185 px corner radii. |
| [icon-small.svg](icon-small.svg) | Same plate for `png/icon_16.png` and `png/icon_32.png`. Use these rasters directly for the smallest icon slots. |
| [menubar.svg](menubar.svg) | Idle template for `png/menubar.png` (18 px) and `png/menubar@2x.png` (36 px). |
| [menubar-live.svg](menubar-live.svg) | Live template with a filled dot between the beams for `png/menubar-live.png` and `png/menubar-live@2x.png`. Let macOS tint both states. |
| [logo.svg](logo.svg) | Horizontal lockup for light backgrounds. [png/logo.png](png/logo.png) is 1200 × 320 px. The SVG contains a copy of the master artwork and custom letter outlines, with no external dependencies. |
| [png/preview-sheet.png](png/preview-sheet.png) | ImageMagick proof on light and dark backgrounds. The bottom row includes pixel enlargements and simulated menu-bar tints. |

The vector master follows concept 1. The original masked raster `icon-1024.png`, four generated studies in `concepts/`, and earlier flat treatment in `alt/` are kept for reference. The current app exports are in `png/`.

## Rebuild the transparent PNGs

Run from this directory with librsvg installed. If the master changes, update the embedded mark in `logo.svg` too.

```sh
mkdir -p png
for size in 16 32 64 128 256 512 1024; do
  source=icon.svg
  if [ "$size" -le 32 ]; then source=icon-small.svg; fi
  rsvg-convert -w "$size" "$source" -o "png/icon_$size.png"
done
for name in menubar menubar-live; do
  rsvg-convert -w 18 "$name.svg" -o "png/$name.png"
  rsvg-convert -w 36 "$name.svg" -o "png/$name@2x.png"
done
rsvg-convert -w 1200 logo.svg -o png/logo.png
```
