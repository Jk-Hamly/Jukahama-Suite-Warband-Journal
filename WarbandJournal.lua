local addonName, ns = ...
local Jukahama = Jukahama

-- The Warband Journal: a journal for the whole warband in the spellbook's style, standing in for
-- Forever's Legacy window (its key, its micro button and the achievement shortcuts that lead to
-- it). It keeps every character's progress, captured as each one plays, in the module's
-- account-wide data.
local Module = Jukahama:RegisterModule("WarbandJournal", {
  defaults = {
    enabled = true,
    -- The loot pages' item filter: the categories hidden (an armor or weapon type as
    -- "class:subclass", any other item class as "class") -> true. Set from the pages' Filter menu.
    lootFilter = {
      hidden = {},
    },
    layout = {
      isPlaced = true,
      point = "CENTER",
      relativePoint = "CENTER",
      x = 0,
      y = 0,
    },
  },
  -- Saved data rather than settings, kept for the whole account whatever the profile.
  global = {
    -- Every character seen, by Jukahama.Database:GetCharacterKey(): its own record of
    -- sections (info, legacy, professions, statistics, ledger), each captured on its own.
    characters = {},
  },
})
ns.module = Module

-- Blizzard's binding for the Legacy window, and its global functions every other way in goes
-- through (the micro button, the achievement shortcuts); they load with the game (the Legacy
-- addon's bootstrap file).
local LEGACY_BINDING = "TOGGLELEGACYSYSTEM"
local LEGACY_TOGGLE = "ToggleLegacySystemUI"
local LEGACY_CHALLENGES_TOGGLE = "ToggleLegacyChallenges"
local LEGACY_CHALLENGE_SHOW = "ShowLegacyChallenge"

-- True while the journal itself opens Blizzard's Legacy window (its way back), so the hooks
-- leave it open.
local isBlizzardWindowAllowed = false

-- Closes Blizzard's Legacy window, which something opened.
local function CloseBlizzardLegacy()
  if LegacySystemFrame and LegacySystemFrame:IsShown() then
    HideUIPanel(LegacySystemFrame)
  end
end

-- Something toggled Blizzard's Legacy window (the micro button): close it and toggle the journal.
local function OnLegacyToggled()
  if isBlizzardWindowAllowed then
    return
  end
  CloseBlizzardLegacy()
  Module:ToggleWindow()
end

-- Something toggled Blizzard's Legacy challenges (the achievements key, the achievement window's
-- shortcuts): close it and toggle the journal's challenges.
local function OnLegacyChallengesToggled()
  if isBlizzardWindowAllowed then
    return
  end
  CloseBlizzardLegacy()
  Module:ToggleWindow("challenges")
end

-- Something opened Blizzard's Legacy window on one challenge (an achievement link, a toast):
-- close it and show that challenge in the journal.
local function OnLegacyChallengeShown(achievementID)
  if isBlizzardWindowAllowed then
    return
  end
  CloseBlizzardLegacy()
  Module:OpenWindow("challenges", achievementID)
end

-- Hooks one of Blizzard's Legacy functions, when the game has it.
local function HookLegacy(name, hook)
  if type(_G[name]) == "function" then
    hooksecurefunc(name, hook)
  else
    Jukahama:Debug(("Warband Journal: Blizzard's %s is missing"):format(name))
  end
end

-- Opens Blizzard's own Legacy window (the journal's way back to it), which the hooks then leave
-- open; the journal closes.
function Module:OpenBlizzardLegacy()
  if self.window then
    self.window:Hide()
  end
  isBlizzardWindowAllowed = true
  _G[LEGACY_TOGGLE]()
  isBlizzardWindowAllowed = false
end

-- Opens or closes the journal (on a page, a key of ns.Pages, when given: the same page open
-- closes it, another one switches to it).
function Module:ToggleWindow(pageKey)
  if self.window and self.window:IsShown() and (not pageKey or self:GetShownPage() == pageKey)
  then
    self.window:Hide()
  else
    self:OpenWindow(pageKey)
  end
end

-- Registers the options page.
function Module:OnInitialize()
  -- Always on, with no switch (CLAUDE.md section 7).
  self.db.enabled = true
  self:RegisterOptionsPage()
end

-- Re-applies the settings after the profile changed: the window's place and the loot filter.
function Module:OnProfileChanged()
  self.db.enabled = true
  self:ApplyLayout()
  ns.LootPage:ApplyFilter()
end

-- Takes over the Legacy key and Blizzard's ways into its Legacy window, and starts capturing
-- this character.
function Module:OnEnable()
  Jukahama.Bindings:TakeOver(LEGACY_BINDING, "WarbandJournal", function()
    Module:ToggleWindow()
  end)
  HookLegacy(LEGACY_TOGGLE, OnLegacyToggled)
  HookLegacy(LEGACY_CHALLENGES_TOGGLE, OnLegacyChallengesToggled)
  HookLegacy(LEGACY_CHALLENGE_SHOW, OnLegacyChallengeShown)
  ns.Capture:Start()
end
