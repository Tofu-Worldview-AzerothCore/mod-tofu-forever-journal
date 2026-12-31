-- The Journal's core: facets, the properties entries can be sorted by. A facet is defined once, here, and both master systems read it: Filter (a section of its choices, J.Filters.Choices) and Organize (a way to sort the sidebar, J.OrderBy). A page picks the facets it uses and changes only what differs.
--
--   J.FACETS[key]               { key, name ("By expansion"), tip, when(), of(self, entry) -> node or nil }
--   a node                      { id, name, order, icon, coords, color, note, tip }: one value of the facet, as the sidebar and the Filter show it
--
-- A facet only one page has (a pet's group, a weapon's kind) is a table of the same shape in that page's file. One that a second page wants moves here.

local J = Journal
local ICONS = "Interface\\Icons\\"

local function hasProgression() return J.Has(J.HELLO_PROGRESSION) end

-- By the first progression stage of each expansion (Journal::Era in src/JournalSources.h).
J.EXPANSIONS = {
	{ stage = 0, id = "e1", order = 1, name = "Classic", icon = ICONS .. "INV_Misc_Map_01" },
	{ stage = 8, id = "e2", order = 2, name = "The Burning Crusade", icon = ICONS .. "Achievement_Zone_Outland_01" },
	{ stage = 13, id = "e3", order = 3, name = "Wrath of the Lich King", icon = ICONS .. "Achievement_Zone_Northrend_01" },
}
local EXPANSION_AT = {}
for _, x in ipairs(J.EXPANSIONS) do EXPANSION_AT[x.stage] = x end

-- By item quality, the best first.
J.RARITIES = {}
for quality, r in pairs({
	[0] = { "Poor", "INV_Misc_Gem_Stone_01" }, { "Common", "INV_Misc_Gem_Pearl_05" }, { "Uncommon", "INV_Misc_Gem_Emerald_01" }, { "Rare", "INV_Misc_Gem_Sapphire_01" },
	{ "Epic", "INV_Misc_Gem_Amethyst_01" }, { "Legendary", "INV_Misc_Gem_Topaz_01" }, { "Artifact", "INV_Misc_Gem_Opal_01" }, { "Heirloom", "INV_Misc_Gem_Diamond_01" },
}) do
	J.RARITIES[quality] = { id = "q" .. quality, order = 7 - quality, name = _G["ITEM_QUALITY" .. quality .. "_DESC"] or r[1], icon = ICONS .. r[2] }
end

-- A row for each progression stage, made when something first opens at it.
local stages = {}
local function stageRow(stage)
	local row = stages[stage]
	if not row then
		row = { id = "s" .. stage, order = stage, name = "Stage " .. stage, icon = EXPANSION_AT[J.ExpansionStage(stage)].icon, tip = J.TIER_NAMES[stage] }
		stages[stage] = row
	end
	return row
end

J.FACETS = {
	stage = {
		key = "stage", name = "By progression stage", tip = "The stage that opens each one.", when = hasProgression,
		of = function (_, e) return stageRow(tonumber(e.stage or e.era) or 0) end,
	},
	expansion = {
		key = "expansion", name = "By expansion", tip = "Which part of the progression opens each one on this server.", when = hasProgression,
		of = function (_, e) return EXPANSION_AT[J.ExpansionStage(e.era)] end,
	},
	rarity = {
		key = "rarity", name = "By rarity", tip = "The color of its name, the rarest first.",
		of = function (_, e)
			local r = J.RARITIES[e.quality or 1] or J.RARITIES[1]
			if not r.color then
				local red, green, blue = J.QualityColor(e.quality or 1)
				r.color = { r = red, g = green, b = blue }
			end
			return r
		end,
	},
}
