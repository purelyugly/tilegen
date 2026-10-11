local core = nil
local currentPlugin = nil

local TILE_SIZES = { 16, 24, 32, 48, 64 }

local GROUP_TEMPLATES = "Templates"
local GROUP_TILESETS  = "Tilesets"
local GROUP_DEMO      = "Demo"

local I18N = {
  en = {
    title = "Tilegen",
    tileSize = "Tile Size:",
    biomes = "Biomes:",
    actions = "Actions:",
    preferences = "Preferences:",
    language = "Language:",
    btnAll = "Generate All",
    btnTemplates = "Create Templates",
    btnTilesets = "Build Tilesets",
    btnDemo = "Build Demo Scene",
    errRgb = "Canvas must be in RGB color mode.",
    errLayout = "Internal layout error: 47 unique masks and empty slot 0 expected.",
  },
  ru = {
    title = "Tilegen",
    tileSize = "Размер тайла:",
    biomes = "Биомы:",
    actions = "Действия:",
    preferences = "Настройки:",
    language = "Язык:",
    btnAll = "Сгенерировать всё",
    btnTemplates = "Создать шаблоны",
    btnTilesets = "Собрать тайлсеты",
    btnDemo = "Собрать демо-сцену",
    errRgb = "Холст должен быть в режиме RGB.",
    errLayout = "Ошибка внутренней раскладки: ожидается 47 уникальных масок и пустой слот 0.",
  },
}

local function getLanguage()
  if currentPlugin and currentPlugin.preferences and currentPlugin.preferences.language then
    local lang = currentPlugin.preferences.language
    if I18N[lang] then return lang end
  end
  return "en"
end

local function setLanguage(lang)
  if currentPlugin and currentPlugin.preferences then
    currentPlugin.preferences.language = lang
  end
end

local function t(key)
  local lang = getLanguage()
  local dict = I18N[lang] or I18N.en
  return dict[key] or I18N.en[key] or key
end

local TYPES = {
  grass = {
    key = "grass",
    preset = "grass",
    label = "Grass",
    template = "grass_template",
    tiles = "grass_tileset",
    tileset = "tileset_grass",
    order = 1,
  },
  cliff = {
    key = "cliff",
    preset = "cliff",
    label = "Cliff",
    template = "cliff_template",
    tiles = "cliff_tileset",
    tileset = "tileset_cliff",
    order = 2,
  },
  water = {
    key = "water",
    preset = "water",
    label = "Water",
    template = "water_template",
    tiles = "water_tileset",
    tileset = "tileset_water",
    order = 3,
  },
  dirt = {
    key = "dirt",
    preset = "dirt",
    label = "Dirt",
    template = "dirt_template",
    tiles = "dirt_tileset",
    tileset = "tileset_dirt",
    order = 4,
  },
  road = {
    key = "road",
    preset = "road",
    label = "Road",
    template = "road_template",
    tiles = "road_tileset",
    tileset = "tileset_road",
    order = 5,
  },
}

local ORDERED_KEYS = { "grass", "cliff", "water", "dirt", "road" }

local function sizeOrDefault(value)
  local size = tonumber(value)
  for _, candidate in ipairs(TILE_SIZES) do
    if candidate == size then return size end
  end
  return 32
end

local function findLayer(sprite, name)
  local function searchIn(list)
    for _, l in ipairs(list) do
      if l.name == name then return l end
      if l.isGroup and l.layers then
        local found = searchIn(l.layers)
        if found then return found end
      end
    end
    return nil
  end
  return searchIn(sprite.layers)
end

local function removeLayer(sprite, name)
  local layer = findLayer(sprite, name)
  if layer then sprite:deleteLayer(layer) end
end

local function findGroup(sprite, name)
  for _, layer in ipairs(sprite.layers) do
    if layer.isGroup and layer.name == name then return layer end
  end
  return nil
end

local function getOrCreateGroup(sprite, name)
  local group = findGroup(sprite, name)
  if not group then
    group = sprite:newGroup()
    group.name = name
  end
  return group
end

local function ensureCanvas(sprite, width, height)
  if sprite.width >= width and sprite.height >= height then return end
  app.activeSprite = sprite
  app.command.CanvasSize{
    ui = false,
    left = 0,
    top = 0,
    right = math.max(0, width - sprite.width),
    bottom = math.max(0, height - sprite.height),
    trimOutside = false,
  }
end

local function captureStaticLayerImages(sprite)
  local images = {}
  local function collect(list)
    for _, layer in ipairs(list) do
      if layer.isGroup and layer.layers then
        collect(layer.layers)
      elseif not layer.isTilemap then
        local cel = layer:cel(1)
        if cel then
          images[#images + 1] = {
            layer = layer,
            image = Image(cel.image),
            position = Point(cel.position.x, cel.position.y),
          }
        end
      end
    end
  end
  collect(sprite.layers)
  return images
end

local function restoreStaticLayerImages(images)
  for _, saved in ipairs(images) do
    local cel = saved.layer:cel(1)
    if cel then
      cel.image = saved.image
      cel.position = saved.position
    end
  end
end

local function templateImage(sprite, size, typeInfo)
  local layer = findLayer(sprite, typeInfo.template)
  if not layer then return nil end
  local cel = layer:cel(1)
  if not cel then return nil end
  local image = Image(5 * size, 3 * size, ColorMode.RGB)
  image:drawImage(cel.image, Point(-cel.position.x, -cel.position.y))
  return image
end

local function createTemplateLayer(sprite, size, typeInfo, parentGroup)
  local template = core.newTemplate(size, typeInfo.preset)
  removeLayer(sprite, typeInfo.template)
  local layer = sprite:newLayer()
  layer.name = typeInfo.template
  if parentGroup then layer.parent = parentGroup end
  sprite:newCel(layer, 1, template, Point(0, 0))
  return layer
end

local function removeGenerated(sprite, typeInfo)
  removeLayer(sprite, typeInfo.tiles)
  for index = #sprite.tilesets, 1, -1 do
    if sprite.tilesets[index].name == typeInfo.tileset then
      sprite:deleteTileset(sprite.tilesets[index])
    end
  end
end

local function tileValue(index)
  return app.pixelColor.tile(index)
end

local function setMapCel(sprite, layer, cells, x, y)
  local cel = layer:cel(1)
  if cel then sprite:deleteCel(cel) end
  sprite:newCel(layer, 1, cells, Point(x, y))
end

local function createTilemap(sprite, name, parentGroup, tileset)
  app.activeSprite = sprite
  app.command.NewLayer{ tilemap = true, tileset = 0 }
  local layer = app.layer
  if not layer or not layer.isTilemap then return nil end
  layer.name = name
  if parentGroup then layer.parent = parentGroup end
  local existingCel = layer:cel(1)
  if existingCel then sprite:deleteCel(existingCel) end
  layer.tileset = tileset
  return layer
end

local function createTileset(sprite, typeInfo, size, template)
  local sheet = core.generate(template, size)
  removeGenerated(sprite, typeInfo)
  local tileset = sprite:newTileset(Rectangle(0, 0, size, size), core.TILE_COUNT)
  tileset.name = typeInfo.tileset
  for index = 1, core.TILE_COUNT - 1 do
    tileset:tile(index).image = core.cropTile(sheet, index, size)
  end
  return tileset
end

local function pathMask(points, x, y)
  local key = {}
  for _, point in ipairs(points) do key[point.x .. ":" .. point.y] = true end
  local mask = 0
  local function hasPoint(px, py) return key[px .. ":" .. py] end
  if hasPoint(x, y - 1) then mask = mask | 1 end
  if hasPoint(x + 1, y - 1) and hasPoint(x + 1, y) and hasPoint(x, y - 1) then mask = mask | 2 end
  if hasPoint(x + 1, y) then mask = mask | 4 end
  if hasPoint(x + 1, y + 1) and hasPoint(x + 1, y) and hasPoint(x, y + 1) then mask = mask | 8 end
  if hasPoint(x, y + 1) then mask = mask | 16 end
  if hasPoint(x - 1, y + 1) and hasPoint(x - 1, y) and hasPoint(x, y + 1) then mask = mask | 32 end
  if hasPoint(x - 1, y) then mask = mask | 64 end
  if hasPoint(x - 1, y - 1) and hasPoint(x - 1, y) and hasPoint(x, y - 1) then mask = mask | 128 end
  return mask
end

local function demoPoints(kind, wCells, hCells)
  local points = {}
  if kind == "grass" then
    for y = 0, hCells - 1 do
      for x = 0, wCells - 1 do
        if not (x == 0 and y == 0) and not (x == wCells - 1 and y == 0)
           and not (x == 0 and y == hCells - 1) and not (x == wCells - 1 and y == hCells - 1) then
          points[#points + 1] = { x = x, y = y }
        end
      end
    end
  elseif kind == "cliff" then
    for y = 1, 4 do
      for x = 8, 12 do
        points[#points + 1] = { x = x, y = y }
      end
    end
  elseif kind == "water" then
    for y = 2, 5 do
      for x = 2, 5 do
        points[#points + 1] = { x = x, y = y }
      end
    end
    points[#points + 1] = { x = 3, y = 6 }
  elseif kind == "dirt" then
    for y = 6, 9 do
      for x = 2, 5 do
        points[#points + 1] = { x = x, y = y }
      end
    end
    for y = 8, 10 do
      for x = 5, 8 do
        points[#points + 1] = { x = x, y = y }
      end
    end
  elseif kind == "road" then
    for y = 9, 11 do
      for x = 7, 12 do
        points[#points + 1] = { x = x, y = y }
      end
    end
    for y = 11, 13 do
      for x = 7, 9 do
        points[#points + 1] = { x = x, y = y }
      end
    end
  end
  return points
end

local function getActiveSpriteOrCreate(width, height)
  local sprite = app.activeSprite
  if not sprite then
    sprite = Sprite(width, height, ColorMode.RGB)
  end
  if sprite.colorMode ~= ColorMode.RGB then
    app.alert(t("errRgb"))
    return nil
  end
  return sprite
end

local function buildTemplates(size, wanted)
  local sprite = getActiveSpriteOrCreate(5 * size, 3 * size)
  if not sprite then return end
  local staticLayers = captureStaticLayerImages(sprite)
  ensureCanvas(sprite, 5 * size, 3 * size)
  restoreStaticLayerImages(staticLayers)
  local group = getOrCreateGroup(sprite, GROUP_TEMPLATES)
  local created = {}
  for _, key in ipairs(ORDERED_KEYS) do
    if wanted[key] then
      local layer = createTemplateLayer(sprite, size, TYPES[key], group)
      created[#created + 1] = layer
    end
  end
  for i, layer in ipairs(created) do
    layer.isVisible = (i == #created)
  end
  sprite.gridBounds = Rectangle(0, 0, size, size)
  app.activeSprite = sprite
  if #created > 0 then app.activeLayer = created[#created] end
end

local function buildTilesets(size, wanted)
  local sprite = app.activeSprite
  if not sprite then
    sprite = getActiveSpriteOrCreate(14 * size, 6 * size)
  end
  if not sprite then return end
  local staticLayers = captureStaticLayerImages(sprite)
  ensureCanvas(sprite, 14 * size, 6 * size)
  restoreStaticLayerImages(staticLayers)
  local group = getOrCreateGroup(sprite, GROUP_TILESETS)
  local created = {}
  for _, key in ipairs(ORDERED_KEYS) do
    if wanted[key] then
      local typeInfo = TYPES[key]
      local template = templateImage(sprite, size, typeInfo)
      if not template then
        template = core.newTemplate(size, typeInfo.preset)
      end
      local tileset = createTileset(sprite, typeInfo, size, template)
      removeLayer(sprite, typeInfo.tiles)
      local map = createTilemap(sprite, typeInfo.tiles, group, tileset)
      if map then
        local cells = Image(core.SHEET_COLUMNS, core.SHEET_ROWS, ColorMode.TILEMAP)
        for y = 0, core.SHEET_ROWS - 1 do
          for x = 0, core.SHEET_COLUMNS - 1 do
            cells:putPixel(x, y, tileValue(y * core.SHEET_COLUMNS + x))
          end
        end
        setMapCel(sprite, map, cells, 6 * size, 0)
        created[#created + 1] = map
      end
    end
  end
  for i, map in ipairs(created) do
    map.isVisible = (i == #created)
  end
  sprite.gridBounds = Rectangle(0, 0, size, size)
  app.activeSprite = sprite
end

local function buildDemo(size, wanted)
  local sprite = app.activeSprite
  if not sprite then
    sprite = getActiveSpriteOrCreate(14 * size, 21 * size)
  end
  if not sprite then return end
  local wCells, hCells = 14, 14
  local sceneWidth = wCells * size
  local sceneY = 7 * size
  local sceneHeight = hCells * size
  local outputWidth = math.max(14 * size, sceneWidth)
  local outputHeight = sceneY + sceneHeight
  local staticLayers = captureStaticLayerImages(sprite)
  ensureCanvas(sprite, outputWidth, outputHeight)
  restoreStaticLayerImages(staticLayers)

  local group = getOrCreateGroup(sprite, GROUP_DEMO)
  for _, key in ipairs(ORDERED_KEYS) do
    removeLayer(sprite, key .. "_demo")
    local oldTsName = "demo_tileset_" .. key
    for index = #sprite.tilesets, 1, -1 do
      if sprite.tilesets[index].name == oldTsName then
        sprite:deleteTileset(sprite.tilesets[index])
      end
    end
  end

  for _, key in ipairs(ORDERED_KEYS) do
    if wanted[key] then
      local typeInfo = TYPES[key]
      local template = templateImage(sprite, size, typeInfo)
      if not template then
        template = core.newTemplate(size, typeInfo.preset)
      end
      local demoInfo = {
        key = key,
        preset = typeInfo.preset,
        label = typeInfo.label,
        template = typeInfo.template,
        tiles = key .. "_demo",
        tileset = "demo_tileset_" .. key,
      }
      local tileset = createTileset(sprite, demoInfo, size, template)
      local layer = createTilemap(sprite, demoInfo.tiles, group, tileset)
      if layer then
        local cells = Image(wCells, hCells, ColorMode.TILEMAP)
        local points = demoPoints(key, wCells, hCells)
        for _, point in ipairs(points) do
          local mask = pathMask(points, point.x, point.y)
          local tileIdx = core.tileIndexForMask(mask)
          cells:putPixel(point.x, point.y, tileValue(tileIdx))
        end
        setMapCel(sprite, layer, cells, 0, sceneY)
        layer.isVisible = true
      end
    end
  end
  sprite.gridBounds = Rectangle(0, 0, size, size)
  app.activeSprite = sprite
end

local function buildAll(size, wanted)
  buildTemplates(size, wanted)
  buildTilesets(size, wanted)
  buildDemo(size, wanted)
end

local function validate47OrAlert()
  if not core.validate47() then
    app.alert(t("errLayout"))
    return false
  end
  return true
end

local function showDialog()
  local dialog = Dialog(t("title"))
  local currentLang = getLanguage()

  dialog:separator{ text = t("tileSize") }

  dialog:combobox{
    id = "size",
    option = "32",
    options = { "16", "24", "32", "48", "64" },
  }

  dialog:separator{ text = t("biomes") }

  dialog:check{ id = "grass", text = "Grass", selected = true }
  dialog:newrow{ always = true }
  dialog:check{ id = "cliff", text = "Cliff", selected = true }
  dialog:newrow{ always = true }
  dialog:check{ id = "water", text = "Water", selected = true }
  dialog:newrow{ always = true }
  dialog:check{ id = "dirt",  text = "Dirt",  selected = true }
  dialog:newrow{ always = true }
  dialog:check{ id = "road",  text = "Road",  selected = true }

  dialog:separator{ text = t("actions") }

  dialog:button{
    id = "btn_all",
    text = t("btnAll"),
    onclick = function()
      if not validate47OrAlert() then return end
      local sz = sizeOrDefault(dialog.data.size)
      local wanted = {
        grass = dialog.data.grass,
        cliff = dialog.data.cliff,
        water = dialog.data.water,
        dirt  = dialog.data.dirt,
        road  = dialog.data.road,
      }
      buildAll(sz, wanted)
    end,
  }

  dialog:newrow{ always = true }

  dialog:button{
    id = "btn_tpl",
    text = t("btnTemplates"),
    onclick = function()
      if not validate47OrAlert() then return end
      local sz = sizeOrDefault(dialog.data.size)
      local wanted = {
        grass = dialog.data.grass,
        cliff = dialog.data.cliff,
        water = dialog.data.water,
        dirt  = dialog.data.dirt,
        road  = dialog.data.road,
      }
      buildTemplates(sz, wanted)
    end,
  }

  dialog:newrow{ always = true }

  dialog:button{
    id = "btn_ts",
    text = t("btnTilesets"),
    onclick = function()
      if not validate47OrAlert() then return end
      local sz = sizeOrDefault(dialog.data.size)
      local wanted = {
        grass = dialog.data.grass,
        cliff = dialog.data.cliff,
        water = dialog.data.water,
        dirt  = dialog.data.dirt,
        road  = dialog.data.road,
      }
      buildTilesets(sz, wanted)
    end,
  }

  dialog:newrow{ always = true }

  dialog:button{
    id = "btn_demo",
    text = t("btnDemo"),
    onclick = function()
      if not validate47OrAlert() then return end
      local sz = sizeOrDefault(dialog.data.size)
      local wanted = {
        grass = dialog.data.grass,
        cliff = dialog.data.cliff,
        water = dialog.data.water,
        dirt  = dialog.data.dirt,
        road  = dialog.data.road,
      }
      buildDemo(sz, wanted)
    end,
  }

  dialog:separator{ text = t("preferences") }

  dialog:combobox{
    id = "language",
    option = currentLang == "ru" and "Русский (ru)" or "English (en)",
    options = { "English (en)", "Русский (ru)" },
    onchange = function()
      local selected = dialog.data.language
      local newLang = (selected:find("ru") or selected:find("Русский")) and "ru" or "en"
      if newLang ~= currentLang then
        setLanguage(newLang)
        dialog:close()
        showDialog()
      end
    end,
  }

  dialog:show{ wait = false }
end

function init(plugin)
  currentPlugin = plugin
  core = dofile(app.fs.joinPath(plugin.path, "core.lua"))
  core.setReferenceDirectory(plugin.path)
  plugin:newCommand{
    id = "TileGenOpen",
    title = "Tilegen",
    group = "edit_new",
    onclick = showDialog,
  }
end

function exit(plugin) end
