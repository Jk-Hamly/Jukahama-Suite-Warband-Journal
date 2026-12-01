local addonName, ns = ...
local Jukahama = Jukahama

local L = Jukahama.L
local Module = ns.module

-- The journal's window: a fixed-size window named Warband Journal (the spellbook's size and
-- look) whose pages (ns.Pages) fill it, one at a time, chosen with Blizzard's side tabs down its
-- right edge (CLAUDE.md section 6 exception). A page is built the first time it shows. Each page
-- is { title, Create(frame), Show(arg), Hide() (optional) }.
local window
-- The pages in the side tabs' order, top to bottom.
local PAGE_ORDER = { "challenges", "points", "dungeons", "statistics", "ledger" }
local pageFrames, tabs = {}, {}
local shownPage
-- What the next opening shows (FinishOpening), and the page chosen while the window was closed.
local pendingPage, pendingArg
local lastPage = PAGE_ORDER[1]
local isOpening = false

-- Returns the page key on show, or nil while the window is closed.
function Module:GetShownPage()
  return window and window:IsShown() and shownPage or nil
end

-- Shows one page (building it the first time) and marks its tab; arg goes to the page (a
-- challenge to show). The window keeps its one name, Warband Journal.
local function ShowPage(key, arg)
  local page = ns.Pages[key]
  if shownPage and shownPage ~= key and ns.Pages[shownPage].Hide then
    ns.Pages[shownPage]:Hide()
  end
  if not pageFrames[key] then
    local frame = CreateFrame("Frame", nil, window.content)
    frame:SetAllPoints()
    page:Create(frame)
    pageFrames[key] = frame
  end
  for otherKey, frame in pairs(pageFrames) do
    frame:SetShown(otherKey == key)
  end
  for _, tab in ipairs(tabs) do
    tab:SetChecked(tab.pageKey == key)
  end
  shownPage, lastPage = key, key
  page:Show(arg)
end

-- Fills the window on its first update after opening: still before that frame is drawn, so it
-- never shows empty, but outside the key press or click that opened it.
local function FinishOpening()
  window:SetScript("OnUpdate", nil)
  isOpening = false
  local start = debugprofilestop()
  ShowPage(pendingPage, pendingArg)
  pendingArg = nil
  Jukahama:Debug(("Warband Journal: finished opening on its first update in %.1f ms"):format(
    debugprofilestop() - start))
end

-- Fills the window on its first update.
local function OnWindowShow()
  isOpening = true
  window:SetScript("OnUpdate", FinishOpening)
end

-- Lets the shown page stop following the game.
local function OnWindowHide()
  if shownPage and ns.Pages[shownPage].Hide then
    ns.Pages[shownPage]:Hide()
  end
  shownPage = nil
end

-- Creates the side tabs down the window's right edge, one per page.
local function CreateTabs()
  local Look = ns.Look
  local previous
  for _, key in ipairs(PAGE_ORDER) do
    local tab = CreateFrame("Frame", nil, window, "LargeSideTabButtonTemplate")
    tab.pageKey = key
    tab.tooltipText = ns.Pages[key].title
    tab.Icon:SetTexture(Look.TAB_ICONS[key])
    tab:SetFillToInterior(true)
    if previous then
      tab:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -Look.TAB_GAP)
    else
      tab:SetPoint("TOPLEFT", window, "TOPRIGHT", 0, Look.TAB_OFFSET_Y)
    end
    -- The tab plays Blizzard's tab sound itself.
    tab:SetCustomOnMouseUpHandler(function(_, button, upInside)
      if button == "LeftButton" and upInside and key ~= shownPage then
        ShowPage(key)
      end
    end)
    tabs[#tabs + 1] = tab
    previous = tab
  end
end

-- Builds the window on first open.
local function CreateJournalWindow()
  local Look, Style = ns.Look, Jukahama.Style
  -- No portrait, and so no strip under the title bar (CLAUDE.md section 6 exception).
  window = Style:CreateWindow("Jukahama_WarbandJournalFrame", L["Warband Journal"], nil,
    "CHARACTER")
  window:SetSize(Look.WINDOW_WIDTH, Look.WINDOW_HEIGHT)
  Module.window = window
  CreateTabs()
  Jukahama.Movers:Register(window, Module.db.layout)
  Jukahama.Movers:AttachDragHandle(window, window.titleBar)
  window:HookScript("OnShow", OnWindowShow)
  window:HookScript("OnHide", OnWindowHide)
  -- Appending (not replacing) lets Escape close the window like Blizzard panels.
  table.insert(UISpecialFrames, window:GetName())
end

-- Opens the journal on a page (a key of ns.Pages; the last one shown without it), building it the
-- first time; arg goes to the page (a challenge to show).
function Module:OpenWindow(pageKey, arg)
  local start = debugprofilestop()
  local isFirst = not window
  if isFirst then
    CreateJournalWindow()
  end
  pendingPage, pendingArg = pageKey or lastPage, arg
  if window:IsShown() and not isOpening then
    -- Already open: the page switches on the next frame, outside the click or key press.
    C_Timer.After(0, function()
      ShowPage(pendingPage, pendingArg)
      pendingArg = nil
    end)
  else
    window:Show()
  end
  Jukahama:Debug(("Warband Journal: opened in %.1f ms%s"):format(debugprofilestop() - start,
    isFirst and " (built the window)" or ""))
end

-- Moves the window to its saved place again (after a profile change).
function Module:ApplyLayout()
  if window then
    Jukahama.Movers:Apply(window)
  end
end

-- Puts the window back where it opens by default.
function Module:ResetLayout()
  if window then
    Jukahama.Movers:Reset(window, self.defaults.layout)
  else
    for key, value in pairs(self.defaults.layout) do
      self.db.layout[key] = value
    end
  end
end
