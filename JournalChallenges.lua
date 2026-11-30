local addonName, ns = ...
local Jukahama = Jukahama

local L = Jukahama.L
local Style = Jukahama.Style
local Spellbook = Style.Spellbook

-- The journal's Legacy challenges (the game's achievements, which reward Legacy points): on the
-- left page the Legacy track (JournalLegacyTrack.lua) and the categories, scrolling together; on
-- the right page how many of the chosen category's challenges are completed, then the
-- challenges, completed and not, with their Legacy points and progress. As in Blizzard's Legacy
-- window, a challenge counts as completed only when this character earned it.
-- UNVERIFIED: the achievement globals (GetCategoryList, GetCategoryInfo,
-- GetCategoryNumAchievements, GetAchievementInfo, GetAchievementNumCriteria,
-- GetAchievementCriteriaInfo, GetAchievementCategory) have no documented signature; they are
-- called as Forever's own Legacy and achievement windows call them.
local Challenges = {}
ns.Pages = ns.Pages or {}
ns.Pages.challenges = Challenges
Challenges.title = L["Challenges"]

-- The events that change the challenges, followed while the page shows.
local PAGE_EVENTS = { "ACHIEVEMENT_EARNED", "CRITERIA_UPDATE",
  "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" }

local categoryList, challengeList, categoryHeading, countText
-- The Legacy track, shown in the category list's first row (it scrolls with the categories).
local track
-- Hidden text in a challenge's fonts, which measures how tall its wrapped name and description are.
local measureName, measureDetail
local selectedCategory
-- A challenge to scroll to once its category shows (ShowLegacyChallenge's).
local focusAchievement
local isRefreshQueued = false

-- Returns this character's class's own challenge category, as Blizzard's window opens on.
local function GetDefaultCategory()
  local consts = Constants and Constants.LegacyConsts
  local _, classFile = UnitClass("player")
  return consts and classFile and consts["LEGACY_DEFAULT_CATEGORY_" .. classFile]
end

-- The category list's rows, made once a session (the categories do not change): each top
-- category (Classes, Trade, Dungeons and Raids...) as a heading, then the categories under it
-- that hold challenges, as tiles, CATEGORY_COLUMNS to a row.
local categoryRows

-- Returns a category's tile: its name and its first challenge's icon (the game gives categories
-- none).
local function MakeTile(categoryID)
  return { id = categoryID, name = (GetCategoryInfo(categoryID)),
    icon = select(10, GetAchievementInfo(categoryID, 1)) }
end

-- Returns the category list's rows (see categoryRows), building them the first time.
local function BuildCategoryEntries()
  if categoryRows then
    return categoryRows
  end
  local children, roots = {}, {}
  for _, categoryID in ipairs(GetCategoryList()) do
    local _, parentID = GetCategoryInfo(categoryID)
    if parentID == -1 then
      roots[#roots + 1] = categoryID
    else
      children[parentID] = children[parentID] or {}
      table.insert(children[parentID], categoryID)
    end
  end
  -- The top categories under each heading, in the game's order; the game's Dungeons and Raids
  -- (named as its own DUNGEONS and RAIDS strings) share one.
  local groups, groupOf = {}, {}
  for _, rootID in ipairs(roots) do
    local name = GetCategoryInfo(rootID)
    local key = (name == DUNGEONS or name == RAIDS) and DUNGEONS or rootID
    if not groupOf[key] then
      groupOf[key] = { title = key == DUNGEONS and L["Dungeons and Raids"] or name, roots = {} }
      groups[#groups + 1] = groupOf[key]
    end
    table.insert(groupOf[key].roots, rootID)
  end
  local columns = ns.Look.CATEGORY_COLUMNS
  categoryRows = { { isTrack = true } }
  for _, group in ipairs(groups) do
    -- Each top category itself (when it holds challenges) and every category under it, at any
    -- depth, in the game's order.
    local tiles = {}
    local function Add(categoryID)
      if (GetCategoryNumAchievements(categoryID)) > 0 then
        tiles[#tiles + 1] = MakeTile(categoryID)
      end
      for _, childID in ipairs(children[categoryID] or {}) do
        Add(childID)
      end
    end
    for _, rootID in ipairs(group.roots) do
      Add(rootID)
    end
    if #tiles > 0 then
      categoryRows[#categoryRows + 1] = { title = group.title }
      for first = 1, #tiles, columns do
        local row = {}
        for index = first, math.min(first + columns - 1, #tiles) do
          row[#row + 1] = tiles[index]
        end
        categoryRows[#categoryRows + 1] = { tiles = row }
      end
    end
  end
  return categoryRows
end

-- Returns a challenge's progress: "3 / 5" of its one counted step, or of its steps done.
local function GetProgressText(achievementID)
  local numCriteria = GetAchievementNumCriteria(achievementID)
  if numCriteria == 1 then
    local _, _, _, quantity, reqQuantity = GetAchievementCriteriaInfo(achievementID, 1)
    if reqQuantity and reqQuantity > 1 then
      return L["%d / %d"]:format(quantity or 0, reqQuantity)
    end
    return nil
  end
  local done = 0
  for index = 1, numCriteria do
    if select(3, GetAchievementCriteriaInfo(achievementID, index)) then
      done = done + 1
    end
  end
  return numCriteria > 0 and L["%d / %d"]:format(done, numCriteria) or nil
end

-- Returns the chosen category's challenges (completed and not), with their Legacy points and
-- progress, and how many of them this character completed.
local function BuildChallengeEntries()
  local entries, completedCount, total = {}, 0, 0
  if not selectedCategory then
    return entries, completedCount, total
  end
  local consts = Constants and Constants.LegacyConsts
  local pointsCurrency = consts and consts.LEGACY_POINTS_TRAIT_CURRENCY_ID
  for index = 1, (GetCategoryNumAchievements(selectedCategory)) do
    local id, name, _, completed, _, _, _, description, _, icon, _, _, wasEarnedByMe =
      GetAchievementInfo(selectedCategory, index)
    if id then
      local isDone = completed and wasEarnedByMe
      total = total + 1
      completedCount = completedCount + (isDone and 1 or 0)
      local points = pointsCurrency and C_Traits.GetTraitCurrencyForAchievement(pointsCurrency,
        id) or 0
      local parts = {}
      if points > 0 then
        parts[#parts + 1] = L["%d Legacy points"]:format(points)
      end
      local progress = not isDone and GetProgressText(id)
      parts[#parts + 1] = progress or description
      entries[#entries + 1] = { id = id, icon = icon, name = name,
        detail = table.concat(parts, "  "), isReached = isDone }
    end
  end
  return entries, completedCount, total
end

-- Shows the chosen category's challenges and the categories with it marked.
local function Refresh()
  isRefreshQueued = false
  local Style = Jukahama.Style
  ns.LegacyTrack:Refresh()
  Style:SetListEntries(categoryList, BuildCategoryEntries())
  local name = selectedCategory and GetCategoryInfo(selectedCategory)
  categoryHeading:SetText(name or L["Challenges"])
  local entries, completedCount, total = BuildChallengeEntries()
  countText:SetText(L["%d of %d completed in this category"]:format(completedCount, total))
  Style:SetListEntries(challengeList, entries)
  if focusAchievement then
    local id = focusAchievement
    focusAchievement = nil
    challengeList:ScrollToElementDataByPredicate(function(entry)
      return entry.id == id
    end, ScrollBoxConstants.AlignCenter)
  end
end

-- Refreshes once on the next frame, however many changes arrive in this one.
local function QueueRefresh()
  if not isRefreshQueued then
    isRefreshQueued = true
    C_Timer.After(0, Refresh)
  end
end

-- A category's tile was clicked: shows its challenges.
local function OnTileClick(tile)
  if tile.categoryID ~= selectedCategory then
    C_Sound.PlaySound(Style.ClickSounds.ON)
    selectedCategory = tile.categoryID
    QueueRefresh()
  end
end

-- Builds one tile of a category row: a button with the category's icon (the spellbook's, as the
-- challenges show theirs) above its name.
local function CreateTile(row)
  local Look = ns.Look
  local tile = CreateFrame("Button", nil, row)
  local frame
  tile.icon, frame = Style:CreateSpellbookIcon(tile)
  tile.icon:SetPoint("TOP", 0, -Look.CATEGORY_TILE_PADDING)
  tile.text = Style:CreateSpellbookText(tile, Spellbook.FONT_DETAIL)
  tile.text:SetJustifyH("CENTER")
  tile.text:SetJustifyV("TOP")
  tile.text:SetMaxLines(Look.CATEGORY_NAME_LINES)
  -- Under the icon's frame, which hangs below the icon.
  tile.text:SetPoint("TOP", frame, "BOTTOM", 0, -Look.CATEGORY_TILE_PADDING)
  tile.text:SetPoint("LEFT", Look.CATEGORY_TILE_PADDING, 0)
  tile.text:SetPoint("RIGHT", -Look.CATEGORY_TILE_PADDING, 0)
  tile:SetScript("OnClick", OnTileClick)
  Style:SetUpRowHighlight(tile)
  return tile
end

-- Centres each of a row's tiles in its column; a tile is only as big as its icon and name, so
-- its highlight hugs them.
local function LayOutTiles(row)
  local Look = ns.Look
  local columnWidth = row:GetWidth() / Look.CATEGORY_COLUMNS
  for index, tile in ipairs(row.tiles) do
    tile:ClearAllPoints()
    tile:SetPoint("TOP", row, "TOPLEFT", (index - 0.5) * columnWidth, 0)
    tile:SetSize(Look.CATEGORY_TILE_SIZE[1], Look.CATEGORY_TILE_SIZE[2])
  end
end

-- Shows a top category's heading (its name over the spellbook's line), or a row of tiles, the
-- chosen category's marked.
local function InitCategoryRow(row, entry)
  local Look = ns.Look
  if not row.tiles then
    row.title = Style:CreateSpellbookText(row, Spellbook.FONT_NAME)
    -- The heading's line stands a little off its tiles; the row's height leaves the rest of its
    -- room above the heading, off the tiles before it.
    row.line = row:CreateTexture(nil, "ARTWORK")
    row.line:SetAtlas(Spellbook.DIVIDER_ATLAS)
    row.line:SetHeight(Spellbook.DIVIDER_HEIGHT)
    row.line:SetPoint("BOTTOMLEFT", 0, Look.CATEGORY_TITLE_GAP_BELOW)
    row.title:SetPoint("BOTTOMLEFT", row.line, "TOPLEFT", 0, Spellbook.HEADING_GAP / 2)
    row.title:SetPoint("RIGHT")
    row.line:SetPoint("RIGHT")
    row.tiles = {}
    for index = 1, Look.CATEGORY_COLUMNS do
      row.tiles[index] = CreateTile(row)
    end
    row:SetScript("OnSizeChanged", LayOutTiles)
  end
  -- The track sits in the row holding its entry, and leaves a row given another entry.
  if entry.isTrack then
    track:SetParent(row)
    track:ClearAllPoints()
    track:SetPoint("TOPLEFT")
    track:SetPoint("TOPRIGHT")
    track:Show()
  elseif track:GetParent() == row then
    track:Hide()
  end
  local isTitle = entry.title ~= nil
  row.title:SetShown(isTitle)
  row.line:SetShown(isTitle)
  row.title:SetText(entry.title or "")
  for index, tile in ipairs(row.tiles) do
    local info = entry.tiles and entry.tiles[index]
    tile:SetShown(info and true or false)
    if info then
      tile.categoryID = info.id
      tile.text:SetText(info.name)
      tile.icon:SetTexture(info.icon or Look.CATEGORY_ICON_FALLBACK)
      Style:SetRowSelected(tile, info.id == selectedCategory)
    end
  end
  LayOutTiles(row)
end

-- Shows one challenge.
local function InitChallengeRow(row, entry)
  Style:SetSpellbookEntry(row, entry.icon, entry.name, entry.detail, entry.isReached)
  -- A challenge's name and description wrap; its row is as tall as they need
  -- (GetChallengeExtent).
  if not row.isWrapped then
    row.isWrapped = true
    row.name:SetWordWrap(true)
    row.detail:SetWordWrap(true)
  end
end

-- Returns a challenge row's height: room for its wrapped name above the icon's middle and its
-- wrapped description below it (the text is centred on the icon), never under an entry's usual
-- height. Measured once per entry, at the list's width.
local function GetChallengeExtent(_, entry)
  if entry.extent then
    return entry.extent
  end
  local width = challengeList:GetWidth() - Spellbook.ENTRY_TEXT_GAP * 3 / 2
    - Spellbook.ENTRY_ICON_SIZE
  if width <= 0 then
    return Spellbook.ENTRY_HEIGHT
  end
  measureName:SetWidth(width)
  measureName:SetText(entry.name)
  measureDetail:SetWidth(width)
  measureDetail:SetText(entry.detail)
  local half = math.max(measureName:GetStringHeight(), measureDetail:GetStringHeight())
    + Spellbook.ENTRY_LINE_GAP / 2 + Spellbook.ENTRY_TEXT_DROP
  entry.extent = math.max(Spellbook.ENTRY_HEIGHT,
    math.ceil(half * 2 + ns.Look.CHALLENGE_ROW_PADDING))
  return entry.extent
end

-- Builds the page's parts on its two halves of the book.
function Challenges:Create(page)
  local Look = ns.Look
  local left, right = Style:CreateSpellbookPages(page)

  local _, line = Style:AddSpellbookHeading(left, L["Challenges"])
  local view
  categoryList, view = Style:CreateScrollList(left, Look.CATEGORY_TILE_HEIGHT)
  -- The track is as wide as the list's rows: the list's width, known before its row is laid out.
  track = ns.LegacyTrack:Create(left, function()
    return categoryList:GetWidth()
  end)
  categoryList:SetPoint("TOPLEFT", line, "BOTTOMLEFT", 0, -Spellbook.HEADING_GAP)
  categoryList:SetPoint("BOTTOMRIGHT", -Style.Layout.SCROLLBAR_GAP + Spellbook.SCROLLBAR_SHIFT, 0)
  view:SetElementInitializer("Frame", InitCategoryRow)
  -- The track's row fits the track and a gap under it; a heading's row is shorter than a row of
  -- tiles.
  view:SetElementExtentCalculator(function(_, entry)
    if entry.isTrack then
      return Look.TRACK_HEIGHT + Spellbook.HEADING_GAP
    end
    return entry.title and Look.CATEGORY_TITLE_HEIGHT or Look.CATEGORY_TILE_HEIGHT
  end)

  local rightLine
  categoryHeading, rightLine = Style:AddSpellbookHeading(right, L["Challenges"])
  challengeList, view = Style:CreateScrollList(right, Spellbook.ENTRY_HEIGHT)
  countText = Style:CreateSpellbookText(right, Spellbook.FONT_DETAIL)
  countText:SetPoint("TOPLEFT", rightLine, "BOTTOMLEFT", 0, -Spellbook.HEADING_GAP)
  challengeList:SetPoint("TOPLEFT", countText, "BOTTOMLEFT", 0, -Spellbook.HEADING_GAP * 2)
  challengeList:SetPoint("BOTTOMRIGHT", -Style.Layout.SCROLLBAR_GAP + Spellbook.SCROLLBAR_SHIFT, 0)
  view:SetElementInitializer("Frame", InitChallengeRow)
  view:SetElementExtentCalculator(GetChallengeExtent)
  measureName = Style:CreateSpellbookText(right, Spellbook.FONT_NAME)
  measureDetail = Style:CreateSpellbookText(right, Spellbook.FONT_DETAIL)
  measureName:Hide()
  measureDetail:Hide()
end

-- Fills the page and follows the challenges while it shows; achievementID, when given, opens
-- its category and scrolls to it.
function Challenges:Show(achievementID)
  if achievementID then
    selectedCategory = GetAchievementCategory(achievementID) or selectedCategory
    focusAchievement = achievementID
  end
  selectedCategory = selectedCategory or GetDefaultCategory()
  for _, event in ipairs(PAGE_EVENTS) do
    ns.module:RegisterEvent(event, QueueRefresh)
  end
  Refresh()
end

-- Stops following the challenges.
function Challenges:Hide()
  for _, event in ipairs(PAGE_EVENTS) do
    ns.module:UnregisterEvent(event)
  end
end
