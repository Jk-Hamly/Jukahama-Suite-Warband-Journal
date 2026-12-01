local addonName, ns = ...
local Jukahama = Jukahama

local L = Jukahama.L
local Style = Jukahama.Style

-- The journal's ledger: every character's gold and currencies, as a character table
-- (JournalCharacterTable.lua): gold first, then every currency any character holds, under the
-- headings the currency tab gives them, and a column per character with its amount; the
-- warband's gold together by the heading. This character's gold and currencies are read live;
-- the others' are what was captured as each one played (JournalCapture.lua).
local Ledger = {}
ns.Pages = ns.Pages or {}
ns.Pages.ledger = Ledger
Ledger.title = L["Ledger"]

-- What a character with none of a currency shows.
local NO_VALUE = "--"
-- The gold row's mark in the entries (currencies are marked by their ID).
local GOLD = "gold"

local characterTable
local isRefreshQueued = false

-- Returns the table's rows: gold, then every currency any character holds, by its heading and
-- then its name.
local function BuildEntries(characters)
  local currencies, seen = {}, {}
  for _, character in ipairs(characters) do
    for currencyID, currency in pairs(character.record.ledger.currencies or {}) do
      if not seen[currencyID] then
        seen[currencyID] = true
        currencies[#currencies + 1] = { currencyID = currencyID, name = currency.name,
          icon = currency.icon, header = currency.header or "", depth = 1 }
      end
    end
  end
  table.sort(currencies, function(a, b)
    if a.header ~= b.header then
      return a.header < b.header
    end
    return a.name < b.name
  end)
  local entries = { { kind = GOLD, name = L["Gold"], icon = ns.Look.LEDGER_GOLD_ICON } }
  local header
  for _, currency in ipairs(currencies) do
    if currency.header ~= header then
      header = currency.header
      entries[#entries + 1] = { isCategory = true, name = header ~= "" and header
        or L["Currencies"], depth = 0 }
    end
    entries[#entries + 1] = currency
  end
  return entries
end

-- Returns a character's amount of a row: gold with coin icons, a currency as a count.
local function GetValue(character, entry)
  local ledger = character.record.ledger
  if entry.kind == GOLD then
    return Style:FormatMoney(ledger.money or 0)
  end
  local currency = ledger.currencies and ledger.currencies[entry.currencyID]
  if not currency then
    return NO_VALUE
  end
  return BreakUpLargeNumbers(currency.quantity or 0)
end

-- Returns the warband's gold together, by the left heading.
local function GetSummary(characters)
  local total = 0
  for _, character in ipairs(characters) do
    total = total + (character.record.ledger.money or 0)
  end
  return L["Warband: %s"]:format(Style:FormatMoney(total))
end

-- Captures this character's ledger again and shows every character's.
local function ShowLedger()
  ns.Capture:CaptureLedger()
  characterTable:Show(BuildEntries)
end

-- This character's gold or currencies changed: shows them again on the next frame.
local function OnLedgerChanged()
  if not isRefreshQueued then
    isRefreshQueued = true
    C_Timer.After(0, function()
      isRefreshQueued = false
      if characterTable:IsVisible() then
        ShowLedger()
      end
    end)
  end
end

-- Builds the page: its character table.
function Ledger:Create(page)
  characterTable = ns.CharacterTable:Create(page, { title = L["Ledger"], section = "ledger",
    getValue = GetValue, getSummary = GetSummary })
end

-- Shows every character's gold and currencies, and follows this character's while shown.
function Ledger:Show()
  ShowLedger()
  ns.module:RegisterEvent("PLAYER_MONEY", OnLedgerChanged)
  ns.module:RegisterEvent("CURRENCY_DISPLAY_UPDATE", OnLedgerChanged)
end

-- Stops following the gold and currencies.
function Ledger:Hide()
  ns.module:UnregisterEvent("PLAYER_MONEY")
  ns.module:UnregisterEvent("CURRENCY_DISPLAY_UPDATE")
end
