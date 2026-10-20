-- TileGen 47-blob generator.
-- Template layout (5x3) and GameMaker-47 atlas layout mirror autotiler-main (MIT).

local core = {}

local N, E, S, W = 1, 4, 16, 64
local CORNERS = { "TL", "TR", "BL", "BR" }
local INNER = {
  TL = { tx = 4, ty = 1 }, TR = { tx = 3, ty = 1 },
  BL = { tx = 4, ty = 0 }, BR = { tx = 3, ty = 0 },
}
local TEMPLATE_CELLS = {
  { "outer", "edgeH", "outer", "inner", "inner" },
  { "edgeV", "fill", "edgeV", "inner", "inner" },
  { "outer", "edgeH", "outer", "unused", "unused" },
}
local TEMPLATE_COLORS = {
  outer = { 230, 57, 70 }, edgeH = { 69, 123, 255 }, edgeV = { 67, 176, 42 },
  inner = { 255, 214, 0 }, fill = { 255, 255, 255 }, unused = { 128, 128, 128 },
}

local PRESETS = {
  blank = "blank",
  guide = "guide",
  grass = "grass",
  cliff = "cliff",
  water = "water",
  dirt = "dirt",
  road = "road",
}

local REFERENCE_FILES = {
  grass = "grass-template-32px.png",
  cliff = "cliff-template-32px.png",
  water = "water-template-32px.png",
  dirt = "dirt-template-32px.png",
  ["dirt-on-grass"] = "dirt-template-32px.png",
  road = "road-template-32px.png",
}

local REFERENCE_PATHS = {}

local LAYOUT_GRID = {
  { -1, 255, 127, 253, 125, 247, 119, 245 },
  { 117, 223, 95, 221, 93, 215, 87, 213 },
  { 85, 31, 29, 23, 21, 124, 116, 92 },
  { 84, 241, 209, 113, 81, 199, 71, 197 },
  { 69, 17, 68, 28, 20, 112, 80, 193 },
  { 65, 7, 5, 16, 4, 1, 64, 0 },
}

core.PRESETS = PRESETS
core.TEMPLATE_COLUMNS, core.TEMPLATE_ROWS = 5, 3
core.TILE_SIZES = { 16, 24, 32, 48, 64 }
core.SHEET_COLUMNS, core.SHEET_ROWS, core.TILE_COUNT = 8, 6, 48

-- Preview maps are intentionally data-only so new examples can be added without
-- changing the preview renderer.
core.PREVIEW_EXAMPLES = {
  {
    key = "clearing",
    rows = {
      "...........",
      "...#####...",
      "..#######..",
      ".#########.",
      "..#######..",
      "...#####...",
      "...........",
    },
  },
}

function core.setReferenceDirectory(path)
  for preset, filename in pairs(REFERENCE_FILES) do
    local presetPath = app.fs.joinPath(path, "presets", filename)
    if app.fs.isFile(presetPath) then
      REFERENCE_PATHS[preset] = presetPath
    else
      REFERENCE_PATHS[preset] = app.fs.joinPath(path, filename)
    end
  end
end

local function has(mask, bit) return (mask & bit) ~= 0 end
local function isLeft(c) return c == "TL" or c == "BL" end
local function isTop(c) return c == "TL" or c == "TR" end
local function rgba(r, g, b) return app.pixelColor.rgba(r, g, b, 255) end

local function pieceKind(mask, corner)
  local vertical, horizontal, diagonal
  if corner == "TL" then vertical, horizontal, diagonal = N, W, 128
  elseif corner == "TR" then vertical, horizontal, diagonal = N, E, 2
  elseif corner == "BL" then vertical, horizontal, diagonal = S, W, 32
  else vertical, horizontal, diagonal = S, E, 8 end
  local v, h, d = has(mask, vertical), has(mask, horizontal), has(mask, diagonal)
  if not v and not h then return "O" end
  if not v then return "H" end
  if not h then return "V" end
  return d and "F" or "I"
end

local function quarterRect(ts, corner)
  local a, b = ts // 2, ts - ts // 2
  return {
    x = isLeft(corner) and 0 or a,
    y = isTop(corner) and 0 or a,
    w = isLeft(corner) and a or b,
    h = isTop(corner) and a or b,
  }
end

local function quarterSource(mask, corner)
  if pieceKind(mask, corner) == "I" then return INNER[corner].tx, INNER[corner].ty end
  local l, r, t, b = has(mask, W), has(mask, E), has(mask, N), has(mask, S)
  local tx = isLeft(corner) and (l and (r and 1 or 2) or 0) or (r and (l and 1 or 0) or 2)
  local ty = isTop(corner) and (t and (b and 1 or 2) or 0) or (b and (t and 1 or 0) or 2)
  return tx, ty
end

local function copyRect(src, sx, sy, w, h, dst, dx, dy)
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      dst:putPixel(dx + x, dy + y, src:getPixel(sx + x, sy + y))
    end
  end
end

local function transparentPixel()
  return app.pixelColor.rgba(0, 0, 0, 0)
end

local function transparentImage(width, height)
  local spec = ImageSpec{
    width = width,
    height = height,
    colorMode = ColorMode.RGB,
    transparentColor = transparentPixel(),
  }
  local image = Image(spec)
  image:clear(transparentPixel())
  return image
end

local function loadReferenceTemplate(preset, ts)
  local filename = REFERENCE_PATHS[preset]
  if not filename or not app.fs.isFile(filename) then
    return nil
  end
  local sprite = Sprite{ fromFile = filename, oneFrame = true }
  local source = Image(sprite)
  local result = Image(5 * ts, 3 * ts, ColorMode.RGB)
  result:clear(transparentPixel())
  if source.width == 5 * ts and source.height == 3 * ts then
    result:drawImage(source)
  else
    for y = 0, 3 * ts - 1 do
      for x = 0, 5 * ts - 1 do
        local sx = x * source.width // (5 * ts)
        local sy = y * source.height // (3 * ts)
        result:putPixel(x, y, source:getPixel(sx, sy))
      end
    end
  end
  sprite:close()
  return result
end

function core.newTemplate(ts, preset)
  preset = preset or PRESETS.blank
  if preset ~= PRESETS.blank and REFERENCE_PATHS[preset] then
    local loaded = loadReferenceTemplate(preset, ts)
    if loaded then return loaded end
  end
  local img = Image(5 * ts, 3 * ts, ColorMode.RGB)
  for ty = 0, 2 do
    for tx = 0, 4 do
      local kind = TEMPLATE_CELLS[ty + 1][tx + 1]
      local c = TEMPLATE_COLORS[kind]
      for y = 0, ts - 1 do
        for x = 0, ts - 1 do
          if x == 0 or y == 0 or x == ts - 1 or y == ts - 1 then
            img:putPixel(tx * ts + x, ty * ts + y, rgba(math.floor(c[1] * 0.72), math.floor(c[2] * 0.72), math.floor(c[3] * 0.72)))
          else
            img:putPixel(tx * ts + x, ty * ts + y, rgba(c[1], c[2], c[3]))
          end
        end
      end
    end
  end
  return img
end

function core.generate(source, ts)
  local out = transparentImage(8 * ts, 6 * ts)
  for gy = 0, 5 do
    for gx = 0, 7 do
      local mask = LAYOUT_GRID[gy + 1][gx + 1]
      if mask >= 0 then
        for _, corner in ipairs(CORNERS) do
          local tx, ty = quarterSource(mask, corner)
          local q = quarterRect(ts, corner)
          copyRect(source, tx * ts + q.x, ty * ts + q.y, q.w, q.h, out, gx * ts + q.x, gy * ts + q.y)
        end
      end
    end
  end
  return out
end

function core.cropTile(sheet, index, ts)
  local out = transparentImage(ts, ts)
  copyRect(sheet, (index % 8) * ts, (index // 8) * ts, ts, ts, out, 0, 0)
  return out
end

function core.canonicalMask(mask)
  local m = mask
  -- Classic 47-blob glue rule: a corner-diagonal bit only matters when both
  -- adjacent edges are present; otherwise the tile renders identically without it.
  local function glued(mask, cornerBit, bitV, bitH)
    return (mask & cornerBit) ~= 0 and (mask & bitV) ~= 0 and (mask & bitH) ~= 0
  end
  if not glued(m, 128, N, W) then m = m & ~128 end
  if not glued(m, 2, N, E) then m = m & ~2 end
  if not glued(m, 32, S, W) then m = m & ~32 end
  if not glued(m, 8, S, E) then m = m & ~8 end
  return m
end

function core.tileIndexForMask(mask)
  mask = core.canonicalMask(mask)
  for y = 1, 6 do
    for x = 1, 8 do
      if LAYOUT_GRID[y][x] == mask then
        return (y - 1) * 8 + x - 1
      end
    end
  end
  return 0
end

function core.validate47()
  local seen = {}
  for y = 1, 6 do
    for x = 1, 8 do
      local m = LAYOUT_GRID[y][x]
      if m >= 0 then seen[m] = (seen[m] or 0) + 1 end
    end
  end
  local count = 0
  for _ in pairs(seen) do count = count + 1 end
  return count == 47 and seen[0] == 1 and seen[255] == 1
end

function core.layoutGrid()
  return LAYOUT_GRID
end

function core.generatePreviewMask(rows, x, y)
  local mask = 0
  local neighbors = {
    { dx = 0, dy = -1, bit = N },
    { dx = 1, dy = 0, bit = E },
    { dx = 0, dy = 1, bit = S },
    { dx = -1, dy = 0, bit = W },
    { dx = 1, dy = -1, bit = 2 },
    { dx = 1, dy = 1, bit = 8 },
    { dx = -1, dy = 1, bit = 32 },
    { dx = -1, dy = -1, bit = 128 },
  }
  local height = #rows
  local width = #rows[1]
  for _, neighbor in ipairs(neighbors) do
    local nx, ny = x + neighbor.dx, y + neighbor.dy
    if ny >= 1 and ny <= height and nx >= 1 and nx <= width and rows[ny]:sub(nx, nx) == "#" then
      mask = mask | neighbor.bit
    end
  end
  return mask
end

return core
