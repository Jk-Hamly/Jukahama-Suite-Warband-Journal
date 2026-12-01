local addonName, ns = ...
local Jukahama = Jukahama

local L = Jukahama.L

-- One loot page of the journal on its own, beside the map (whose boss markers open it): just
-- the book's page, no window round it, showing an instance's loot from one boss on. The map docks
-- it (Map module's DockPanel), closing whatever was docked there before (the quest log), and it
-- closes with the map.
local BossPage = {}
ns.BossPage = BossPage

local panel, lootPage
-- What the next update shows (the instance and boss's name), and what shows now.
local pendingInstance, pendingBoss
local shownInstanceID, shownBoss

-- Fills the page on its first update after showing: still before that frame is drawn, but
-- outside the click that opened it.
local function FinishShowing()
  panel:SetScript("OnUpdate", nil)
  local start = debugprofilestop()
  lootPage:ShowInstance(pendingInstance, pendingBoss)
  Jukahama:Debug(("Boss loot: finished opening on its first update in %.1f ms"):format(
    debugprofilestop() - start))
end

-- Builds the page the first time, hidden; the map docks it.
local function CreatePanel()
  local Style = Jukahama.Style
  panel = CreateFrame("Frame", nil, UIParent)
  panel:Hide()
  panel:SetWidth(ns.Look.BOSS_PAGE_WIDTH)
  -- Catches the pointer, so clicks on the page do not reach what lies under it.
  panel:EnableMouse(true)
  -- Headed "Loot": the map beside it shows which dungeon.
  lootPage = ns.LootPage:Create(Style:CreateSpellbookPage(panel), L["Loot"])
  -- Blizzard's close button hides the page (its parent) and plays its own sound.
  local close = CreateFrame("Button", nil, panel, Style.Templates.CLOSE_BUTTON)
  local offset = ns.Look.BOSS_PAGE_CLOSE_OFFSET
  close:SetPoint("TOPRIGHT", offset[1], offset[2])
  panel:SetScript("OnHide", function()
    shownInstanceID, shownBoss = nil, nil
  end)
  -- Opens and closes with the journal window's sounds.
  Style:AddWindowSounds(panel, "CHARACTER")
end

-- Shows an instance's loot from one boss on, on a page the map (the Map module) docks beside
-- itself; the same boss again closes it. instanceID is the instance's map table ID, bossName as
-- the journal or the map data names the boss. Returns false when the journal has no such
-- instance.
function ns.module:ShowBoss(map, instanceID, bossName)
  local start = debugprofilestop()
  local instance = ns.LootPage:FindInstance(instanceID, bossName)
  if not instance then
    Jukahama:Debug(("Boss loot: no instance %d"):format(instanceID))
    return false
  end
  local isFirst = not panel
  if isFirst then
    CreatePanel()
  end
  if panel:IsShown() and shownInstanceID == instanceID and shownBoss == bossName then
    panel:Hide()
    return true
  end
  shownInstanceID, shownBoss = instanceID, bossName
  pendingInstance, pendingBoss = instance, bossName
  map:DockPanel(panel)
  panel:SetScript("OnUpdate", FinishShowing)
  Jukahama:Debug(("Boss loot: opened in %.1f ms%s"):format(debugprofilestop() - start,
    isFirst and " (built the window)" or ""))
  return true
end
