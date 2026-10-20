local core = nil
local currentPlugin = nil
local showDialog = nil

local TILE_SIZES = { 16, 24, 32, 48, 64 }

local I18N = {
  en = {
    title = "TileGen",
    tileSize = "Tile size",
    sizeAuto = "Auto",
    btnInsertGrid = "Insert grid 5×3",
    btnCancel = "Cancel",
    btnBuild = "Build tileset",
    btnPreview = "Update preview",
    labelSettings = "Settings",
    sepTileset = "Tileset",
    sepPreview = "Map preview",
    targetFile = "Save to file (*.aseprite)",
    targetNew = "New sprite (atlas 8×6)",
    errRgb = "Canvas must be in RGB color mode.",
    errNoSprite = "No sprite is open. Insert a 5×3 grid to start.",
    errNoLayer = "Select a layer with your 5×3 artwork.",
    errLayerLocked = "The selected layer is locked. Please unlock it first.",
    errNoCel = "The active layer is empty on the current frame.",
    errTileSizeUnknown = "Couldn't detect the tile size automatically — pick a size in the Tile size list.",
    errPreviewSource = "Save the source sprite before creating a preview.",
    errLayout = "Internal layout error: 47 unique masks and empty slot 0 expected.",
  },
  ru = {
    title = "TileGen",
    tileSize = "Размер тайла",
    sizeAuto = "Авто",
    btnInsertGrid = "Вставить сетку 5×3",
    btnCancel = "Отмена",
    btnBuild = "Собрать тайлсет",
    btnPreview = "Обновить превью",
    labelSettings = "Настройки",
    sepTileset = "Тайлсет",
    sepPreview = "Предпросмотр карты",
    targetFile = "Сохранить в файл (*.aseprite)",
    targetNew = "В новый спрайт (атлас 8×6)",
    errRgb = "Холст должен быть в режиме RGB.",
    errNoSprite = "Спрайт не открыт. Вставьте сетку 5×3, чтобы начать.",
    errNoLayer = "Выберите слой с вашим рисунком 5×3.",
    errLayerLocked = "Выбранный слой заблокирован. Пожалуйста, разблокируйте его.",
    errNoCel = "На активном слое нет рисунка в текущем кадре.",
    errTileSizeUnknown = "Не удалось автоматически определить размер тайла — выберите его в списке «Размер тайла».",
    errPreviewSource = "Сохраните исходный спрайт перед созданием предпросмотра.",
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
  return nil
end

local function resolveTileSize(val, sprite)
  if val == t("sizeAuto") or not val then
    return detectTileSize(sprite)
  end
  local num = tonumber(val)
  for _, candidate in ipairs(TILE_SIZES) do
    if candidate == num then return candidate end
  end
  return detectTileSize(sprite)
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

local function setMapCel(sprite, layer, cells, x, y, frame)
  local frameNumber = frame or 1
  local cel = layer:cel(frameNumber)
  if cel then sprite:deleteCel(cel) end
  sprite:newCel(layer, frameNumber, cells, Point(x, y))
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

local function getActiveFrameNumber()
  return (app.activeFrame and app.activeFrame.frameNumber) or 1
end

local function extractTemplateImage(sprite, layer, size, frameNum)
  if not sprite or not layer then return nil end
  frameNum = frameNum or getActiveFrameNumber()
  local cel = layer:cel(frameNum)
  if not cel or not cel.image then return nil end
  local img = Image(5 * size, 3 * size, ColorMode.RGB)
  img:clear(app.pixelColor.rgba(0, 0, 0, 0))
  img:drawImage(cel.image, Point(cel.position.x, cel.position.y))
  return img
end

local function buildTilesetNewSprite(sourceSprite, activeLayer, size, name)
  local frameCount = (sourceSprite and #sourceSprite.frames) or 1
  local newSprite = Sprite(core.SHEET_COLUMNS * size, core.SHEET_ROWS * size, ColorMode.RGB)
  newSprite.gridBounds = Rectangle(0, 0, size, size)
  local baseLayer = newSprite.layers[1]
  baseLayer.name = name .. "_tileset"

  for f = 1, frameCount do
    if f > 1 then
      newSprite:newFrame()
    end
    local frameImg = extractTemplateImage(sourceSprite, activeLayer, size, f)
    if not frameImg and f > 1 then
      frameImg = extractTemplateImage(sourceSprite, activeLayer, size, 1)
    end
    if frameImg then
      local sheet = core.generate(frameImg, size)
      local cel = baseLayer:cel(f)
      if cel then newSprite:deleteCel(cel) end
      newSprite:newCel(baseLayer, f, sheet, Point(0, 0))
    end
  end

  local firstCel = baseLayer:cel(1)
  if firstCel and firstCel.image then
    local tileset = newSprite:newTileset(Rectangle(0, 0, size, size), core.TILE_COUNT)
    tileset.name = "tileset_" .. name
    for i = 1, core.TILE_COUNT - 1 do
      tileset:tile(i).image = core.cropTile(firstCel.image, i, size)
    end
  end

  -- Copy other layers (such as 'decals', overlays, details)
  if sourceSprite and #sourceSprite.layers > 1 then
    for _, srcLayer in ipairs(sourceSprite.layers) do
      if srcLayer ~= activeLayer and not srcLayer.isGroup then
        local extraLayer = newSprite:newLayer()
        extraLayer.name = srcLayer.name
        extraLayer.opacity = srcLayer.opacity
        extraLayer.blendMode = srcLayer.blendMode

        for f = 1, frameCount do
          local srcCel = srcLayer:cel(f) or srcLayer:cel(1)
          if srcCel and srcCel.image then
            newSprite:newCel(extraLayer, f, srcCel.image, Point(srcCel.position.x, srcCel.position.y))
          end
        end
      end
    end
  end

  app.activeSprite = newSprite
  return newSprite
end

local function previewFilePath(sourceSprite)
  local sourcePath = sourceSprite.filename
  local dir = app.fs.filePath(sourcePath)
  local filename = app.fs.fileName(sourcePath):gsub("%.[^.]+$", "") .. "_tilegen_preview.aseprite"
  return app.fs.joinPath(dir, filename)
end

local function cropImageTile(image, tileIndex, size, columns)
  local tile = Image(size, size, ColorMode.RGB)
  tile:clear(app.pixelColor.rgba(0, 0, 0, 0))
  local x = (tileIndex % columns) * size
  local y = (tileIndex // columns) * size
  for py = 0, size - 1 do
    for px = 0, size - 1 do
      if x + px < image.width and y + py < image.height then
        tile:putPixel(px, py, image:getPixel(x + px, y + py))
      end
    end
  end
  return tile
end

local function imageHasAnyPixel(image)
  for y = 0, image.height - 1 do
    for x = 0, image.width - 1 do
      if app.pixelColor.rgbaA(image:getPixel(x, y)) > 0 then return true end
    end
  end
  return false
end

local function collectAllLayers(sprite)
  local layers = {}
  local function push(list)
    for _, layer in ipairs(list) do
      layers[#layers + 1] = layer
      if layer.isGroup and layer.layers then push(layer.layers) end
    end
  end
  push(sprite.layers)
  return layers
end

local function buildTileItsCellImage(rows, tilesetCount)
  local mapW, mapH = #rows[1], #rows
  local cells = Image(mapW, mapH, ColorMode.TILEMAP)
  for y = 1, mapH do
    for x = 1, mapW do
      if rows[y]:sub(x, x) == "#" then
        local mask = core.canonicalMask(core.generatePreviewMask(rows, x, y))
        cells:putPixel(x - 1, y - 1, tileValue(core.tileIndexForMask(mask)))
      end
    end
  end
  return cells
end

local function buildDecalCellsImage(rows, decalCount)
  local mapW, mapH = #rows[1], #rows
  local cells = Image(mapW, mapH, ColorMode.TILEMAP)
  cells:clear(tileValue(0))
  if decalCount == 0 then return cells end
  local rng = 18341
  local previous = 0
  for y = 1, mapH do
    for x = 1, mapW do
      if rows[y]:sub(x, x) == "#" then
        rng = (rng * 48271) % 2147483647
        if rng % 100 < 12 then
          local idx = math.floor(rng / 100) % decalCount + 1
          if idx == previous and decalCount > 1 then
            idx = idx % decalCount + 1
          end
          previous = idx
          cells:putPixel(x - 1, y - 1, tileValue(idx))
        end
      end
    end
  end
  return cells
end

local function buildAtlasCellsImage()
  local cells = Image(core.SHEET_COLUMNS, core.SHEET_ROWS, ColorMode.TILEMAP)
  for y = 0, core.SHEET_ROWS - 1 do
    for x = 0, core.SHEET_COLUMNS - 1 do
      cells:putPixel(x, y, tileValue(y * core.SHEET_COLUMNS + x))
    end
  end
  return cells
end

local function updatePreviewSprite(sourceSprite, layer, size, name, example)
  local path = previewFilePath(sourceSprite)
  local rows = example.rows
  local mapW, mapH = #rows[1], #rows
  local atlasOriginX = (mapW + 1) * size
  local width = (mapW + 1 + core.SHEET_COLUMNS) * size
  local height = math.max(mapH, core.SHEET_ROWS) * size
  local frameCount = #sourceSprite.frames

  local sprite = nil
  for _, open in ipairs(app.sprites) do
    if open.filename == path then sprite = open end
  end
  if sprite and sprite.colorMode ~= ColorMode.RGB then
    sprite = nil
  end
  if not sprite then
    if app.fs.isFile(path) then
      sprite = Sprite{ fromFile = path }
      if sprite.colorMode ~= ColorMode.RGB then
        sprite:close()
        sprite = nil
      end
    end
  end
  if not sprite then
    sprite = Sprite(width, height, ColorMode.RGB)
  end
  app.activeSprite = sprite

  app.transaction("Update TileGen Preview", function()
    while #sprite.frames < frameCount do
      sprite:newFrame()
    end
    if sprite.width ~= width or sprite.height ~= height then
      app.command.CanvasSize{
        ui = false,
        left = 0,
        top = 0,
        right = width - sprite.width,
        bottom = height - sprite.height,
        trimOutside = false,
      }
    end
    sprite.gridBounds = Rectangle(0, 0, size, size)

    local terrainTilesets = {}
    for f = 1, frameCount do
      local frameImg = extractTemplateImage(sourceSprite, layer, size, f)
      if not frameImg then
        frameImg = extractTemplateImage(sourceSprite, layer, size, 1)
      end
      if frameImg then
        local sheet = core.generate(frameImg, size)
        local tileset = sprite:newTileset(Rectangle(0, 0, size, size), core.TILE_COUNT)
        tileset.name = f == 1
          and ("tileset_" .. name)
          or ("tileset_" .. name .. " (frame " .. f .. ")")
        for i = 1, core.TILE_COUNT - 1 do
          tileset:tile(i).image = core.cropTile(sheet, i, size)
        end
        terrainTilesets[f] = tileset
      end
    end

    local decalTileset = nil
    local decalCount = 0
    local decalSource = findLayer(sourceSprite, "decals")
    if decalSource and not decalSource.isGroup then
      local decalImg = extractTemplateImage(sourceSprite, decalSource, size, 1)
      if decalImg then
        decalTileset = sprite:newTileset(Rectangle(0, 0, size, size), 16)
        decalTileset.name = "tileset_decals_" .. name
        for tileIndex = 0, 14 do
          local decal = cropImageTile(decalImg, tileIndex, size, 5)
          if imageHasAnyPixel(decal) then
            decalCount = decalCount + 1
            decalTileset:tile(decalCount).image = decal
          end
        end
      end
    end

    local mapCells = buildTileItsCellImage(rows)
    local decalCells = buildDecalCellsImage(rows, decalCount)
    local atlasCells = buildAtlasCellsImage()

    local newLayers = {}
    local mapLayers = {}

    for f = 1, frameCount do
      local tileset = terrainTilesets[f] or terrainTilesets[1]
      local layerName = f == 1
        and ("Map - " .. example.key)
        or ("Map - " .. example.key .. " (" .. f .. ")")
      local mapLayer = createTilemap(sprite, layerName, nil, tileset)
      setMapCel(sprite, mapLayer, mapCells, 0, 0, f)
      mapLayer.isVisible = true
        newLayers[#newLayers + 1] = mapLayer
      mapLayers[f] = mapLayer
    end

    if decalTileset and decalCount > 0 then
      local decalLayer = createTilemap(sprite, "Decals", nil, decalTileset)
      for f = 1, #sprite.frames do
        setMapCel(sprite, decalLayer, decalCells, 0, 0, f)
      end
      decalLayer.isVisible = true
      newLayers[#newLayers + 1] = decalLayer
    end

    if terrainTilesets[1] then
      local atlasLayer = createTilemap(sprite, "Atlas (8x6)", nil, terrainTilesets[1])
      for f = 1, #sprite.frames do
        setMapCel(sprite, atlasLayer, atlasCells, atlasOriginX, 0, f)
      end
      atlasLayer.isVisible = true
      newLayers[#newLayers + 1] = atlasLayer
    end

    for _, oldLayer in ipairs(collectAllLayers(sprite)) do
      local isNew = false
      for _, created in ipairs(newLayers) do
        if created == oldLayer then isNew = true end
      end
      if not isNew then sprite:deleteLayer(oldLayer) end
    end
    for idx = #sprite.tilesets, 1, -1 do
      local tileset = sprite.tilesets[idx]
      local isTracked = (tileset == decalTileset) or (tileset == terrainTilesets[1])
      if not isTracked then
        for _, created in pairs(terrainTilesets) do
          if created == tileset then isTracked = true end
        end
      end
      if not isTracked then
        sprite:deleteTileset(tileset)
      end
    end

    app.activeLayer = mapLayers[1]
  end)

  sprite:saveAs(path)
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

  local layerName = presetKey .. "_template"
  removeLayer(sprite, layerName)

  local staticLayers = captureStaticLayerImages(sprite)
  ensureCanvas(sprite, 5 * size, 3 * size)
  restoreStaticLayerImages(staticLayers)

  local tplImg = core.newTemplate(size, presetKey)
  local layer = sprite:newLayer()
  layer.name = layerName
  sprite:newCel(layer, 1, tplImg, Point(0, 0))
  layer.isVisible = true
  app.activeSprite = sprite
  app.activeLayer = layer
  return layer
end

local function validate47OrAlert()
  if not core.validate47() then
    app.alert(t("errLayout"))
    return false
  end
  return true
end

local function setRememberedTargetFile(targetPath)
  if not currentPlugin then return end
  if not currentPlugin.preferences then currentPlugin.preferences = {} end
  currentPlugin.preferences.lastTargetDir = app.fs.filePath(targetPath)
  currentPlugin.preferences.lastTargetFile = targetPath
end

-- Suggested path that will pre-fill the native Save As dialog.
local function suggestedTargetPath(sprite, layer)
  if currentPlugin and currentPlugin.preferences then
    local lastFile = currentPlugin.preferences.lastTargetFile
    if lastFile and #lastFile > 0 then return lastFile end
  end
  local base = ""
  if sprite and sprite.filename and #sprite.filename > 0 then
    base = app.fs.filePath(sprite.filename)
  end
  return app.fs.joinPath(base, cleanName(layer and layer.name) .. ".aseprite")
end

local function buildDialog()
  local currentLang = getLanguage()
  local dialog = Dialog(t("title"))

  local function doInsertGrid()
    local size = resolveTileSize(dialog.data.size, app.activeSprite)
    if not size then
      app.alert(t("errTileSizeUnknown"))
      return
    end
    local sprite = app.activeSprite
    if sprite then
      app.transaction("Insert Grid", function()
        createTemplateLayer(size, "guide")
      end)
    else
      createTemplateLayer(size, "guide")
    end
  end

  local function offerInsertGrid(message)
    local choice = app.alert{ title = t("title"), text = message, buttons = { t("btnInsertGrid"), t("btnCancel") } }
    if choice == 1 then
      doInsertGrid()
    end
  end

  local function doBuild()
    local sprite = app.activeSprite
    if not sprite then offerInsertGrid(t("errNoSprite")) return end
    if sprite.colorMode ~= ColorMode.RGB then
      app.alert(t("errRgb"))
      return
    end
    local layer = app.activeLayer
    if not layer or layer.isGroup then offerInsertGrid(t("errNoLayer")) return end
    if not layer.isEditable then
      app.alert(t("errLayerLocked"))
      return
    end
    local size = resolveTileSize(dialog.data.size, sprite)
    if not size then
      app.alert(t("errTileSizeUnknown"))
      return
    end
    if not extractTemplateImage(sprite, layer, size) then
      offerInsertGrid(t("errNoCel"))
      return
    end
    if not validate47OrAlert() then return end

    local name = cleanName(layer.name)
    if dialog.data.target == t("targetFile") then
      -- generate the tileset sprite, then let the user pick the
      -- destination with the native Save As dialog (no inline path field)
      local newSprite = buildTilesetNewSprite(sprite, layer, size, name)
      newSprite.filename = suggestedTargetPath(sprite, layer)
      local canceled = true
      if pcall(function() app.command.SaveFileAs() end) then
        canceled = (newSprite.isModified == true)  -- saved => not modified
      end
      local savedPath = newSprite.filename
      app.activeSprite = sprite
      if canceled then
        newSprite:close()
        return
      end
      if savedPath and #savedPath > 0 then
        setRememberedTargetFile(savedPath)
      end
      newSprite:close()
    else
      buildTilesetNewSprite(sprite, layer, size, name)
    end
  end

  local function doPreview()
    local sprite = app.activeSprite
    local layer = app.activeLayer
    if not sprite then
      app.alert(t("errNoSprite"))
      return
    end
    if not sprite.filename or #sprite.filename == 0 then
      app.alert(t("errPreviewSource"))
      return
    end
    if sprite.colorMode ~= ColorMode.RGB then
      app.alert(t("errRgb"))
      return
    end
    if not layer or layer.isGroup or not layer.isEditable then
      app.alert(t("errNoLayer"))
      return
    end
    local size = resolveTileSize(dialog.data.size, sprite)
    if not size then
      app.alert(t("errTileSizeUnknown"))
      return
    end
    if not validate47OrAlert() then return end
    updatePreviewSprite(sprite, layer, size, cleanName(layer.name), core.PREVIEW_EXAMPLES[1])
  end

  dialog:button{
    id = "btn_grid",
    text = t("btnInsertGrid"),
    hexpand = true,
    onclick = doInsertGrid,
  }

  dialog:separator{ text = t("tileSize") }

  dialog:combobox{
    id = "size",
    option = t("sizeAuto"),
    options = { t("sizeAuto"), "16", "24", "32", "48", "64" },
  }

  dialog:separator{ text = t("sepTileset") }

  local lastTargetMode = nil
  if currentPlugin and currentPlugin.preferences then
    lastTargetMode = currentPlugin.preferences.lastTargetMode
  end
  local defaultTarget = (lastTargetMode == "file") and t("targetFile") or t("targetNew")

  dialog:combobox{
    id = "target",
    option = defaultTarget,
    options = { t("targetNew"), t("targetFile") },
    onchange = function()
      if currentPlugin and currentPlugin.preferences then
        if dialog.data.target == t("targetFile") then
          currentPlugin.preferences.lastTargetMode = "file"
        else
          currentPlugin.preferences.lastTargetMode = "new"
        end
      end
    end,
  }

  dialog:button{
    id = "btn_build",
    text = t("btnBuild"),
    focus = true,
    hexpand = true,
    onclick = doBuild,
  }

  dialog:separator{ text = t("sepPreview") }

  dialog:button{
    id = "btn_preview",
    text = t("btnPreview"),
    hexpand = true,
    onclick = doPreview,
  }

  dialog:separator{ text = t("labelSettings") }

  dialog:combobox{
    id = "language",
    option = currentLang == "ru" and "Русский" or "English",
    options = { "English", "Русский" },
    onchange = function()
      local newLang = (dialog.data.language == "Русский") and "ru" or "en"
      if newLang ~= currentLang then
        setLanguage(newLang)
        dialog:close()
        showDialog()
      end
    end,
  }

  dialog:show{ wait = false }
end

showDialog = function()
  buildDialog()
end

function init(plugin)
  currentPlugin = plugin
  core = dofile(app.fs.joinPath(plugin.path, "core.lua"))
  core.setReferenceDirectory(plugin.path)
  plugin:newCommand{
    id = "TileGenOpen",
    title = "TileGen",
    group = "edit_new",
    onclick = showDialog,
  }
end

function exit(plugin) end
