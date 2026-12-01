local addonName, ns = ...
local Jukahama = Jukahama

local L = Jukahama.L
local Style = Jukahama.Style
local Spellbook = Style.Spellbook

-- A table of the warband's characters across the book's two pages, shared by the pages that
-- compare characters (statistics, ledger): its rows down the left page (categories, and under
-- them the things compared, each with its icon when it has one), and on the right page a
-- column per character, this one first, then by level and name, with its value of each row,
-- under the character's round portrait (this character's own; the others', who cannot be drawn
-- while not logged in, their race's), which names the character when the pointer is on it.
-- More characters than the page holds are paged through with the arrows by the right heading.
-- Rows scroll as one list across both pages, so a row's values stay beside its name.
-- A page makes one with CharacterTable:Create(page, options), options being:
--   title       the left page's heading
--   section     the part of a character's record (JournalCapture.lua) a character needs
--   getValue    function(character, entry) returning the text of a character's value of a row;
--               character is { record, isPlayer }
--   getSummary  optional function(characters) returning text shown by the left heading
-- and shows it with table:Show(entries) (each entry { name, depth, icon, isCategory, ... } and
-- whatever getValue reads; or a function given the characters, returning them), and
-- table:Refresh() as values change.
local CharacterTable = {}
ns.CharacterTable = CharacterTable

local TableMixin = {}

-- Lists the characters with the table's section captured: this one first, then by level, then
-- by name.
local function ListCharacters(tbl)
  local characters = tbl.characters
  local playerKey = Jukahama.Database:GetCharacterKey()
  for i = #characters, 1, -1 do
    characters[i] = nil
  end
  for key, record in pairs(ns.Capture:GetCharacters()) do
    if record[tbl.section] and record.info then
      characters[#characters + 1] = { record = record, isPlayer = key == playerKey }
    end
  end
  table.sort(characters, function(a, b)
    if a.isPlayer ~= b.isPlayer then
      return a.isPlayer
    end
    local levelA, levelB = a.record.info.level or 0, b.record.info.level or 0
    if levelA ~= levelB then
      return levelA > levelB
    end
    return (a.record.info.name or "") < (b.record.info.name or "")
  end)
end

-- Places a category's heading on its row: its name standing on the spellbook's heading line,
-- the line drawn on both pages (under the names, and across the characters' columns), as the
-- pages' own headings are; a top category in the larger font.
local function PlaceCategory(tbl, row, entry, indent)
  local Look, gap = ns.Look, Spellbook.HEADING_GAP
  row.category:SetFontObject(entry.depth == 0 and Spellbook.FONT_NAME
    or Look.TABLE_CATEGORY_FONT)
  Style:ApplySpellbookTextColor(row.category)
  row.category:ClearAllPoints()
  row.category:SetPoint("BOTTOMLEFT", indent, Look.TABLE_LINE_LIFT + Spellbook.DIVIDER_HEIGHT
    + gap)
  row.category:SetText(entry.name)
  row.leftLine:ClearAllPoints()
  row.leftLine:SetPoint("BOTTOMLEFT", indent, Look.TABLE_LINE_LIFT)
  row.leftLine:SetPoint("RIGHT", row, "LEFT", tbl.leftWidth, 0)
  row.rightLine:ClearAllPoints()
  row.rightLine:SetPoint("BOTTOMLEFT", tbl.columnsLeft, Look.TABLE_LINE_LIFT)
  row.rightLine:SetPoint("RIGHT")
end

-- Fills a row: a category's heading, or a row's icon, name and each shown character's value.
local function FillRow(tbl, row, entry)
  local Look = ns.Look
  local isCategory = entry.isCategory == true
  row.category:SetShown(isCategory)
  row.leftLine:SetShown(isCategory)
  row.rightLine:SetShown(isCategory)
  row.name:SetShown(not isCategory)
  row.icon:SetShown(not isCategory and entry.icon ~= nil)
  -- A heading is not a row to follow across: no hover band.
  row:EnableMouse(not isCategory)
  local indent = (entry.depth or 0) * Look.TABLE_INDENT
  if isCategory then
    PlaceCategory(tbl, row, entry, indent)
  else
    indent = indent + Look.TABLE_INDENT
    row.icon:SetPoint("LEFT", indent, 0)
    row.icon:SetTexture(entry.icon)
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", indent + (entry.icon and Look.TABLE_ICON_SIZE
      + Spellbook.HEADING_GAP or 0), 0)
    row.name:SetPoint("RIGHT", row, "LEFT", tbl.columnsLeft - Spellbook.HEADING_GAP, 0)
    row.name:SetText(entry.name)
  end
  for column = 1, Look.TABLE_COLUMNS do
    local value = row.values[column]
    local character = tbl.characters[tbl.firstShown + column - 1]
    value:ClearAllPoints()
    value:SetPoint("CENTER", row, "LEFT", tbl.columnsLeft + (column - 0.5) * tbl.columnWidth, 0)
    value:SetWidth(tbl.columnWidth - Look.TABLE_VALUE_PADDING)
    value:SetText(not isCategory and character and tbl.getValue(character, entry) or "")
  end
end

-- Builds a row's parts the first time it is used, then fills it.
local function InitRow(tbl, row, entry)
  local Look = ns.Look
  if not row.values then
    row.category = Style:CreateSpellbookText(row, Look.TABLE_CATEGORY_FONT)
    row.category:SetWordWrap(false)
    row.leftLine = row:CreateTexture(nil, "ARTWORK")
    row.rightLine = row:CreateTexture(nil, "ARTWORK")
    for _, line in ipairs({ row.leftLine, row.rightLine }) do
      line:SetAtlas(Spellbook.DIVIDER_ATLAS)
      line:SetHeight(Spellbook.DIVIDER_HEIGHT)
    end
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(Look.TABLE_ICON_SIZE, Look.TABLE_ICON_SIZE)
    row.name = Style:CreateSpellbookText(row, Look.TABLE_NAME_FONT)
    row.name:SetWordWrap(false)
    row.values = {}
    for column = 1, Look.TABLE_COLUMNS do
      local value = Style:CreateSpellbookText(row, Look.TABLE_NAME_FONT)
      value:SetJustifyH("CENTER")
      value:SetWordWrap(false)
      row.values[column] = value
    end
    -- A hover band across the row, to follow it from its name to its values.
    Style:SetUpRowHighlight(row)
  end
  FillRow(tbl, row, entry)
end

-- Draws a character's portrait: this character's own, another's race and sex (the game draws
-- no one who is not logged in), or a question mark for one captured before races were.
local function SetPortrait(portrait, character)
  local info = character.record.info
  if character.isPlayer then
    SetPortraitTexture(portrait.art, "player")
  elseif info.race then
    portrait.art:SetAtlas(GetRaceAtlas(info.race:lower(),
      info.sex == ns.Look.FEMALE_SEX and "female" or "male", true))
  else
    portrait.art:SetTexture(ns.Look.TABLE_PORTRAIT_UNKNOWN)
  end
end

-- Shows the shown characters' portraits over their columns, the paging and the summary.
local function FillHeader(tbl)
  local Look = ns.Look
  local columns, characters = Look.TABLE_COLUMNS, tbl.characters
  for column = 1, columns do
    local character = characters[tbl.firstShown + column - 1]
    local portrait = tbl.portraits[column]
    portrait.character = character
    portrait:SetShown(character ~= nil)
    if character then
      SetPortrait(portrait, character)
    end
  end
  local last = math.min(#characters, tbl.firstShown + columns - 1)
  local isPaged = #characters > columns
  tbl.pageText:SetText(isPaged and L["%d-%d of %d"]:format(tbl.firstShown, last, #characters)
    or "")
  tbl.previousButton:SetShown(isPaged)
  tbl.nextButton:SetShown(isPaged)
  tbl.previousButton:SetEnabled(tbl.firstShown > 1)
  tbl.nextButton:SetEnabled(last < #characters)
  tbl.summary:SetText(tbl.getSummary and tbl.getSummary(characters) or "")
end

-- Places the columns on the right page, measured from the book's halves (laid out once shown).
local function PlaceColumns(tbl)
  local Look = ns.Look
  local listLeft, rightLeft = tbl.list:GetLeft(), tbl.rightArea:GetLeft()
  if not listLeft or not rightLeft then
    return
  end
  tbl.columnsLeft = rightLeft - listLeft
  tbl.leftWidth = tbl.leftArea:GetRight() - listLeft
  tbl.columnWidth = (tbl.list:GetRight() - rightLeft) / Look.TABLE_COLUMNS
  for column = 1, Look.TABLE_COLUMNS do
    local portrait = tbl.portraits[column]
    portrait:ClearAllPoints()
    portrait:SetPoint("CENTER", tbl.header, "LEFT",
      tbl.columnsLeft + (column - 0.5) * tbl.columnWidth, 0)
  end
end

-- Names the character under the pointer: in its class's colour, its level, race and class, and
-- its realm.
local function OnPortraitEnter(portrait)
  local info = portrait.character and portrait.character.record.info
  if not info then
    return
  end
  GameTooltip:SetOwner(portrait, "ANCHOR_BOTTOM")
  local color = info.class and C_ClassColor.GetClassColor(info.class) or HIGHLIGHT_FONT_COLOR
  GameTooltip:SetText(info.name or UNKNOWN, color:GetRGB())
  GameTooltip:AddLine(L["Level %d %s %s"]:format(info.level or 0, info.raceName or "",
    info.className or ""), 1, 1, 1)
  if info.realm then
    GameTooltip:AddLine(info.realm, GRAY_FONT_COLOR:GetRGB())
  end
  GameTooltip:Show()
end

-- Hides the portrait's tooltip.
local function OnPortraitLeave(portrait)
  if GameTooltip:IsOwned(portrait) then
    GameTooltip:Hide()
  end
end

-- Makes a column's portrait: round art in a gold ring, in a frame that names the character on
-- hover.
local function CreatePortrait(header)
  local Look = ns.Look
  local portrait = CreateFrame("Frame", nil, header)
  portrait:SetSize(Look.TABLE_PORTRAIT_SIZE, Look.TABLE_PORTRAIT_SIZE)
  portrait:EnableMouse(true)
  portrait.art = portrait:CreateTexture(nil, "ARTWORK")
  portrait.art:SetAllPoints()
  -- The race art is square; this character's own portrait comes round already.
  local mask = portrait:CreateMaskTexture()
  mask:SetTexture(Look.TABLE_PORTRAIT_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  mask:SetAllPoints()
  portrait.art:AddMaskTexture(mask)
  -- The Adventure Guide's gold ring round it, as the map's boss portraits have.
  local ring = portrait:CreateTexture(nil, "OVERLAY")
  ring:SetTexture(Look.TABLE_PORTRAIT_RING_FILE)
  ring:SetTexCoord(unpack(Look.TABLE_PORTRAIT_RING_TEXCOORD))
  local ringSize = Look.TABLE_PORTRAIT_SIZE / Look.TABLE_PORTRAIT_RING_SHARE
  ring:SetSize(ringSize, ringSize)
  ring:SetPoint("CENTER")
  portrait:SetScript("OnEnter", OnPortraitEnter)
  portrait:SetScript("OnLeave", OnPortraitLeave)
  return portrait
end

-- Shows the previous or next characters.
local function OnPageClick(button)
  local tbl, columns = button.table, ns.Look.TABLE_COLUMNS
  tbl.firstShown = math.max(1, math.min(tbl.firstShown + button.step * columns,
    #tbl.characters - columns + 1))
  tbl:Refresh()
end

-- Makes one of the page's two paging buttons.
local function CreatePageButton(tbl, text, step)
  local button = CreateFrame("Button", nil, tbl.rightArea, Style.Templates.BUTTON)
  button:SetSize(ns.Look.TABLE_PAGE_BUTTON_WIDTH, Style.Toolbar.SEARCH_HEIGHT)
  button:SetText(text)
  button.table, button.step = tbl, step
  button:SetScript("OnClick", OnPageClick)
  return button
end

-- Builds a table on a page (see the file's header for options): a heading on each half of the
-- book, the characters' names over their columns with the paging arrows, and the rows under
-- them across both halves.
function CharacterTable:Create(page, options)
  local Look = ns.Look
  local tbl = Mixin({ section = options.section, getValue = options.getValue,
    getSummary = options.getSummary, characters = {}, firstShown = 1, columnsLeft = 0,
    columnWidth = 0, portraits = {} }, TableMixin)
  local leftArea, rightArea = Style:CreateSpellbookPages(page)
  tbl.leftArea, tbl.rightArea = leftArea, rightArea
  local leftTitle, leftLine = Style:AddSpellbookHeading(leftArea, options.title)
  -- By the page's corner, not the heading's line: the line hangs from the title, whose right
  -- edge stops at these, so anchoring them to it would be a loop.
  tbl.summary = Style:CreateSpellbookText(leftArea, Spellbook.FONT_DETAIL)
  tbl.summary:SetPoint("TOPRIGHT", 0, -Look.TABLE_HEADING_TEXT_DROP)
  leftTitle:SetPoint("RIGHT", tbl.summary, "LEFT", -Spellbook.HEADING_GAP, 0)
  local rightTitle = Style:AddSpellbookHeading(rightArea, L["Characters"])

  tbl.nextButton = CreatePageButton(tbl, ">", 1)
  tbl.nextButton:SetPoint("TOPRIGHT", rightArea, "TOPRIGHT")
  tbl.previousButton = CreatePageButton(tbl, "<", -1)
  tbl.previousButton:SetPoint("RIGHT", tbl.nextButton, "LEFT", -Spellbook.HEADING_GAP, 0)
  tbl.pageText = Style:CreateSpellbookText(rightArea, Spellbook.FONT_DETAIL)
  tbl.pageText:SetPoint("RIGHT", tbl.previousButton, "LEFT", -Spellbook.HEADING_GAP, 0)
  rightTitle:SetPoint("RIGHT", tbl.pageText, "LEFT", -Spellbook.HEADING_GAP, 0)

  local header = CreateFrame("Frame", nil, page)
  header:SetPoint("TOPLEFT", leftLine, "BOTTOMLEFT", 0, -Spellbook.HEADING_GAP)
  header:SetPoint("RIGHT", rightArea, "RIGHT")
  header:SetHeight(Look.TABLE_HEADER_HEIGHT)
  tbl.header = header
  for column = 1, Look.TABLE_COLUMNS do
    tbl.portraits[column] = CreatePortrait(header)
  end

  local list, view = Style:CreateScrollList(page, Look.TABLE_ROW_HEIGHT)
  list:SetPoint("TOPLEFT", header, "BOTTOMLEFT")
  list:SetPoint("BOTTOMRIGHT", rightArea, "BOTTOMRIGHT",
    -Style.Layout.SCROLLBAR_GAP + Spellbook.SCROLLBAR_SHIFT, 0)
  tbl.list = list
  -- Made once per table: ForEachFrame and the view call these with (row, entry).
  tbl.fillRow = function(row, entry)
    FillRow(tbl, row, entry)
  end
  -- A category's row is taller: room above its heading, and its line under it.
  view:SetElementExtentCalculator(function(_, entry)
    return entry.isCategory and Look.TABLE_CATEGORY_HEIGHT or Look.TABLE_ROW_HEIGHT
  end)
  view:SetElementInitializer("Button", function(row, entry)
    InitRow(tbl, row, entry)
  end)
  return tbl
end

-- Shows entries (a new list each time they change, kept while they do not; or a function given
-- the characters that returns them) for the characters as captured now.
function TableMixin:Show(entries)
  ListCharacters(self)
  if type(entries) == "function" then
    entries = entries(self.characters)
  end
  self.firstShown = math.max(1, math.min(self.firstShown,
    #self.characters - ns.Look.TABLE_COLUMNS + 1))
  PlaceColumns(self)
  FillHeader(self)
  if entries ~= self.entries then
    self.entries = entries
    Style:SetListEntries(self.list, entries)
  else
    self.list:ForEachFrame(self.fillRow)
  end
end

-- Fills the header and the rows on show again (another page of characters, new values).
function TableMixin:Refresh()
  FillHeader(self)
  self.list:ForEachFrame(self.fillRow)
end

-- True while the table is on screen.
function TableMixin:IsVisible()
  return self.list:IsVisible()
end
