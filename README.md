# TileGen

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Aseprite Extension](https://img.shields.io/badge/Aseprite-Extension-orange.svg)](https://www.aseprite.org/)

**TileGen** is an Aseprite extension that turns compact 5×3 templates (Autotiler-13 format) into complete **47-blob autotile tilesets** and layered demo tilemaps with a single click.

---

## Features

- **Standard 47-Blob Atlas:** Generates an 8×6 canonical atlas with empty slot 0 and 47 valid corner/edge terrain masks.
- **Flexible Tile Sizes:** Supports `16px`, `24px`, `32px`, `48px`, and `64px` grid sizes.
- **5 Built-in Biomes:**
  - **Grass (Meadow):** Lush top-down meadow terrain.
  - **Cliff:** Elevated plateau with layered stone rock wall.
  - **Water:** Shoreline lake with calm water foam highlights.
  - **Dirt:** Meandering earthy trail with grass edge fringes.
  - **Road:** Cobblestone path with stone edging.
- **Clean Layer Hierarchy:** Automatically organizes output into separate groups:
  - `📁 Templates` (`grass_template`, `cliff_template`, etc.)
  - `📁 Tilesets` (`grass_tileset`, `cliff_tileset`, etc.)
  - `📁 Demo` (`grass_demo`, `cliff_demo`, etc.)
- **Multilingual UI:** Seamless English (`en`) and Russian (`ru`) switching with persistent preferences.

---

## Installation

1. Download `TileGen.aseprite-extension`.
2. Double-click the `.aseprite-extension` file or install it via Aseprite:
   - **Edit** → **Preferences** → **Extensions** → **Add Extension**.
3. Restart Aseprite or look for **Tilegen** in the top menu / **Edit** → **Tilegen**.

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

## Quick Start

1. Open Aseprite and run **Edit** → **Tilegen**.
2. Select your tile size (e.g. `32`).
3. Check the biomes you want to generate.
4. Click:
   - **Generate All** (`Сгенерировать всё`) — creates templates, compiles tilesets, and constructs a live multi-layer demo scene.
   - Or run individual steps: **Create Templates**, **Build Tilesets**, **Build Demo Scene**.

---

## License

This project is licensed under the [MIT License](LICENSE).
