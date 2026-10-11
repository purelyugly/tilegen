# TileGen

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Aseprite Extension](https://img.shields.io/badge/Aseprite-Extension-orange.svg)](https://www.aseprite.org/)

**TileGen** is an Aseprite extension that turns compact 5×3 templates (Autotiler-13 format) into complete **47-blob autotile tilesets** with a single click.

---

## Features

- **Generate from Any Active Layer:** Draw your terrain (e.g. wooden floor `wood_floor`, stone `stone_path`, dungeon wall `wall`) on any layer, and TileGen will compile it into `<layer_name>_tileset`.
- **Target Destination:**
  - **New Sprite (Atlas 8×6):** Creates a clean 8×6 sprite sheet with standard GameMaker-47 layout, ready for instant PNG export.
  - **Current Sprite:** Embeds the tileset as a Tilemap layer under the `Tilesets` group.
- **Template Presets as an Option:**
  - **Empty Guide Grid (5×3):** Color-coded technical guide showing exact positions of outer corners, border edges, center fill, and inner corners.
  - **Biomes:** Ready-to-use canonical presets for Grass (Meadow), Cliff, Water, Dirt, and Road.
  - **Create All 5 Types:** 1-click batch creation of all 5 template types.
- **Auto Tile Size Detection:** Automatically detects tile sizes (`16px`, `24px`, `32px`, `48px`, `64px`) from canvas proportions or grid bounds.
- **Multilingual UI:** Seamless English (`en`) and Russian (`ru`) localization with persistent preferences (defaults to English).

---

## Installation

1. Download `TileGen.aseprite-extension`.
2. Double-click the file or install via Aseprite:
   - **Edit** → **Preferences** → **Extensions** → **Add Extension**.
3. Open **Edit** → **Tilegen**.

---

## 5×3 Template Layout

Each template occupies 5 columns × 3 rows of your selected tile size:

```text
 col:    0        1        2        3        4
row 0: [outer]  [edgeH]  [outer]  [inner]  [inner]
row 1: [edgeV]  [fill]   [edgeV]  [inner]  [inner]
row 2: [outer]  [edgeH]  [outer]  [unused] [unused]
```

- **outer:** Outer corners of the 3×3 island.
- **edgeH / edgeV:** Horizontal and vertical border edges.
- **fill:** Solid terrain center.
- **inner:** Four inner corner quarters (2×2 block in top-right).
- **unused:** Reserved slots (not sampled by generator).

---

## License

This project is licensed under the [MIT License](LICENSE).
