local addonName, ns = ...
local Jukahama = Jukahama

local L = Jukahama.L
local Style = Jukahama.Style
local Spellbook = Style.Spellbook

-- The journal's Legacy points: Blizzard's own Legacy tree panel (its three trees, points summary,
-- nodes, Apply, Undo and Reset), made from its templates in Blizzard's Legacy addon, which loads
-- the first time the page shows, and laid out as its Legacy window lays it out. A button opens
-- Blizzard's own Legacy window, the way back while spending points from the journal is unproven.
-- UNVERIFIED: that spending and committing points works from this panel when an addon made it
-- (Blizzard's code shows no protection, but this is untested in game).
local Points = {}
ns.Pages = ns.Pages or {}
ns.Pages.points = Points
Points.title = L["Legacy Points"]

-- Blizzard's addon holding the Legacy tree panel's templates.
local LEGACY_ADDON = "Blizzard_LegacySystem"

local message, panelParts

-- Places a frame by an offset pair from ns.Look.
local function Place(frame, point, offset)
  frame:SetPoint(point, offset[1], offset[2])
end

-- Builds Blizzard's tree panel on the page, once its addon is loaded; returns false when it
-- cannot load.
local function CreatePanel(page)
  local Look = ns.Look
  if not C_AddOns.IsAddOnLoaded(LEGACY_ADDON) then
    local isLoaded, reason = C_AddOns.LoadAddOn(LEGACY_ADDON)
    if not isLoaded then
      Jukahama:Debug("Warband Journal: Blizzard's Legacy addon did not load:", reason)
      return false
    end
  end
  local panel = CreateFrame("Frame", nil, page, "LegacyTreeTraitPanelTemplate")
  Place(panel, "BOTTOMRIGHT", Look.POINTS_PANEL_OFFSET)
  local selection = CreateFrame("Frame", nil, page, "LegacyTreeSelectionPanelTemplate")
  Place(selection, "TOPLEFT", Look.POINTS_SELECTION_OFFSET)
  local summary = CreateFrame("Frame", nil, page, "LegacyTreePointSummaryTemplate")
  Place(summary, "TOPLEFT", Look.POINTS_SUMMARY_OFFSET)
  -- Above the tree, as in Blizzard's window.
  selection:SetFrameLevel(panel:GetFrameLevel() + Look.POINTS_OVERLAY_LEVEL)
  summary:SetFrameLevel(panel:GetFrameLevel() + Look.POINTS_OVERLAY_LEVEL)
  local divider = page:CreateTexture(nil, "BORDER")
  divider:SetAtlas(Look.POINTS_DIVIDER_ATLAS)
  divider:SetSize(Look.POINTS_DIVIDER_SIZE[1], Look.POINTS_DIVIDER_SIZE[2])
  Place(divider, "TOPLEFT", Look.POINTS_DIVIDER_OFFSET)
  panelParts = { panel, selection, summary, divider }
  return true
end

-- Builds the page: Blizzard's Legacy background, a note shown while there is no tree to show,
-- and the way back to Blizzard's window.
function Points:Create(page)
  local Look = ns.Look
  local background = page:CreateTexture(nil, "BACKGROUND")
  background:SetAtlas(Look.POINTS_BACKGROUND_ATLAS)
  background:SetAllPoints()
  message = Style:CreateSpellbookText(page, Spellbook.FONT_NAME)
  message:SetPoint("CENTER")
  message:SetTextColor(HIGHLIGHT_FONT_COLOR:GetRGB())
  if not CreatePanel(page) then
    message:SetText(L["Blizzard's Legacy panel could not be loaded."])
  end
  local fallback = Style:CreateButton(page, L["Open Blizzard's Legacy window"])
  Style:FitButtonToLabels(fallback, L["Open Blizzard's Legacy window"])
  Place(fallback, "BOTTOMLEFT", Look.POINTS_FALLBACK_OFFSET)
  fallback:SetFrameLevel(page:GetFrameLevel() + Look.POINTS_OVERLAY_LEVEL * 2)
  fallback:SetScript("OnClick", function()
    ns.module:OpenBlizzardLegacy()
  end)
end

-- Shows the trees, or why there are none: Legacy not unlocked yet (no points to spend), or the
-- panel missing.
function Points:Show()
  if not panelParts then
    message:Show()
    return
  end
  local consts = Constants and Constants.LegacyConsts
  local level = consts and C_MajorFactions.GetCurrentRenownLevel(
    consts.LEGACY_REWARD_TRACK_FACTION_ID) or 0
  local isUnlocked = level > 0
  for _, part in ipairs(panelParts) do
    part:SetShown(isUnlocked)
  end
  message:SetText(L["Legacy points come with your first Legacy level."])
  message:SetShown(not isUnlocked)
end
