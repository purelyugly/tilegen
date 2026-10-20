# TileGen

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Aseprite Extension](https://img.shields.io/badge/Aseprite-Extension-orange.svg)](https://www.aseprite.org/)

**TileGen** is an Aseprite extension that turns compact 5×3 templates (Autotiler-13 format) into complete **47-blob autotile tilesets** with a single click.

---

## Features

- **Generate from Any Active Layer:** Draw your terrain (e.g. wooden floor `wood_floor`, stone `stone_path`, dungeon wall `wall`) on any layer, and TileGen will compile it into `<layer_name>_tileset` in a new sprite (atlas 8×6, GameMaker-47 layout) ready for instant PNG export.
- **Built-in Guide Grid:** One click inserts an empty color-coded 5×3 guide showing exact positions of outer corners, border edges, center fill, and inner corners.
- **Live Map Preview:** Builds an editable preview sprite (`<name>_tilegen_preview.aseprite`, same folder as the source) with a real Tilemap layer (`Map - clearing`), scattered **Decals** layer, all atlas tiles (`Atlas 8x6`), and per-frame variant tilesets — edit the map tiles by hand, then re-update.
- **Tile size** picker (`Auto` detects `16px`–`64px` from canvas proportions or grid bounds).
- **Multilingual UI:** Seamless English and Russian localization with persistent preferences (defaults to English).

---

## Installation

1. Download the latest `TileGen.aseprite-extension` from the [Releases](https://github.com/davidaganov/tilegen/releases) page.
2. Double-click the file or install via Aseprite:
   - **Edit** → **Preferences** → **Extensions** → **Add Extension**.
3. Open **Edit** → **TileGen**.

---

## Quick Start

1. Open Aseprite and open the extension via **Edit** → **TileGen**.
2. Click **Insert grid 5×3** (or draw your own 5×3 terrain on any layer).
3. With your terrain layer active, choose the destination:
   - **New sprite (atlas 8×6):** instant exportable atlas sheet.
   - **Save to file:** saves the tileset sprite to the `.aseprite` path you pick.
4. Click **Build tileset**.
4. Click **Update preview** to generate the editable map preview sprite.
5. All actions are safe and support single-step **Undo / Redo** (`Ctrl+Z` / `Ctrl+Y`).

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

## Building from Source

To package the extension manually on Windows:

```powershell
.\build.ps1
```

Or compress using any ZIP archiver into `TileGen.aseprite-extension` containing:
- `package.json`
- `tilegen.lua`
- `core.lua`
- `presets/`
- `LICENSE`
- `README.md`

---

## Compatibility

- **Aseprite:** v1.3 or higher (tested with Lua API v1.3+).
- **Color Mode:** RGB.

---

## License

This project is licensed under the [MIT License](LICENSE).
