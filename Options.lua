local addonName, ns = ...
local Jukahama = Jukahama

local L = Jukahama.L
local Module = ns.module

-- The character chosen to forget, and how long the Forget button waits for its confirming click.
local forgetKey
local CONFIRM_SECONDS = 4

-- Fills the menu of captured characters (this one left out: it is captured again as it plays).
local function BuildCharacterMenu(_, root)
  local current = Jukahama.Database:GetCharacterKey()
  local keys = {}
  for key in pairs(ns.Capture:GetCharacters()) do
    if key ~= current then
      keys[#keys + 1] = key
    end
  end
  table.sort(keys)
  for _, key in ipairs(keys) do
    root:CreateRadio(key, function(value)
      return forgetKey == value
    end, function(value)
      forgetKey = value
    end, key)
  end
  if #keys == 0 then
    root:CreateTitle(L["No other characters captured yet"])
  end
end

-- Registers the journal's page with the core options window.
function Module:RegisterOptionsPage()
  local Options = Jukahama.Options

  -- Builds the page the first time it is shown.
  local function BuildPage(panel)
    local layout = Options:CreateLayout(panel)
    Options:AddHeading(layout, L["Warband Journal"], "HEADING")
    Options:AddDescription(layout, L["Your warband's Legacy, challenges and points in one book. "
      .. "It opens with the Legacy key and button. Each character is saved as you play it."])

    Options:AddHeading(layout, L["Saved characters"], "HEADER")
    Options:AddDescription(layout, L["Every character you log in on is saved for the journal, "
      .. "with its level, Legacy, professions, statistics, gold and currencies."])
    local tooltip = L["Choose a character, then Forget (click twice): its saved information is "
      .. "removed until you log in on it again."]
    local dropdown = Options:AddDropdown(layout, L["Forget a character"], BuildCharacterMenu,
      tooltip)
    dropdown:SetDefaultText(L["Choose a character"])
    local button = Options:AddRowButton(dropdown, L["Forget"], nil, tooltip)
    local timer
    button:SetScript("OnClick", function()
      if not forgetKey then
        return
      end
      if timer then
        timer:Cancel()
        timer = nil
        button:SetText(L["Forget"])
        ns.Capture:GetCharacters()[forgetKey] = nil
        forgetKey = nil
        dropdown:GenerateMenu()
      else
        button:SetText(L["Click again to confirm"])
        timer = C_Timer.NewTimer(CONFIRM_SECONDS, function()
          timer = nil
          button:SetText(L["Forget"])
        end)
      end
    end)

    Options:AddHeading(layout, L["Position"], "HEADER")
    Options:AddButton(layout, L["Reset window position"], function()
      self:ResetLayout()
    end, L["Puts the journal back in the middle of the screen."])
  end

  Options:RegisterPage(self.name, L["Warband Journal"], BuildPage,
    ns.Look.TAB_ICONS.points)
end
