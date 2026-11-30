local addonName, ns = ...
local Jukahama = Jukahama

local L = Jukahama.L
local Style = Jukahama.Style
local Spellbook = Style.Spellbook
local GameTooltip = GameTooltip

-- The journal's dungeon journal: on the left page every dungeon and raid (ns.BOSS_LOOT, from
-- ForeverDB.net, credited on the options' Credits page) in level order; on the right page the
-- chosen one's entrance on a card (the Map module's location card, when it is loaded), then its
-- bosses in order, each with its portrait and the drops that are its own alone (no other
-- boss's, no world drops) and how often. Items the game has not loaded yet show once it sends
-- them.
local Dungeons = {}
ns.Pages = ns.Pages or {}
ns.Pages.dungeons = Dungeons
Dungeons.title = L["Dungeons and Raids"]

-- The module whose map draws the entrance card.
local MAP_MODULE = "Map"

-- The section each kind of instance is listed under.
local KIND_TITLES = { dungeon = L["Dungeons"], raid = L["Raids"] }

local instanceList, lootList, lootHeading, lootLine
-- The entrance card under the dungeon's name (the Map module's location card; nil without it).
local card
local selected = 1
-- Items on show whose name the game is still loading, items it could not load (asked no more),
-- and whether a redraw is queued.
local waiting, failed = {}, {}
local isRedrawQueued = false

-- Returns the instance list's rows: a title over each kind, then its instances.
local function BuildInstanceEntries()
  local entries, lastKind = {}, nil
  for index, instance in ipairs(ns.BOSS_LOOT) do
    if instance.kind ~= lastKind then
      lastKind = instance.kind
      entries[#entries + 1] = { title = KIND_TITLES[instance.kind] or instance.kind }
    end
    entries[#entries + 1] = { index = index, name = instance.name, levels = instance.levels,
      isSelected = index == selected }
  end
  return entries
end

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

-- Draws the instance's entrance on the card; returns whether there is one to show (no card
-- without the Map module, no entrance for some instances). The card shows in the loot list's
-- first row, so it scrolls with the loot.
local function ShowEntrance(instance)
  if not card or not card.preview:ShowDungeon(instance.id, ns.Look.CARD_MAP_LEVEL) then
    return false
  end
  local mapInfo = card.preview.uiMapID and C_Map.GetMapInfo(card.preview.uiMapID)
  local location = card.preview.locationName or (mapInfo and mapInfo.name)
  card.label:SetText(location and L["Entrance: %s"]:format(location) or L["Entrance"])
  return true
end

-- Shows the chosen instance's entrance, bosses and their loot, and marks it in the list.
local function ShowInstance()
  local Style = Jukahama.Style
  local instance = ns.BOSS_LOOT[selected]
  wipe(waiting)
  lootHeading:SetText(instance.name)
  local hasCard = ShowEntrance(instance)
  Style:SetListEntries(instanceList, BuildInstanceEntries())
  Style:SetListEntries(lootList, BuildLootEntries(instance, hasCard))
  lootList:ScrollToBegin()
end

-- An instance was clicked: shows its loot.
local function OnInstanceClick(row)
  if row.index and row.index ~= selected then
    C_Sound.PlaySound(Style.ClickSounds.ON)
    selected = row.index
    ShowInstance()
  end
end

-- Shows one instance (or a kind's title) in the left list.
local function InitInstanceRow(row, entry)
  local Look = ns.Look
  if not row.name then
    row.name = Style:CreateSpellbookText(row, Spellbook.FONT_DETAIL)
    row.name:SetPoint("LEFT", Look.CATEGORY_INDENT, 0)
    row.name:SetWordWrap(false)
    row.levels = Style:CreateSpellbookText(row, Spellbook.FONT_DETAIL)
    row.levels:SetPoint("RIGHT")
    row.levels:SetJustifyH("RIGHT")
    row.name:SetPoint("RIGHT", row.levels, "LEFT", -Spellbook.HEADING_GAP, 0)
    row.title = Style:CreateSpellbookText(row, Spellbook.FONT_NAME)
    row.title:SetPoint("LEFT")
    row:SetScript("OnClick", OnInstanceClick)
    Style:SetUpRowHighlight(row)
  end
  local isTitle = entry.title ~= nil
  row.title:SetShown(isTitle)
  row.name:SetShown(not isTitle)
  row.levels:SetShown(not isTitle)
  -- A title is not a choice: no hover, no click.
  row:EnableMouse(not isTitle)
  row.index = entry.index
  if isTitle then
    row.title:SetText(entry.title)
    Style:SetRowSelected(row, false)
  else
    row.name:SetText(entry.name)
    row.levels:SetText(entry.levels)
    Style:SetRowSelected(row, entry.isSelected)
  end
end

-- Shows one boss (a soft bar behind its portrait and name, which stand on a line across the
-- page), an item with its drop chance, or a note, in the right list.
local function InitLootRow(row, entry)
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

-- Redraws the loot rows on show, once the game has sent the items they wait for.
local function Redraw()
  isRedrawQueued = false
  lootList:ForEachFrame(InitLootRow)
end

-- An item's data arrived (or the game could not load it): redraws the rows next frame if one was
-- waiting for it.
local function OnItemDataLoaded(_, _, itemID, success)
  if waiting[itemID] then
    waiting[itemID] = nil
    if not success then
      failed[itemID] = true
      Jukahama:Debug("Warband Journal: the game could not load item", itemID)
    end
    if not isRedrawQueued then
      isRedrawQueued = true
      C_Timer.After(0, Redraw)
    end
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

-- Sets up a loot row's mouse handling the first time it is made.
local function InitLootButton(row, entry)
  if not row.isSetUp then
    row.isSetUp = true
    row:SetScript("OnEnter", OnLootEnter)
    row:SetScript("OnLeave", OnLootLeave)
    row:SetScript("OnClick", OnLootClick)
    Style:SetUpRowHighlight(row)
  end
  InitLootRow(row, entry)
  -- The card sits in the row holding its entry, and leaves a row given another entry.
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

-- Builds the page's parts on its two halves of the book.
function Dungeons:Create(page)
  local Look = ns.Look
  local left, right = Style:CreateSpellbookPages(page)

  local _, line = Style:AddSpellbookHeading(left, L["Dungeons and Raids"])
  local view
  instanceList, view = Style:CreateScrollList(left, Look.CATEGORY_HEIGHT)
  instanceList:SetPoint("TOPLEFT", line, "BOTTOMLEFT", 0, -Spellbook.HEADING_GAP)
  instanceList:SetPoint("BOTTOMRIGHT", -Style.Layout.SCROLLBAR_GAP + Spellbook.SCROLLBAR_SHIFT, 0)
  view:SetElementInitializer("Button", InitInstanceRow)

  lootHeading, lootLine = Style:AddSpellbookHeading(right, "")
  -- The entrance card: the Map module's location card (a soft link), so none without it.
  local map = Jukahama:GetModule(MAP_MODULE)
  if map and map.isEnabled and map.CreateLocationCard then
    card = map:CreateLocationCard(right)
    card:SetHeight(Look.CARD_HEIGHT)
  else
    Jukahama:Debug("Warband Journal: no map module, so no entrance card")
  end
  lootList, view = Style:CreateScrollList(right, Spellbook.ENTRY_HEIGHT)
  lootList:SetPoint("TOPLEFT", lootLine, "BOTTOMLEFT", 0, -Spellbook.HEADING_GAP)
  lootList:SetPoint("BOTTOMRIGHT", -Style.Layout.SCROLLBAR_GAP + Spellbook.SCROLLBAR_SHIFT, 0)
  view:SetElementInitializer("Button", InitLootButton)
  -- The card's row fits the card and a gap under it; a boss's row is taller than an item's, to
  -- fit its portrait.
  view:SetElementExtentCalculator(function(_, entry)
    if entry.isCard then
      return Look.CARD_HEIGHT + Spellbook.HEADING_GAP
    end
    return entry.boss and Look.BOSS_ROW_HEIGHT or Spellbook.ENTRY_HEIGHT
  end)
end

-- Fills the page and follows item data arriving while it shows.
function Dungeons:Show()
  -- The event C_Item.RequestLoadItemDataByID answers with.
  ns.module:RegisterEvent("ITEM_DATA_LOAD_RESULT", OnItemDataLoaded)
  ShowInstance()
end

-- Stops following item data.
function Dungeons:Hide()
  ns.module:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
end
