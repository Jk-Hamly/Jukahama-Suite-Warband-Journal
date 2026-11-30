local addonName, ns = ...
local Jukahama = Jukahama

local L = Jukahama.L
local Style = Jukahama.Style
local Spellbook = Style.Spellbook

-- The journal's dungeon journal: on the left page every dungeon and raid (ns.BOSS_LOOT, from
-- ForeverDB.net, credited on the options' Credits page) in level order, under a search; on the
-- right page the chosen one's loot page (ns.LootPage): its entrance on a card (the Map module's
-- location card, when it is loaded), then its bosses in order, each with its portrait and the
-- drops that are its own alone (no other boss's, no world drops) and how often.
local Dungeons = {}
ns.Pages = ns.Pages or {}
ns.Pages.dungeons = Dungeons
Dungeons.title = L["Dungeons and Raids"]

-- The section each kind of instance is listed under.
local KIND_TITLES = { dungeon = L["Dungeons"], raid = L["Raids"] }

local instanceList, lootPage
local selected = 1
-- The search box over the instance list, what is typed in it (lower case, "" for none), whether
-- the list is due to be filtered again, items' names in lower case (false when the game has
-- none), and the items the search has asked the game for.
local searchBox
local searchText = ""
-- The suggestions under the search box: their panel and rows, the best matches (each with its
-- instance's index, the boss and item it leads to, and its name and detail), the one Enter
-- picks, and the function that starts their wait to close by themselves (Style:AutoClose).
local suggestionPanel
local suggestionRows = {}
local suggestions = {}
local highlighted = 1
local restartAutoClose
local isSearchQueued = false
local itemNames, requested = {}, {}

-- Returns an item's name in lower case, or nil while the game has none; asks the game for it the
-- first time.
local function GetItemSearchName(itemID)
  local name = itemNames[itemID]
  if name == nil then
    name = C_Item.GetItemNameByID(itemID)
    if name then
      name = name:lower()
      itemNames[itemID] = name
    elseif not requested[itemID] then
      -- shortcut: the first search asks for every item not cached yet (about 1,600 at most, once
      -- a session); spread the requests over frames if that ever shows as a hitch.
      requested[itemID] = true
      C_Item.RequestLoadItemDataByID(itemID)
    end
  end
  return name or nil
end

-- Returns whether an instance matches the search (its name, a boss's, or one of a boss's drops),
-- the first boss it matches by (nil when its own name matches) and the item, when a drop's name
-- matched.
local function MatchInstance(instance)
  if instance.name:lower():find(searchText, 1, true) then
    return true, nil, nil
  end
  for _, boss in ipairs(instance.bosses) do
    if boss.name:lower():find(searchText, 1, true) then
      return true, boss.name, nil
    end
    for itemID in boss.loot:gmatch("(%d+):") do
      itemID = tonumber(itemID)
      local name = GetItemSearchName(itemID)
      if name and name:find(searchText, 1, true) then
        return true, boss.name, itemID
      end
    end
  end
  return false, nil, nil
end

-- Returns the instance list's rows: a title over each kind, then its instances; while searching,
-- only the instances that match, each with the boss it matched by.
local function BuildInstanceEntries()
  local entries, lastKind = {}, nil
  for index, instance in ipairs(ns.BOSS_LOOT) do
    local isMatch, boss, item = true, nil, nil
    if searchText ~= "" then
      isMatch, boss, item = MatchInstance(instance)
    end
    if isMatch then
      if instance.kind ~= lastKind then
        lastKind = instance.kind
        entries[#entries + 1] = { title = KIND_TITLES[instance.kind] or instance.kind }
      end
      entries[#entries + 1] = { index = index, name = instance.name, levels = instance.levels,
        boss = boss, item = item, isSelected = index == selected }
    end
  end
  if #entries == 0 then
    entries[1] = { title = L["No matches"] }
  end
  return entries
end

-- Shows the chosen instance's loot on the right page, at its item (itemID) or boss (bossName)
-- when given, that row pulsing, and marks it in the list.
local function ShowInstance(bossName, itemID)
  Style:SetListEntries(instanceList, BuildInstanceEntries())
  lootPage:ShowInstance(ns.BOSS_LOOT[selected], bossName, itemID)
end

-- An instance was clicked: shows its loot, at the boss or item the search matched it by.
local function OnInstanceClick(row)
  if row.index and (row.index ~= selected or row.boss) then
    C_Sound.PlaySound(Style.ClickSounds.ON)
    selected = row.index
    ShowInstance(row.boss, row.item)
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
  row.boss = entry.boss
  row.item = entry.item
  if isTitle then
    row.title:SetText(entry.title)
    Style:SetRowSelected(row, false)
  else
    row.name:SetText(entry.name)
    row.levels:SetText(entry.levels)
    Style:SetRowSelected(row, entry.isSelected)
  end
end

-- Adds a suggestion; returns true once there are as many as are shown.
local function AddSuggestion(suggestion)
  suggestions[#suggestions + 1] = suggestion
  return #suggestions >= ns.Look.SUGGESTION_COUNT
end

-- Finds the best matches for the search: instances by name, then bosses, then items, each in
-- level order, as many as are shown.
local function FindSuggestions()
  wipe(suggestions)
  highlighted = 1
  if searchText == "" then
    return
  end
  for index, instance in ipairs(ns.BOSS_LOOT) do
    if instance.name:lower():find(searchText, 1, true)
        and AddSuggestion({ index = index, name = instance.name, detail = instance.levels,
          atlas = ns.Look.SUGGESTION_ICONS[instance.kind] }) then
      return
    end
  end
  for index, instance in ipairs(ns.BOSS_LOOT) do
    for _, boss in ipairs(instance.bosses) do
      if boss.name:lower():find(searchText, 1, true) and AddSuggestion({ index = index,
          boss = boss.name, name = boss.name, detail = instance.name,
          atlas = ns.Look.SUGGESTION_ICONS.boss }) then
        return
      end
    end
  end
  for index, instance in ipairs(ns.BOSS_LOOT) do
    for _, boss in ipairs(instance.bosses) do
      for itemID in boss.loot:gmatch("(%d+):") do
        itemID = tonumber(itemID)
        local name = GetItemSearchName(itemID)
        if name and name:find(searchText, 1, true) and AddSuggestion({ index = index,
            boss = boss.name, item = itemID, name = C_Item.GetItemNameByID(itemID) or name,
            detail = instance.name, icon = C_Item.GetItemIconByID(itemID) }) then
          return
        end
      end
    end
  end
end

-- Shows the suggestions under the search box, the one Enter picks marked; none hides the panel.
-- While any show, they close by themselves once the pointer has been off them a while.
local function ShowSuggestions()
  local shown = #suggestions
  for i, row in ipairs(suggestionRows) do
    local suggestion = suggestions[i]
    if suggestion then
      row.suggestion = suggestion
      row.label:SetText(suggestion.name)
      row.detail:SetText(suggestion.detail)
      if suggestion.atlas then
        row.icon:SetAtlas(suggestion.atlas)
      else
        row.icon:SetTexture(suggestion.icon)
      end
      Style:SetRowSelected(row, i == highlighted)
      row:Show()
    else
      row:Hide()
    end
  end
  local padding = ns.Look.SUGGESTION_PADDING
  suggestionPanel:SetHeight(padding * 2 + shown * Style.List.ROW_HEIGHT)
  suggestionPanel:SetShown(shown > 0)
  if shown > 0 and restartAutoClose then
    restartAutoClose()
  end
end

-- Closes the suggestions; the typed text and the filtered list stay.
local function CloseSuggestions()
  wipe(suggestions)
  ShowSuggestions()
end

-- Filters the instance list by the search, and updates the suggestions while the search is in
-- use (typing in it, or its suggestions open): a name arriving later never reopens them.
local function ApplySearch()
  isSearchQueued = false
  Style:SetListEntries(instanceList, BuildInstanceEntries())
  if searchBox:HasFocus() or suggestionPanel:IsShown() then
    FindSuggestions()
    ShowSuggestions()
  end
end

-- Filters the instance list on the next frame, once however many changes come before it.
local function QueueSearch()
  if not isSearchQueued then
    isSearchQueued = true
    C_Timer.After(0, ApplySearch)
  end
end

-- The search changed (typing, or the box's clear button).
local function OnSearchChanged(box)
  searchText = box:GetText():lower()
  QueueSearch()
end

-- Opens a suggestion's instance at its boss or item, and closes the suggestions.
local function PickSuggestion(suggestion)
  C_Sound.PlaySound(Style.ClickSounds.ON)
  searchBox:ClearFocus()
  CloseSuggestions()
  selected = suggestion.index
  ShowInstance(suggestion.boss, suggestion.item)
end

-- Enter in the search opens the marked suggestion.
local function OnSearchEnterPressed()
  local suggestion = suggestions[highlighted]
  if suggestion then
    PickSuggestion(suggestion)
  elseif searchText ~= "" then
    Jukahama:Debug(("Warband Journal: nothing matches %q"):format(searchText))
  end
end

-- The up and down arrows move the mark through the suggestions.
local function OnSearchArrowPressed(_, key)
  local shown = #suggestions
  if shown == 0 then
    return
  end
  if key == "UP" then
    highlighted = highlighted > 1 and highlighted - 1 or shown
  elseif key == "DOWN" then
    highlighted = highlighted < shown and highlighted + 1 or 1
  end
  ShowSuggestions()
end

-- A clicked suggestion is picked.
local function OnSuggestionClick(row)
  PickSuggestion(row.suggestion)
end

-- Builds the suggestions' panel under the search box, over the instance list.
local function CreateSuggestions(left)
  local Look = ns.Look
  local padding = Look.SUGGESTION_PADDING
  suggestionPanel = CreateFrame("Frame", nil, left, Style.Templates.FLOATING_PANEL)
  suggestionPanel:SetPoint("TOPLEFT", searchBox, "BOTTOMLEFT", -Style.Toolbar.SEARCH_INSET, 0)
  suggestionPanel:SetPoint("RIGHT", searchBox, "RIGHT")
  suggestionPanel:SetFrameLevel(instanceList:GetFrameLevel() + Look.SUGGESTION_FRAME_LEVEL)
  suggestionPanel:EnableMouse(true)
  suggestionPanel:Hide()
  Style:RegisterPopup(suggestionPanel)
  restartAutoClose = Style:AutoClose(suggestionPanel, searchBox, function()
    return #suggestions > 0
  end, CloseSuggestions)
  local rowHeight = Style.List.ROW_HEIGHT
  for i = 1, Look.SUGGESTION_COUNT do
    local row = CreateFrame("Button", nil, suggestionPanel)
    row:SetHeight(rowHeight)
    row:SetPoint("TOPLEFT", padding, -(padding + (i - 1) * rowHeight))
    row:SetPoint("RIGHT", -padding, 0)
    -- Where it is on the right, whole; the name fills what is left and is cut short.
    local detail = Style:CreateText(row, "SMALL")
    detail:SetPoint("RIGHT")
    detail:SetJustifyH("RIGHT")
    row.detail = detail
    -- What it leads to (an instance, a boss or an item), then its name.
    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(Look.SUGGESTION_ICON_SIZE, Look.SUGGESTION_ICON_SIZE)
    icon:SetPoint("LEFT", Style.Toolbar.SEARCH_INSET, 0)
    row.icon = icon
    local label = Style:CreateText(row, "BODY")
    label:SetPoint("LEFT", icon, "RIGHT", Style.Layout.SPACING, 0)
    label:SetPoint("RIGHT", detail, "LEFT", -Style.Layout.SPACING, 0)
    label:SetWordWrap(false)
    row.label = label
    Style:SetUpRowHighlight(row)
    row:SetScript("OnClick", OnSuggestionClick)
    row:Hide()
    suggestionRows[i] = row
  end
end

-- An item's data arrived: searches again if the search was waiting for its name.
local function OnItemLoaded(itemID, success)
  if requested[itemID] then
    requested[itemID] = nil
    local name = success and C_Item.GetItemNameByID(itemID)
    itemNames[itemID] = name and name:lower() or false
    if searchText ~= "" then
      QueueSearch()
    end
  end
end

-- Builds the page's parts on its two halves of the book.
function Dungeons:Create(page)
  local Look = ns.Look
  local left, right = Style:CreateSpellbookPages(page)

  local _, line = Style:AddSpellbookHeading(left, L["Dungeons and Raids"])
  local listRight = -Style.Layout.SCROLLBAR_GAP + Spellbook.SCROLLBAR_SHIFT
  -- The search stays at the top of the page, over the list that scrolls.
  searchBox = Style:CreateSearchBox(left)
  searchBox:SetPoint("TOPLEFT", line, "BOTTOMLEFT", Style.Toolbar.SEARCH_INSET,
    -Spellbook.HEADING_GAP)
  searchBox:SetPoint("RIGHT", left, "RIGHT", listRight, 0)
  searchBox.Instructions:SetText(L["Search dungeons, bosses, items"])
  searchBox:HookScript("OnTextChanged", OnSearchChanged)
  searchBox:HookScript("OnEnterPressed", OnSearchEnterPressed)
  searchBox:HookScript("OnArrowPressed", OnSearchArrowPressed)
  local view
  instanceList, view = Style:CreateScrollList(left, Look.CATEGORY_HEIGHT)
  instanceList:SetPoint("TOPLEFT", searchBox, "BOTTOMLEFT", -Style.Toolbar.SEARCH_INSET,
    -Spellbook.HEADING_GAP)
  instanceList:SetPoint("BOTTOMRIGHT", listRight, 0)
  view:SetElementInitializer("Button", InitInstanceRow)
  CreateSuggestions(left)

  lootPage = ns.LootPage:Create(right)
  ns.LootPage:SetItemListener(OnItemLoaded)
end

-- Fills the page; boss (a table with the instance's map table ID, instanceID, and a boss's name,
-- name) picks that instance and starts its loot at that boss.
function Dungeons:Show(boss)
  if boss then
    local instance, index = ns.LootPage:FindInstance(boss.instanceID, boss.name)
    if instance then
      selected = index
      ShowInstance(boss.name)
      return
    end
    Jukahama:Debug(("Warband Journal: no instance %d"):format(boss.instanceID))
  end
  ShowInstance()
end

-- Closes the search's suggestions as the page hides.
function Dungeons:Hide()
  CloseSuggestions()
end
