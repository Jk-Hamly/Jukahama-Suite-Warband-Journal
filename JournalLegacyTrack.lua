local addonName, ns = ...
local Jukahama = Jukahama

local L = Jukahama.L
local Style = Jukahama.Style
local Spellbook = Style.Spellbook
local GameTooltip = GameTooltip

-- The Legacy track across the top of the challenges' left page: how many Legacy points the
-- character has collected (its Legacy renown level) of the track's top, "x/y" on the Legacy
-- window's own progress bar, with a milestone for each level that brings rewards (its first
-- reward's icon over the bar, faded until reached, and a line across the bar where it is
-- awarded; hovering shows its rewards as Blizzard's track does, ShowRewardTooltip). As
-- Blizzard's Legacy track does, the milestones are spaced evenly and the bar fills piece by
-- piece between them.
local Track = {}
ns.LegacyTrack = Track

local frame, count, bar, milestones
-- Returns the track's width (given by what holds it), so it lays out at once, without waiting
-- for its own frame to be laid out.
local GetTrackWidth

-- Shows a Legacy level's rewards (C_MajorFactions.GetRenownRewardsForLevel's) in a tooltip on
-- owner, as Blizzard's Legacy reward track does (RenownLevelMixin:RefreshTooltip): one reward by
-- its name and description, several listed under the level; drawn again once an item's data,
-- which they may still be loading, arrives.
function Track.ShowRewardTooltip(owner, level, rewards)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT", -8, -8)
  local function Fill()
    if GameTooltip:GetOwner() ~= owner then
      return
    end
    if #rewards == 1 then
      local _, name, description = RenownRewardUtil.GetRenownRewardInfo(rewards[1], Fill)
      GameTooltip_SetTitle(GameTooltip, name)
      GameTooltip_AddNormalLine(GameTooltip, description)
    else
      GameTooltip_SetTitle(GameTooltip, RENOWN_REWARD_MILESTONE_TOOLTIP_TITLE:format(level))
      for _, reward in ipairs(rewards) do
        local _, name = RenownRewardUtil.GetRenownRewardInfo(reward, Fill)
        if name then
          GameTooltip_AddNormalLine(GameTooltip, RENOWN_REWARD_TOOLTIP_REWARD_LINE:format(name))
        end
      end
    end
    GameTooltip:Show()
  end
  Fill()
end

-- Hides a reward tooltip shown on owner.
function Track.HideRewardTooltip(owner)
  if GameTooltip:IsOwned(owner) then
    GameTooltip:Hide()
  end
end

-- Shows a milestone's rewards.
local function OnMilestoneEnter(milestone)
  Track.ShowRewardTooltip(milestone, milestone.level, milestone.rewards)
end

-- Returns milestone number i: its icon in the spellbook's frame above the bar and its line across
-- the bar, made the first time.
local function GetMilestone(i)
  local milestone = milestones[i]
  if not milestone then
    milestone = CreateFrame("Frame", nil, frame)
    milestone:SetSize(Spellbook.ENTRY_ICON_SIZE, Spellbook.ENTRY_ICON_SIZE)
    local icon = Style:CreateSpellbookIcon(milestone)
    icon:SetAllPoints()
    milestone.icon = icon
    -- Over the fill, under the bar's frame and its count.
    local Look = ns.Look
    milestone.tick = bar:CreateTexture(nil, "OVERLAY", nil, -1)
    milestone.tick:SetColorTexture(unpack(Look.TRACK_TICK_COLOR))
    milestone.tick:SetSize(Look.TRACK_TICK_WIDTH, Look.TRACK_BAR_HEIGHT)
    -- Takes the pointer for its tooltip only; it is not clicked.
    milestone:EnableMouse(true)
    milestone:SetScript("OnEnter", OnMilestoneEnter)
    milestone:SetScript("OnLeave", Track.HideRewardTooltip)
    milestones[i] = milestone
  end
  return milestone
end

-- Returns where the bar's fill ends (0 to 1) for this many points, as Blizzard's Legacy track
-- fills it: milestone i of n sits at (i - 0.5) / n, and the fill runs between milestones in
-- proportion to the points between their levels.
function Track.GetFill(points, levels, maxLevel)
  local count = #levels
  if count == 0 then
    return 0
  end
  local lastLevel, lastSpot = 0, 0
  for i, level in ipairs(levels) do
    local spot = (i - 0.5) / count
    if points < level then
      return lastSpot + (spot - lastSpot) * (points - lastLevel) / (level - lastLevel)
    end
    lastLevel, lastSpot = level, spot
  end
  -- At the last milestone the fill stops on it, as on Blizzard's track.
  if maxLevel <= lastLevel then
    return lastSpot
  end
  return math.min(1, lastSpot + (1 - lastSpot) * (points - lastLevel) / (maxLevel - lastLevel))
end

-- Refreshes the track (as a script handler).
local function RefreshTrack()
  Track:Refresh()
end

-- Refreshes the track once, on the frame after it was shown before it had a width.
local function OnTrackUpdate(trackFrame)
  trackFrame:SetScript("OnUpdate", nil)
  Track:Refresh()
end

-- Builds the track, hidden and unplaced, on parent; returns its frame (the challenges' category
-- list shows it in its first row, so it scrolls with the categories). getWidth returns the width
-- it will have there.
function Track:Create(parent, getWidth)
  GetTrackWidth = getWidth
  local Look = ns.Look
  milestones = {}
  frame = CreateFrame("Frame", nil, parent)
  frame:SetHeight(Look.TRACK_HEIGHT)
  frame:Hide()

  -- The Legacy window's bar (LegacyProgressBarTemplate's art): its back, its fill and its frame.
  local back = frame:CreateTexture(nil, "BORDER")
  back:SetAtlas(Look.TRACK_BACK_ATLAS)
  back:SetHeight(Look.TRACK_BAR_HEIGHT)
  local inset = Look.TRACK_BAR_INSET
  back:SetPoint("BOTTOMLEFT", inset, Look.TRACK_BAR_BOTTOM)
  back:SetPoint("RIGHT", -inset, 0)
  bar = CreateFrame("StatusBar", nil, frame)
  local fill = bar:CreateTexture(nil, "ARTWORK")
  fill:SetAtlas(Look.TRACK_FILL_ATLAS)
  bar:SetStatusBarTexture(fill)
  bar:SetPoint("TOPLEFT", back)
  bar:SetPoint("BOTTOMRIGHT", back, "BOTTOMRIGHT", 0, Look.TRACK_FILL_LIFT)
  bar:SetMinMaxValues(0, 1)
  local border = bar:CreateTexture(nil, "OVERLAY")
  border:SetAtlas(Look.TRACK_FRAME_ATLAS)
  local offsets = Look.TRACK_FRAME_OFFSETS
  border:SetPoint("TOPLEFT", offsets[1], offsets[2])
  border:SetPoint("BOTTOMRIGHT", offsets[3], offsets[4])
  -- The points, in the middle of the bar, in the font of the Legacy window's own bar.
  count = bar:CreateFontString(nil, "OVERLAY", Look.TRACK_COUNT_FONT)
  count:SetDrawLayer("OVERLAY", 2)
  count:SetPoint("CENTER", back)
  frame.back = back
  -- The milestones are spread across the bar's width, known once it is laid out: again as it is
  -- resized or shown (a list row's first frame may lay it out after it is filled).
  frame:SetScript("OnSizeChanged", RefreshTrack)
  frame:SetScript("OnShow", RefreshTrack)
  return frame
end

-- Shows the character's Legacy points on the track and its milestones' rewards.
function Track:Refresh()
  local consts = Constants and Constants.LegacyConsts
  local factionID = consts and consts.LEGACY_REWARD_TRACK_FACTION_ID
  local faction = factionID and C_MajorFactions.GetMajorFactionData(factionID)
  for _, milestone in ipairs(milestones) do
    milestone:Hide()
    milestone.tick:Hide()
  end
  if not faction then
    count:SetText(L["Legacy is not unlocked yet"])
    bar:SetValue(0)
    return
  end
  local points = faction.renownLevel
  count:SetText(L["%d/%d"]:format(points, faction.maxLevel))
  local levelInfos = C_MajorFactions.GetRenownLevels(factionID) or {}
  local levels = {}
  local back = frame.back
  local width = GetTrackWidth() - ns.Look.TRACK_BAR_INSET * 2
  -- Shown before what holds it is laid out (the window's first build): again next frame.
  frame:SetScript("OnUpdate", width <= 0 and frame:IsVisible() and OnTrackUpdate or nil)
  for i, levelInfo in ipairs(levelInfos) do
    local level = levelInfo.level
    levels[i] = level
    local milestone = GetMilestone(i)
    milestone.level = level
    milestone.rewards = C_MajorFactions.GetRenownRewardsForLevel(factionID, level) or {}
    local first = milestone.rewards[1]
    milestone.icon:SetTexture(first and first.icon or ns.Look.CATEGORY_ICON_FALLBACK)
    local isReached = points >= level
    milestone.icon:SetDesaturated(not isReached)
    milestone:SetAlpha(isReached and 1 or Spellbook.INACTIVE_ALPHA)
    local x = width * (i - 0.5) / #levelInfos
    milestone:ClearAllPoints()
    milestone:SetPoint("BOTTOM", back, "TOPLEFT", x, ns.Look.TRACK_ICON_GAP)
    milestone.tick:ClearAllPoints()
    milestone.tick:SetPoint("CENTER", back, "LEFT", x, 0)
    milestone:Show()
    milestone.tick:Show()
  end
  bar:SetValue(Track.GetFill(points, levels, faction.maxLevel))
end
