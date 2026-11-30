local addonName, ns = ...
local Jukahama = Jukahama

-- Captures what the journal shows for the whole warband, for the character playing: who it is,
-- its Legacy progress, its professions and its statistics. Each is a section of the character's
-- record in the module's account-wide data, written on its own, so capturing one never wipes
-- another (a section the game cannot give now keeps what was captured before). Every section can
-- be captured again from the game at any time.
local Capture = {}
ns.Capture = Capture

-- After entering the world, Legacy and statistics are captured once this many seconds later,
-- when the game has their data; statistics are captured again at most this often while they
-- change, a few categories each frame so a capture never stalls one.
local STARTUP_DELAY_SECONDS = 3
local STATISTICS_REFRESH_SECONDS = 60
local STATISTICS_CATEGORIES_PER_FRAME = 4

local isStarted = false
local isStatisticsQueued, isLegacyQueued, isProfessionsQueued = false, false, false
local statisticsTicker

-- Returns this character's record, made on first use.
local function GetRecord()
  local key = Jukahama.Database:GetCharacterKey()
  local characters = ns.module.global.characters
  local record = characters[key]
  if not record then
    record = {}
    characters[key] = record
  end
  return record
end

-- Stores professions in a record (a list of { name, icon, rank, maxRank, skillLine }), and drops
-- the recipes kept for professions the character no longer has. Kept apart from the game so it
-- can be tested.
function Capture.ApplyProfessions(record, professions)
  record.professions = professions
  if record.recipes then
    local known = {}
    for _, profession in ipairs(professions) do
      known[profession.skillLine] = true
    end
    for skillLine in pairs(record.recipes) do
      if not known[skillLine] then
        record.recipes[skillLine] = nil
      end
    end
  end
end

-- Captures who the character is: name, realm, class, level, faction and when it was last seen.
function Capture:CaptureCharacter(level)
  local _, classFile = UnitClass("player")
  GetRecord().info = {
    name = UnitName("player"),
    realm = GetRealmName(),
    class = classFile,
    level = level or UnitLevel("player"),
    faction = UnitFactionGroup("player"),
    seen = time(),
  }
end

-- Captures the character's Legacy progress: its level and the way to the next, and its points
-- (to spend, the season's cap, spent in each tree). Returns false when the game has no Legacy
-- data yet, keeping what was captured before.
function Capture:CaptureLegacy()
  local consts = Constants and Constants.LegacyConsts
  if not consts then
    Jukahama:Debug("Warband Journal: the game has no Legacy constants")
    return false
  end
  local faction = C_MajorFactions.GetMajorFactionData(consts.LEGACY_REWARD_TRACK_FACTION_ID)
  if not faction then
    return false
  end
  local legacy = {
    level = faction.renownLevel,
    maxLevel = faction.maxLevel,
    earned = faction.renownReputationEarned,
    threshold = faction.renownLevelThreshold,
    spent = {},
  }
  for _, treeID in ipairs({ consts.LEGACY_TREE_PROFESSIONS_ID, consts.LEGACY_TREE_ADVENTURE_ID,
      consts.LEGACY_TREE_PROGRESSION_ID }) do
    local configID = C_Traits.GetConfigIDByTreeID(treeID)
    local currencies = configID and C_Traits.GetTreeCurrencyInfo(configID, treeID, false)
    local currency = currencies and currencies[1]
    if currency then
      legacy.points, legacy.cap = currency.quantity, currency.maxQuantity
      legacy.spent[treeID] = currency.spentInTree
    end
  end
  GetRecord().legacy = legacy
  return true
end

-- Captures the character's professions and their skill (recipes are captured with the
-- profession window open, which is the only time the game lists them).
function Capture:CaptureProfessions()
  local professions = {}
  -- UNVERIFIED: GetProfessions and GetProfessionInfo have no documented signature; called as
  -- Forever's own professions window calls them.
  for _, index in pairs({ GetProfessions() }) do
    local name, icon, rank, maxRank, _, _, skillLine = GetProfessionInfo(index)
    if name then
      professions[#professions + 1] = { name = name, icon = icon, rank = rank,
        maxRank = maxRank, skillLine = skillLine }
    end
  end
  Capture.ApplyProfessions(GetRecord(), professions)
end

-- Captures every statistic's value as the game gives it (a number, money, a name), a few
-- categories each frame, swapping the whole set in once complete.
function Capture:CaptureStatistics()
  if statisticsTicker then
    return
  end
  -- UNVERIFIED: the statistics globals have no documented signature; called as Forever's own
  -- statistics window calls them.
  local categories = GetStatisticsCategoryList()
  local values = {}
  local nextCategory = 1
  statisticsTicker = C_Timer.NewTicker(0, function()
    for _ = 1, STATISTICS_CATEGORIES_PER_FRAME do
      local categoryID = categories[nextCategory]
      if not categoryID then
        statisticsTicker:Cancel()
        statisticsTicker = nil
        local record = GetRecord()
        record.statistics = values
        record.statisticsTime = time()
        return
      end
      nextCategory = nextCategory + 1
      for index = 1, GetCategoryNumAchievements(categoryID) do
        local quantity, skip, statID = GetStatistic(categoryID, index)
        if not skip and statID then
          values[statID] = quantity
        end
      end
    end
  end)
end

-- Captures one section on the next frame, however many of its events arrive in this one.
local function QueueLegacy()
  if not isLegacyQueued then
    isLegacyQueued = true
    C_Timer.After(0, function()
      isLegacyQueued = false
      Capture:CaptureLegacy()
    end)
  end
end

-- Captures the professions on the next frame.
local function QueueProfessions()
  if not isProfessionsQueued then
    isProfessionsQueued = true
    C_Timer.After(0, function()
      isProfessionsQueued = false
      Capture:CaptureProfessions()
    end)
  end
end

-- Statistics changed (they change all the time): captures them again a while later, once.
local function QueueStatistics()
  if not isStatisticsQueued then
    isStatisticsQueued = true
    C_Timer.After(STATISTICS_REFRESH_SECONDS, function()
      isStatisticsQueued = false
      Capture:CaptureStatistics()
    end)
  end
end

-- The character entered the world: Legacy and statistics are captured once their data is in.
local function OnEnteringWorld()
  if isStarted then
    return
  end
  isStarted = true
  C_Timer.After(STARTUP_DELAY_SECONDS, function()
    Capture:CaptureLegacy()
    Capture:CaptureStatistics()
  end)
end

-- Captures this character at login, and again as each part of it changes. Its events are its
-- own (the window follows some of the same ones while open).
function Capture:Start()
  local Events = Jukahama.Events
  self:CaptureCharacter()
  self:CaptureProfessions()
  Events:Register(Capture, "PLAYER_ENTERING_WORLD", OnEnteringWorld)
  Events:Register(Capture, "PLAYER_LEVEL_UP", function(_, _, level)
    Capture:CaptureCharacter(level)
  end)
  Events:Register(Capture, "PLAYER_LOGOUT", function()
    Capture:CaptureCharacter()
  end)
  Events:Register(Capture, "SKILL_LINES_CHANGED", QueueProfessions)
  Events:Register(Capture, "MAJOR_FACTION_RENOWN_LEVEL_CHANGED", QueueLegacy)
  Events:Register(Capture, "TRAIT_TREE_CURRENCY_INFO_UPDATED", QueueLegacy)
  Events:Register(Capture, "CRITERIA_UPDATE", QueueStatistics)
end

-- Returns every captured character's record, by character key.
function Capture:GetCharacters()
  return ns.module.global.characters
end
