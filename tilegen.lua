local core = nil
local currentPlugin = nil

local TILE_SIZES = { 16, 24, 32, 48, 64 }

local GROUP_TEMPLATES = "Templates"
local GROUP_TILESETS  = "Tilesets"

local I18N = {
  en = {
    title = "Tilegen",
    tileSize = "Tile Size:",
    sizeAuto = "Auto",
    sectionBuild = "Tileset Generation:",
    targetLabel = "Target:",
    targetNew = "New Sprite (Atlas 8x6)",
    targetCurrent = "Current Sprite",
    btnBuild = "Build Tileset from Active Layer",
    sectionTemplates = "Templates (Optional):",
    presetGuide = "Empty Guide Grid (5x3)",
    presetGrass = "Grass",
    presetCliff = "Cliff",
    presetWater = "Water",
    presetDirt = "Dirt",
    presetRoad = "Road",
    btnCreateTemplate = "Create Template Layer",
    btnCreateAll = "Create All 5 Types",
    sectionPreferences = "Preferences:",
    language = "Language:",
    errRgb = "Canvas must be in RGB color mode.",
    errNoSprite = "Please open or create a sprite first, or use 'Create Template Layer' below.",
    errNoLayer = "Please select a layer with your 5x3 artwork.",
    errNoCel = "The active layer is empty in frame 1.",
    errLayout = "Internal layout error: 47 unique masks and empty slot 0 expected.",
  },
  ru = {
    title = "Tilegen",
    tileSize = "Размер тайла:",
    sizeAuto = "Авто",
    sectionBuild = "Генерация тайлсета:",
    targetLabel = "Куда сохранить:",
    targetNew = "В новый спрайт (Атлас 8x6)",
    targetCurrent = "В текущий спрайт",
    btnBuild = "Собрать тайлсет из активного слоя",
    sectionTemplates = "Шаблоны (Опционально):",
    presetGuide = "Пустая сетка-гайд (5x3)",
    presetGrass = "Grass (Трава)",
    presetCliff = "Cliff (Скала)",
    presetWater = "Water (Вода)",
    presetDirt = "Dirt (Земля)",
    presetRoad = "Road (Дорога)",
    btnCreateTemplate = "Создать слой шаблона",
    btnCreateAll = "Создать все 5 видов",
    sectionPreferences = "Настройки:",
    language = "Язык:",
    errRgb = "Холст должен быть в режиме RGB.",
    errNoSprite = "Сначала откройте или создайте спрайт, либо нажмите «Создать слой шаблона» ниже.",
    errNoLayer = "Пожалуйста, выберите слой с вашим шаблоном 5x3.",
    errNoCel = "На активном слое нет рисунка в 1-м кадре.",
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

local function detectTileSize(sprite)
  if not sprite then return 32 end
  if (sprite.width % 5 == 0) and (sprite.height % 3 == 0) then
    local sx = sprite.width // 5
    local sy = sprite.height // 3
    if sx == sy and sx > 0 then
      for _, s in ipairs(TILE_SIZES) do
        if s == sx then return sx end
      end
    end
  end
  if sprite.gridBounds and sprite.gridBounds.width == sprite.gridBounds.height and sprite.gridBounds.width > 0 then
    local gw = sprite.gridBounds.width
    for _, s in ipairs(TILE_SIZES) do
      if s == gw then return gw end
    end
  end
  return 32
end

local function resolveTileSize(val, sprite)
  if val == "Auto" or val == "Авто" or not val then
    return detectTileSize(sprite)
  end
  local num = tonumber(val)
  for _, candidate in ipairs(TILE_SIZES) do
    if candidate == num then return candidate end
  end
  return 32
end

local function cleanName(name)
  if not name or #name == 0 then return "terrain" end
  local clean = name:gsub("^template_", ""):gsub("_template$", "")
  clean = clean:gsub("[^%w_%-]", "_")
  if #clean == 0 then clean = "terrain" end
  return clean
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

local function extractTemplateImage(sprite, layer, size)
  if not sprite or not layer then return nil end
  local cel = layer:cel(1)
  if not cel or not cel.image then return nil end
  local img = Image(5 * size, 3 * size, ColorMode.RGB)
  img:clear(app.pixelColor.rgba(0, 0, 0, 0))
  img:drawImage(cel.image, Point(cel.position.x, cel.position.y))
  return img
end

local function buildTilesetNewSprite(sourceImg, size, name)
  local sheet = core.generate(sourceImg, size)
  local newSprite = Sprite(core.SHEET_COLUMNS * size, core.SHEET_ROWS * size, ColorMode.RGB)
  newSprite.gridBounds = Rectangle(0, 0, size, size)
  local layer = newSprite.layers[1]
  layer.name = name .. "_tileset"
  local cel = layer:cel(1)
  if cel then newSprite:deleteCel(cel) end
  newSprite:newCel(layer, 1, sheet, Point(0, 0))

  local tileset = newSprite:newTileset(Rectangle(0, 0, size, size), core.TILE_COUNT)
  tileset.name = "tileset_" .. name
  for i = 1, core.TILE_COUNT - 1 do
    tileset:tile(i).image = core.cropTile(sheet, i, size)
  end
  app.activeSprite = newSprite
  return newSprite
end

local function buildTilesetCurrentSprite(sprite, sourceImg, size, name)
  local sheet = core.generate(sourceImg, size)
  local group = getOrCreateGroup(sprite, GROUP_TILESETS)
  local layerName = name .. "_tileset"
  local tilesetName = "tileset_" .. name

  removeLayer(sprite, layerName)
  for idx = #sprite.tilesets, 1, -1 do
    if sprite.tilesets[idx].name == tilesetName then
      sprite:deleteTileset(sprite.tilesets[idx])
    end
  end

  local staticLayers = captureStaticLayerImages(sprite)
  ensureCanvas(sprite, 14 * size, 6 * size)
  restoreStaticLayerImages(staticLayers)

  local tileset = sprite:newTileset(Rectangle(0, 0, size, size), core.TILE_COUNT)
  tileset.name = tilesetName
  for i = 1, core.TILE_COUNT - 1 do
    tileset:tile(i).image = core.cropTile(sheet, i, size)
  end

  local mapLayer = createTilemap(sprite, layerName, group, tileset)
  if mapLayer then
    local cells = Image(core.SHEET_COLUMNS, core.SHEET_ROWS, ColorMode.TILEMAP)
    for y = 0, core.SHEET_ROWS - 1 do
      for x = 0, core.SHEET_COLUMNS - 1 do
        cells:putPixel(x, y, tileValue(y * core.SHEET_COLUMNS + x))
      end
    end
    setMapCel(sprite, mapLayer, cells, 6 * size, 0)
    mapLayer.isVisible = true
  end
  sprite.gridBounds = Rectangle(0, 0, size, size)
  app.activeSprite = sprite
  return sprite
end

local function createTemplateLayer(size, presetKey)
  local sprite = app.activeSprite
  if not sprite then
    sprite = Sprite(5 * size, 3 * size, ColorMode.RGB)
    sprite.gridBounds = Rectangle(0, 0, size, size)
    local layer = sprite.layers[1]
    layer.name = presetKey .. "_template"
    local tplImg = core.newTemplate(size, presetKey)
    local cel = layer:cel(1)
    if cel then sprite:deleteCel(cel) end
    sprite:newCel(layer, 1, tplImg, Point(0, 0))
    app.activeSprite = sprite
    return layer
  end

  if sprite.colorMode ~= ColorMode.RGB then
    app.alert(t("errRgb"))
    return nil
  end

  local group = getOrCreateGroup(sprite, GROUP_TEMPLATES)
  local layerName = presetKey .. "_template"
  removeLayer(sprite, layerName)

  local staticLayers = captureStaticLayerImages(sprite)
  ensureCanvas(sprite, 5 * size, 3 * size)
  restoreStaticLayerImages(staticLayers)

  local tplImg = core.newTemplate(size, presetKey)
  local layer = sprite:newLayer()
  layer.name = layerName
  layer.parent = group
  sprite:newCel(layer, 1, tplImg, Point(0, 0))
  layer.isVisible = true
  app.activeSprite = sprite
  app.activeLayer = layer
  return layer
end

local function createAllTemplates(size)
  local sprite = app.activeSprite
  if not sprite then
    sprite = Sprite(5 * size, 3 * size, ColorMode.RGB)
    sprite.gridBounds = Rectangle(0, 0, size, size)
  end
  if sprite.colorMode ~= ColorMode.RGB then
    app.alert(t("errRgb"))
    return
  end
  local group = getOrCreateGroup(sprite, GROUP_TEMPLATES)
  local staticLayers = captureStaticLayerImages(sprite)
  ensureCanvas(sprite, 5 * size, 3 * size)
  restoreStaticLayerImages(staticLayers)

  local created = {}
  local keys = { "grass", "cliff", "water", "dirt", "road" }
  for _, k in ipairs(keys) do
    local layerName = k .. "_template"
    removeLayer(sprite, layerName)
    local tplImg = core.newTemplate(size, k)
    local layer = sprite:newLayer()
    layer.name = layerName
    layer.parent = group
    sprite:newCel(layer, 1, tplImg, Point(0, 0))
    created[#created + 1] = layer
  end
  for i, l in ipairs(created) do
    l.isVisible = (i == #created)
  end
  if #created > 0 then
    app.activeLayer = created[#created]
  end
  app.activeSprite = sprite
end

local function validate47OrAlert()
  if not core.validate47() then
    app.alert(t("errLayout"))
    return false
  end
  return true
end

local function presetKeyFromText(text)
  if not text then return "guide" end
  local lower = text:lower()
  if lower:find("grass") or lower:find("трава") then return "grass" end
  if lower:find("cliff") or lower:find("скала") then return "cliff" end
  if lower:find("water") or lower:find("вода") then return "water" end
  if lower:find("dirt")  or lower:find("земля") then return "dirt" end
  if lower:find("road")  or lower:find("дорога") then return "road" end
  return "guide"
end

local function showDialog()
  local dialog = Dialog(t("title"))
  local currentLang = getLanguage()

  dialog:separator{ text = t("tileSize") }

  dialog:combobox{
    id = "size",
    option = t("sizeAuto"),
    options = { t("sizeAuto"), "16", "24", "32", "48", "64" },
  }

  dialog:separator{ text = t("sectionBuild") }

  dialog:combobox{
    id = "target",
    option = t("targetNew"),
    options = { t("targetNew"), t("targetCurrent") },
  }

  dialog:button{
    id = "btn_build",
    text = t("btnBuild"),
    onclick = function()
      if not validate47OrAlert() then return end
      local sprite = app.activeSprite
      if not sprite then
        app.alert(t("errNoSprite"))
        return
      end
      if sprite.colorMode ~= ColorMode.RGB then
        app.alert(t("errRgb"))
        return
      end
      local layer = app.activeLayer
      if not layer or layer.isGroup then
        app.alert(t("errNoLayer"))
        return
      end
      local size = resolveTileSize(dialog.data.size, sprite)
      local sourceImg = extractTemplateImage(sprite, layer, size)
      if not sourceImg then
        app.alert(t("errNoCel"))
        return
      end

      local name = cleanName(layer.name)
      local isNewTarget = (dialog.data.target == t("targetNew"))
      if isNewTarget then
        buildTilesetNewSprite(sourceImg, size, name)
      else
        buildTilesetCurrentSprite(sprite, sourceImg, size, name)
      end
    end,
  }

  dialog:separator{ text = t("sectionTemplates") }

  dialog:combobox{
    id = "preset",
    option = t("presetGuide"),
    options = {
      t("presetGuide"),
      t("presetGrass"),
      t("presetCliff"),
      t("presetWater"),
      t("presetDirt"),
      t("presetRoad"),
    },
  }

  dialog:button{
    id = "btn_tpl",
    text = t("btnCreateTemplate"),
    onclick = function()
      local sprite = app.activeSprite
      local size = resolveTileSize(dialog.data.size, sprite)
      local presetKey = presetKeyFromText(dialog.data.preset)
      createTemplateLayer(size, presetKey)
    end,
  }

  dialog:newrow{ always = true }

  dialog:button{
    id = "btn_all_biomes",
    text = t("btnCreateAll"),
    onclick = function()
      local sprite = app.activeSprite
      local size = resolveTileSize(dialog.data.size, sprite)
      createAllTemplates(size)
    end,
  }

  dialog:separator{ text = t("sectionPreferences") }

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
