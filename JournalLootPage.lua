local addonName, ns = ...
local Jukahama = Jukahama

local L = Jukahama.L
local Style = Jukahama.Style
local Spellbook = Style.Spellbook
local GameTooltip = GameTooltip

-- One page of an instance's loot, in the spellbook style: the instance's name, its entrance card
-- (the Map module's location card, when it runs) and each boss with its own drops, scrolling. The
-- dungeon page's right half is one; the page beside the map that a boss marker opens is another.
local LootPage = {}
ns.LootPage = LootPage

-- The module whose map draws the entrance card.
local MAP_MODULE = "Map"

-- Bosses the map data names otherwise than the loot data (lower case): the map's name -> the
-- journal's, for the map's boss markers that open a page on their boss.
local MAP_BOSS_NAMES = {
  ["gelihast"] = "geilhast",
  ["baelog"] = "the lost dwarves",
  ["anger'rel"] = "the seven",
  ["ras frostwhisper"] = "ras frostwhisperer",
  ["vem"] = "silithid royalty",
  ["emperor vek'nilash"] = "twin emperors",
}

-- Items the game could not load (asked no more), the pages made, how many of them show, and a
-- function told of every item that arrives (the dungeon page's search), if any.
local failed = {}
local pages = {}
local shownCount = 0
local itemListener

-- Returns the loot list's rows for one instance: its entrance card first when it has one
-- (hasCard), then each boss and its items.
local function BuildLootEntries(instance, hasCard)
  local entries = {}
  if hasCard then
    entries[1] = { isCard = true }
  end
  for _, boss in ipairs(instance.bosses) do
    entries[#entries + 1] = { boss = boss.name, portrait = boss.portrait }
    local count = 0
    for itemID, chance in boss.loot:gmatch("(%d+):([%d%.]+)") do
      count = count + 1
      entries[#entries + 1] = { itemID = tonumber(itemID), chance = tonumber(chance) }
    end
    if count == 0 then
      entries[#entries + 1] = { note = L["No drops of its own recorded."] }
    end
  end
  return entries
end

-- Draws the instance's entrance on the page's card; returns whether there is one to show (no
-- card without the Map module, no entrance for some instances). The card shows in the loot list's
-- first row, so it scrolls with the loot.
local function ShowEntrance(page, instance)
  local card = page.card
  if not card or not card.preview:ShowDungeon(instance.id, ns.Look.CARD_MAP_LEVEL) then
    return false
  end
  local mapInfo = card.preview.uiMapID and C_Map.GetMapInfo(card.preview.uiMapID)
  local location = card.preview.locationName or (mapInfo and mapInfo.name)
  card.label:SetText(location and L["Entrance: %s"]:format(location) or L["Entrance"])
  return true
end

-- Returns the loot list row of a boss named as the journal or the map data names it, or nil.
local function FindBossRow(entries, bossName)
  local name = bossName:lower()
  name = MAP_BOSS_NAMES[name] or name
  for index, entry in ipairs(entries) do
    if entry.boss and entry.boss:lower() == name then
      return index
    end
  end
  return nil
end

-- Shows one boss (a soft bar behind its portrait and name, which stand on a line across the
-- page), an item with its drop chance, or a note; waiting holds the items still loading.
local function InitLootRow(row, entry, waiting)
  local Look = ns.Look
  if not row.boss then
    row.bossLine = row:CreateTexture(nil, "ARTWORK")
    row.bossLine:SetAtlas(Spellbook.DIVIDER_ATLAS)
    row.bossLine:SetHeight(Spellbook.DIVIDER_HEIGHT)
    row.bossLine:SetPoint("BOTTOMLEFT", 0, Spellbook.HEADING_GAP)
    row.bossLine:SetPoint("RIGHT")
    row.bossBand = row:CreateTexture(nil, "BACKGROUND")
    row.bossBand:SetTexture(Look.BOSS_BAND_FILE)
    row.bossBand:SetTexCoord(unpack(Look.BOSS_BAND_TEXCOORD))
    row.portrait = row:CreateTexture(nil, "ARTWORK")
    row.portrait:SetSize(Look.BOSS_PORTRAIT_SIZE[1], Look.BOSS_PORTRAIT_SIZE[2])
    -- Stands on the line's stroke, which runs through the middle of its art.
    row.portrait:SetPoint("BOTTOMLEFT", row.bossLine, "TOPLEFT", Spellbook.ENTRY_TEXT_GAP,
      Look.BOSS_PORTRAIT_RAISE - Spellbook.DIVIDER_HEIGHT / 2)
    row.boss = Style:CreateSpellbookText(row, Spellbook.FONT_NAME)
    row.boss:SetPoint("BOTTOMLEFT", row.bossLine, "TOPLEFT", Spellbook.ENTRY_TEXT_GAP
      + Look.BOSS_PORTRAIT_SIZE[1], 0)
    row.boss:SetWordWrap(false)
    -- The glow sits behind the name alone, as wide as the name with room round it.
    local pad = Look.BOSS_BAND_PAD
    row.bossBand:SetPoint("TOPLEFT", row.boss, "TOPLEFT", -pad[1], pad[2])
    row.bossBand:SetPoint("BOTTOMRIGHT", row.boss, "BOTTOMRIGHT", pad[1], -pad[2])
    row.note = Style:CreateSpellbookText(row, Spellbook.FONT_DETAIL)
    row.note:SetPoint("LEFT", Spellbook.ENTRY_TEXT_GAP / 2, 0)
  end
  local itemID = entry.itemID
  row.itemID = itemID
  row.boss:SetShown(entry.boss ~= nil)
  row.bossLine:SetShown(entry.boss ~= nil)
  row.portrait:SetShown(entry.boss ~= nil)
  row.bossBand:SetShown(entry.boss ~= nil)
  if entry.boss then
    -- The Adventure Guide's own portrait, or its question mark for a boss it has none of.
    row.portrait:SetTexture(entry.portrait or Look.BOSS_PORTRAIT_DEFAULT)
  end
  row.note:SetShown(entry.note ~= nil)
  row.boss:SetText(entry.boss or "")
  row.note:SetText(entry.note or "")
  if not itemID then
    if row.icon then
      row.icon:Hide()
      row.iconFrame:Hide()
      row.name:Hide()
      row.detail:Hide()
      row:SetAlpha(1)
    end
    return
  end
  local name = C_Item.GetItemNameByID(itemID)
  if not name and not failed[itemID] then
    waiting[itemID] = true
    C_Item.RequestLoadItemDataByID(itemID)
  end
  local chance = entry.chance > 0 and L["%s%% drop chance"]:format(entry.chance)
    or L["Drop chance unknown"]
  Style:SetSpellbookEntry(row, C_Item.GetItemIconByID(itemID),
    name or (failed[itemID] and L["Unknown item"]) or L["Loading..."], chance, true)
  row.icon:Show()
  row.iconFrame:Show()
  row.name:Show()
  row.detail:Show()
  -- Loot reads a step smaller than the spellbook's entries; set once per row, the ink again after
  -- (a font object brings its own colour; the name's is set below).
  if not row.hasLootFonts then
    row.hasLootFonts = true
    row.name:SetFontObject(Look.LOOT_FONT_NAME)
    row.detail:SetFontObject(Look.LOOT_FONT_DETAIL)
    Style:ApplySpellbookTextColor(row.detail)
  end
  -- Quality colours are made for dark panels: the plain grades keep the book's ink.
  local quality = C_Item.GetItemQualityByID(itemID)
  if quality and quality >= Enum.ItemQuality.Uncommon then
    -- Its fourth return is the quality's name, not an alpha.
    local r, g, b = C_Item.GetItemQualityColor(quality)
    row.name:SetTextColor(r, g, b)
  else
    Style:ApplySpellbookTextColor(row.name)
  end
end

-- Shows an item's tooltip.
local function OnLootEnter(row)
  if row.itemID then
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(row.itemID)
    GameTooltip:Show()
  end
end

-- Hides the item's tooltip.
local function OnLootLeave(row)
  if GameTooltip:IsOwned(row) then
    GameTooltip:Hide()
  end
end

-- Links or previews an item on a modified click (shift to link it in chat, ctrl to try it on).
local function OnLootClick(row)
  if row.itemID then
    local _, link = C_Item.GetItemInfo(row.itemID)
    if link then
      HandleModifiedItemClick(link)
    end
  end
end

-- The pulse ran its course: its entry pulses no more.
local function OnPulseFinished(animation)
  local row = animation:GetParent():GetParent()
  if row.pulseEntry then
    row.pulseEntry.isPulsing = nil
    row.pulseEntry = nil
  end
  row.pulse:SetAlpha(0)
end

-- Gives a row its pulse: the selected row's glow, brightening and fading a few times.
local function CreatePulse(row)
  local Look = ns.Look
  local pulse = row:CreateTexture(nil, "BACKGROUND", nil, 3)
  pulse:SetAtlas(Style.Atlases.ROW_SELECTED)
  pulse:SetBlendMode("ADD")
  pulse:SetAllPoints()
  pulse:SetAlpha(0)
  local animation = pulse:CreateAnimationGroup()
  for beat = 1, Look.PULSE_COUNT do
    local rise = animation:CreateAnimation("Alpha")
    rise:SetFromAlpha(0)
    rise:SetToAlpha(Look.PULSE_ALPHA)
    rise:SetDuration(Look.PULSE_SECONDS)
    rise:SetSmoothing("IN_OUT")
    rise:SetOrder(beat * 2 - 1)
    local fall = animation:CreateAnimation("Alpha")
    fall:SetFromAlpha(Look.PULSE_ALPHA)
    fall:SetToAlpha(0)
    fall:SetDuration(Look.PULSE_SECONDS)
    fall:SetSmoothing("IN_OUT")
    fall:SetOrder(beat * 2)
  end
  animation:SetScript("OnFinished", OnPulseFinished)
  row.pulse, row.pulseAnimation = pulse, animation
end

-- Plays the row's pulse while its entry is marked to pulse, and stops it for any other entry
-- (rows are reused as the list scrolls).
local function UpdatePulse(row, entry)
  if entry.isPulsing then
    if row.pulseEntry ~= entry then
      row.pulseEntry = entry
      row.pulseAnimation:Stop()
      row.pulseAnimation:Play()
    end
  elseif row.pulseEntry then
    row.pulseEntry = nil
    row.pulseAnimation:Stop()
    row.pulse:SetAlpha(0)
  end
end

-- Shows one entry in a page's loot list, setting up the row's mouse handling the first time.
local function InitLootButton(page, row, entry)
  if not row.isSetUp then
    row.isSetUp = true
    row:SetScript("OnEnter", OnLootEnter)
    row:SetScript("OnLeave", OnLootLeave)
    row:SetScript("OnClick", OnLootClick)
    Style:SetUpRowHighlight(row)
    CreatePulse(row)
  end
  InitLootRow(row, entry, page.waiting)
  UpdatePulse(row, entry)
  -- The card sits in the row holding its entry, and leaves a row given another entry.
  local card = page.card
  if entry.isCard then
    card:SetParent(row)
    card:ClearAllPoints()
    card:SetPoint("TOPLEFT")
    card:SetPoint("TOPRIGHT")
    card:Show()
  elseif card and card:GetParent() == row then
    card:Hide()
  end
  -- Only items react to the pointer; a row turned header drops a hover it had as an item.
  row:EnableMouse(entry.itemID ~= nil)
  if not entry.itemID then
    row.hoverHighlight:Hide()
  end
  Style:SetRowSelected(row, false)
end

-- Redraws a page's loot rows on show, once the game has sent the items they wait for.
local function Redraw(page)
  page.isRedrawQueued = false
  page.list:ForEachFrame(page.initRow)
end

-- An item's data arrived (or the game could not load it): redraws next frame each page that was
-- waiting for it, and tells the listener.
local function OnItemDataLoaded(_, _, itemID, success)
  if itemListener then
    itemListener(itemID, success)
  end
  for _, page in ipairs(pages) do
    if page.waiting[itemID] then
      page.waiting[itemID] = nil
      if not success and not failed[itemID] then
        failed[itemID] = true
        Jukahama:Debug("Warband Journal: the game could not load item", itemID)
      end
      if not page.isRedrawQueued then
        page.isRedrawQueued = true
        C_Timer.After(0, page.redraw)
      end
    end
  end
end

-- Follows item data while any page shows (the event C_Item.RequestLoadItemDataByID answers
-- with), and stops when none does.
local function OnPageShown()
  shownCount = shownCount + 1
  if shownCount == 1 then
    ns.module:RegisterEvent("ITEM_DATA_LOAD_RESULT", OnItemDataLoaded)
  end
end

local function OnPageHidden()
  shownCount = shownCount - 1
  if shownCount == 0 then
    ns.module:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
  end
end

-- Sets the function told of every item that arrives (itemID, success) while a page shows.
function LootPage:SetItemListener(listener)
  itemListener = listener
end

-- Builds a loot page in area (a spellbook page's writing area): its heading, entrance card and
-- scrolling list. Returns the page.
function LootPage:Create(area)
  local Look = ns.Look
  local page = setmetatable({ area = area, waiting = {}, isRedrawQueued = false },
    { __index = LootPage })
  page.redraw = function()
    Redraw(page)
  end
  page.initRow = function(row, entry)
    InitLootRow(row, entry, page.waiting)
  end
  local line
  page.heading, line = Style:AddSpellbookHeading(area, "")
  -- The entrance card: the Map module's location card (a soft link), so none without it.
  local map = Jukahama:GetModule(MAP_MODULE)
  if map and map.isEnabled and map.CreateLocationCard then
    page.card = map:CreateLocationCard(area)
    page.card:SetHeight(Look.CARD_HEIGHT)
  else
    Jukahama:Debug("Warband Journal: no map module, so no entrance card")
  end
  local list, view = Style:CreateScrollList(area, Spellbook.ENTRY_HEIGHT)
  list:SetPoint("TOPLEFT", line, "BOTTOMLEFT", 0, -Spellbook.HEADING_GAP)
  list:SetPoint("BOTTOMRIGHT", -Style.Layout.SCROLLBAR_GAP + Spellbook.SCROLLBAR_SHIFT, 0)
  view:SetElementInitializer("Button", function(row, entry)
    InitLootButton(page, row, entry)
  end)
  -- The card's row fits the card and a gap under it; a boss's row is taller than an item's, to
  -- fit its portrait.
  view:SetElementExtentCalculator(function(_, entry)
    if entry.isCard then
      return Look.CARD_HEIGHT + Spellbook.HEADING_GAP
    end
    return entry.boss and Look.BOSS_ROW_HEIGHT or Spellbook.ENTRY_HEIGHT
  end)
  page.list = list
  area:HookScript("OnShow", OnPageShown)
  area:HookScript("OnHide", OnPageHidden)
  if area:IsVisible() then
    OnPageShown()
  end
  pages[#pages + 1] = page
  return page
end

-- Returns the loot list row of an item, or nil.
local function FindItemRow(entries, itemID)
  for index, entry in ipairs(entries) do
    if entry.itemID == itemID then
      return index
    end
  end
  return nil
end

-- Shows an instance's entrance, bosses and their loot. Given an item (itemID) the list scrolls to
-- it, centred, else given a boss (bossName, as the journal or the map data names it) to its
-- header, and that row pulses softly; with neither, or neither found, the list starts at the top.
function LootPage:ShowInstance(instance, bossName, itemID)
  wipe(self.waiting)
  self.heading:SetText(instance.name)
  local entries = BuildLootEntries(instance, ShowEntrance(self, instance))
  local row = itemID and FindItemRow(entries, itemID)
  local alignment = ScrollBoxConstants.AlignCenter
  if not row and bossName then
    row = FindBossRow(entries, bossName)
    alignment = ScrollBoxConstants.AlignBegin
  end
  if row then
    entries[row].isPulsing = true
  end
  Style:SetListEntries(self.list, entries)
  if row then
    self.list:ScrollToElementDataIndex(row, alignment, 0, true)
  else
    if bossName or itemID then
      Jukahama:Debug(("Warband Journal: %s not found in %s"):format(
        tostring(bossName or itemID), instance.name))
    end
    self.list:ScrollToBegin()
  end
end

-- Returns the instance (an ns.BOSS_LOOT entry) whose map table ID is instanceID, and its index:
-- of an instance split into wings sharing that ID (Scarlet Monastery), the wing with bossName
-- (as the journal or the map data names it), else the first.
function LootPage:FindInstance(instanceID, bossName)
  local name = bossName and bossName:lower()
  name = name and MAP_BOSS_NAMES[name] or name
  local first, firstIndex
  for index, instance in ipairs(ns.BOSS_LOOT) do
    if instance.id == instanceID then
      if not name then
        return instance, index
      end
      for _, boss in ipairs(instance.bosses) do
        if boss.name:lower() == name then
          return instance, index
        end
      end
      if not first then
        first, firstIndex = instance, index
      end
    end
  end
  return first, firstIndex
end
