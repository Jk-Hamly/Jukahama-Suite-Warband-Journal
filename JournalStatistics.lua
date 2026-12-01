local addonName, ns = ...
local Jukahama = Jukahama

local L = Jukahama.L

-- The journal's statistics: the character pane's Statistics tab for the whole warband, as a
-- character table (JournalCharacterTable.lua): every statistic down the left page, under its
-- categories in the order the character pane shows them, and a column per character with its
-- value of each, written as the character pane writes it (a count above 0, else "--"). This
-- character's values are read live; the others' are what was captured as each one played
-- (JournalCapture.lua).
-- UNVERIFIED: the statistics globals (GetStatisticsCategoryList, GetCategoryInfo,
-- GetCategoryNumAchievements, GetStatistic, GetAchievementInfo) have no documented signature;
-- they are called as Forever's own Statistics tab (Blizzard_Statistics) calls them.
local Statistics = {}
ns.Pages = ns.Pages or {}
ns.Pages.statistics = Statistics
Statistics.title = L["Statistics"]

-- The game's parent ID of a top category.
local ROOT_CATEGORY_ID = -1
-- What the character pane writes for a statistic with no count.
local NO_VALUE = "--"

local characterTable
-- The table's rows, built once a session (the statistics do not change): each category, then
-- its statistics.
local entries
local isRefreshQueued = false

-- Returns the statistics' categories in the character pane's order (top categories by their
-- place in the game's list, each followed by the categories under it), with their depths.
local function GetOrderedCategories()
  local source = GetStatisticsCategoryList()
  local keys = {}
  for key, categoryID in pairs(source) do
    if type(key) == "number" and categoryID then
      keys[#keys + 1] = key
    end
  end
  table.sort(keys)
  local roots, children = {}, {}
  for _, key in ipairs(keys) do
    local categoryID = source[key]
    local _, parentID = GetCategoryInfo(categoryID)
    if parentID == ROOT_CATEGORY_ID then
      roots[#roots + 1] = categoryID
    else
      children[parentID] = children[parentID] or {}
      table.insert(children[parentID], categoryID)
    end
  end
  local ordered, depths = {}, {}
  local function Add(categoryID, depth)
    ordered[#ordered + 1] = categoryID
    depths[#ordered] = depth
    for _, childID in ipairs(children[categoryID] or {}) do
      Add(childID, depth + 1)
    end
  end
  for _, categoryID in ipairs(roots) do
    Add(categoryID, 0)
  end
  return ordered, depths
end

-- Returns the table's rows (see entries), building them the first time; a category with no
-- statistic of its own or under it is left out.
local function BuildEntries()
  if entries then
    return entries
  end
  local all = {}
  local ordered, depths = GetOrderedCategories()
  for index, categoryID in ipairs(ordered) do
    all[#all + 1] = { isCategory = true, name = (GetCategoryInfo(categoryID)) or UNKNOWN,
      depth = depths[index] }
    for statIndex = 1, GetCategoryNumAchievements(categoryID) do
      local _, skip, statID = GetStatistic(categoryID, statIndex)
      if not skip and statID then
        all[#all + 1] = { statID = statID, depth = depths[index],
          name = select(2, GetAchievementInfo(statID)) or UNKNOWN }
      end
    end
  end
  entries = {}
  for index, entry in ipairs(all) do
    local isKept = not entry.isCategory
    -- A category stays when a statistic follows before the next category at its depth or above.
    local after = index + 1
    while not isKept and all[after] and not (all[after].isCategory
        and all[after].depth <= entry.depth) do
      isKept = not all[after].isCategory
      after = after + 1
    end
    if isKept then
      entries[#entries + 1] = entry
    end
  end
  return entries
end

-- Returns a character's value of a statistic as the character pane writes it: this character's
-- live, the others' as captured.
local function GetValue(character, entry)
  local quantity
  if character.isPlayer then
    quantity = GetStatistic(entry.statID)
  else
    quantity = character.record.statistics[entry.statID]
  end
  local value = tonumber(quantity)
  return value and value > 0 and tostring(value) or NO_VALUE
end

-- This character's statistics changed: refreshes the values on show on the next frame.
local function OnCriteriaUpdate()
  if not isRefreshQueued then
    isRefreshQueued = true
    C_Timer.After(0, function()
      isRefreshQueued = false
      if characterTable:IsVisible() then
        characterTable:Refresh()
      end
    end)
  end
end

-- Builds the page: its character table.
function Statistics:Create(page)
  characterTable = ns.CharacterTable:Create(page, { title = L["Statistics"],
    section = "statistics", getValue = GetValue })
end

-- Shows every character's statistics, and follows this character's while the page shows.
function Statistics:Show()
  characterTable:Show(BuildEntries())
  ns.module:RegisterEvent("CRITERIA_UPDATE", OnCriteriaUpdate)
end

-- Stops following the statistics.
function Statistics:Hide()
  ns.module:UnregisterEvent("CRITERIA_UPDATE")
end
