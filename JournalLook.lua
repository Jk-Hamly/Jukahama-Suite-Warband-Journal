local addonName, ns = ...

-- The journal's own look: its window, its pages' own sizes, its side tabs and art names, kept in
-- the module (CLAUDE.md section 6 exception). The book itself is the core's spellbook style
-- (Style.Spellbook).
ns.Look = {
  -- The window: fixed in size, like the spellbook, with no portrait (and so no strip under its
  -- title bar).
  WINDOW_WIDTH = 980,
  WINDOW_HEIGHT = 680,
  -- A boss's header on the dungeon page: its row's height, the spellbook's soft backplate glow
  -- behind its name (atlas spellbook-list-backplate, texels 1-317 x 313-419 of its 1024 sheet,
  -- whose glow is not centred: measured, its centre is 123, 49 into the art, so it is cropped to
  -- 246 x 98 round that centre) and how far the glow reaches past the name, and its portrait
  -- (the Adventure Guide's art, a little over half the guide's size, raised this far so its foot
  -- stands on the line's stroke), with the guide's question mark for a boss it has none of.
  BOSS_ROW_HEIGHT = 72,
  BOSS_BAND_FILE = 5506565, -- interface/spellbook/spellbookelements
  BOSS_BAND_TEXCOORD = { 1 / 1024, 247 / 1024, 313 / 1024, 411 / 1024 },
  BOSS_BAND_PAD = { 28, 12 },
  BOSS_PORTRAIT_SIZE = { 88, 44 },
  BOSS_PORTRAIT_RAISE = 3,
  BOSS_PORTRAIT_DEFAULT = "Interface/EncounterJournal/UI-EJ-BOSS-Default",
  -- The entrance card under a dungeon's name: its height, and the MapGen level its map is drawn
  -- at (the quest log card's, Style.QuestLog.CARD_LEVEL).
  CARD_HEIGHT = 120,
  CARD_MAP_LEVEL = 2,
  -- The loot page that docks beside the map (a boss marker opens it): as wide as one of the
  -- journal's two pages.
  BOSS_PAGE_WIDTH = 490,
  -- Its close button, in the page's top-right margin (off the page's top-right corner).
  BOSS_PAGE_CLOSE_OFFSET = { -12, -4 },
  -- The soft pulse on a loot row a search or a boss marker leads to: the selected row's glow,
  -- brightening to PULSE_ALPHA and fading back PULSE_COUNT times, each half PULSE_SECONDS long.
  PULSE_ALPHA = 0.8,
  PULSE_COUNT = 3,
  PULSE_SECONDS = 0.45,
  -- The search's suggestions under its box: how many at most, the room round them inside their
  -- panel, and how far above the instance list the panel sits.
  SUGGESTION_COUNT = 5,
  SUGGESTION_PADDING = 6,
  SUGGESTION_FRAME_LEVEL = 10,
  -- A suggestion's icon, telling what it leads to: Blizzard's map icons for a dungeon, a raid and
  -- a boss (an item shows its own icon), at this size.
  SUGGESTION_ICONS = { dungeon = "dungeon", raid = "raid", boss = "dungeonskull" },
  SUGGESTION_ICON_SIZE = 16,
  -- An item on the dungeon page: its name's and drop chance's fonts, a step under the
  -- spellbook's entry fonts (16 and 12).
  LOOT_FONT_NAME = "SystemFont_Med3",
  LOOT_FONT_DETAIL = "SystemFont_Small2",
  -- The room a challenge's row keeps above and below its wrapped text, in all.
  CHALLENGE_ROW_PADDING = 8,
  -- The challenges' categories: each top category's heading (its row's height), and the
  -- categories under it as tiles, this many to a row: a tile's height (its icon is the
  -- spellbook's, Style.Spellbook; a category without a challenge icon gets the fallback), the
  -- space round its icon and name, and how many lines its name takes.
  CATEGORY_TITLE_HEIGHT = 44,
  -- How far a heading's line stands above the tiles under it (the rest of the heading row's
  -- height is room above the heading, off the tiles before it).
  CATEGORY_TITLE_GAP_BELOW = 6,
  CATEGORY_COLUMNS = 3,
  CATEGORY_TILE_HEIGHT = 62,
  -- A tile's own size (its highlight's), centred in its column, a little under the row's height
  -- so tiles in rows one above the other keep apart.
  CATEGORY_TILE_SIZE = { 120, 60 },
  CATEGORY_TILE_PADDING = 2,
  CATEGORY_NAME_LINES = 1,
  CATEGORY_ICON_FALLBACK = "Interface/Icons/INV_Misc_QuestionMark",
  -- The Legacy track over the challenges' categories: its height; the Legacy window's bar art
  -- (LegacyProgressBarTemplate's: back, fill, and the frame round it, by these offsets from the
  -- fill, and the font of its count), the bar's height, how far its fill sits up from the back's
  -- bottom, its inset from the page's sides (room for the frame's art) and from the track's
  -- bottom (room for the frame's art below it); the gap between the bar and a milestone's icon
  -- (past the icon frame's 7 below the icon); and the line across the bar at each milestone.
  TRACK_HEIGHT = 78,
  TRACK_COUNT_FONT = "NumberFontNormal",
  TRACK_TICK_WIDTH = 2,
  TRACK_TICK_COLOR = { 0.24, 0.14, 0.05, 0.9 },
  TRACK_BACK_ATLAS = "Legacy-Progressbar-BG",
  TRACK_FILL_ATLAS = "Legacy-Progressbar-Fill",
  TRACK_FRAME_ATLAS = "Legacy-Progressbar-Frame",
  TRACK_FRAME_OFFSETS = { -8, 7, 8, -10 },
  TRACK_BAR_HEIGHT = 18,
  TRACK_FILL_LIFT = 3,
  TRACK_BAR_INSET = 8,
  TRACK_BAR_BOTTOM = 10,
  TRACK_ICON_GAP = 9,
  -- A row in the dungeon list: its height and how far a dungeon is set in under its heading.
  CATEGORY_HEIGHT = 22,
  CATEGORY_INDENT = 14,
  -- The side tabs down the window's right edge (Blizzard's LargeSideTabButtonTemplate): the
  -- first one's distance from the top, the gap between them, and each one's icon.
  TAB_OFFSET_Y = -60,
  TAB_GAP = 2,
  TAB_ICONS = {
    challenges = "Interface/Icons/achievement_guildperk_honorablemention",
    points = "Interface/Icons/achievement_guildperk_everybodysfriend",
    dungeons = "Interface/Icons/achievement_boss_ragnaros",
  },
  -- The Legacy points page: Blizzard's own tree panel, laid out as its Legacy window does (its
  -- background, the tree buttons, the points summary and the tree), and the way back to
  -- Blizzard's window at the bottom left.
  POINTS_BACKGROUND_ATLAS = "Legacy-Tree-Frame-background",
  POINTS_SELECTION_OFFSET = { -2, -205 },
  POINTS_SUMMARY_OFFSET = { 155, -22 },
  POINTS_PANEL_OFFSET = { -6, 8 },
  POINTS_DIVIDER_ATLAS = "Legacy-Tree-Frame-divider-Vertical",
  POINTS_DIVIDER_SIZE = { 12, 503 },
  POINTS_DIVIDER_OFFSET = { 128, -72 },
  POINTS_FALLBACK_OFFSET = { 12, 12 },
  -- How many frame levels the tree buttons and points summary sit above the tree, as Blizzard's
  -- window layers them.
  POINTS_OVERLAY_LEVEL = 10,
}
