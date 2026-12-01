local addonName, ns = ...
local Jukahama = Jukahama

local L = Jukahama.L
local Module = ns.module

-- The journal's window: the core's book window (Book.lua) named Warband Journal, whose pages
-- (ns.Pages) fill it one at a time, chosen with the side tabs down its right edge. Each page is
-- { title, Create(frame), Show(arg), Hide() (optional) }; its tab's icon is the journal's own
-- (ns.Look.TAB_ICONS).
local book
-- The pages in the side tabs' order, top to bottom.
local PAGE_ORDER = { "challenges", "points", "dungeons", "statistics", "ledger" }

-- Returns the page key on show, or nil while the window is closed.
function Module:GetShownPage()
  return book and book:GetShownPage()
end

-- Builds the window on first open.
local function CreateJournalWindow()
  for _, key in ipairs(PAGE_ORDER) do
    ns.Pages[key].icon = ns.Look.TAB_ICONS[key]
  end
  book = Jukahama.Book:Create({
    name = "Jukahama_WarbandJournalFrame",
    title = L["Warband Journal"],
    soundKind = "CHARACTER",
    displayName = "Warband Journal",
    layout = Module.db.layout,
    pages = ns.Pages,
    order = PAGE_ORDER,
  })
  Module.window = book.window
end

-- Opens the journal on a page (a key of ns.Pages; the last one shown without it), building it the
-- first time; arg goes to the page (a challenge to show).
function Module:OpenWindow(pageKey, arg)
  local start = debugprofilestop()
  local isFirst = not book
  if isFirst then
    CreateJournalWindow()
  end
  book:Open(pageKey, arg)
  Jukahama:Debug(("Warband Journal: opened in %.1f ms%s"):format(debugprofilestop() - start,
    isFirst and " (built the window)" or ""))
end

-- Moves the window to its saved place again (after a profile change).
function Module:ApplyLayout()
  if book then
    Jukahama.Movers:Apply(book.window)
  end
end

-- Puts the window back where it opens by default.
function Module:ResetLayout()
  if book then
    Jukahama.Movers:Reset(book.window, self.defaults.layout)
  else
    for key, value in pairs(self.defaults.layout) do
      self.db.layout[key] = value
    end
  end
end
