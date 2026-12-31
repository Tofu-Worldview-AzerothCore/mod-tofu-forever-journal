-- Tofu Worldview fork: the reserved keys, orders, names, and server command prefixes of the Tofu tabs (batch dec18-journal), and Journal.TofuTab, which each Tofu<Tab>.lua calls. Server side: src/JournalTofu.h.
--
-- A Tofu tab stays hidden until its file passes enabled = true:
--
--   Journal.TofuTab("gear", {
--       enabled = true,
--       build = function (panel) end,    -- once, the first time the tab is shown
--       onShow = function (panel) end,   -- (optional)
--       onHide = function (panel) end,   -- (optional)
--   })
--
-- The key, order, and name come from J.TOFU_TABS; spec.name overrides the name. Which top tab it sits under comes from J.TOP_TABS above, not from order.

local J = Journal

-- The window's two levels (Shell S1): eight top tabs along the bottom, and each top tab's sub-tabs in a row under the window title. Every section (built-in, Tofu, or another addon's) keeps its own key and registers as before; this map alone places it. subs lists the sub-tabs in the order they show; a sub-tab that is not registered (its file disabled or not written yet) is skipped, and a top tab with none is hidden. A key with no row here goes to Server (key info), after Server's own sub-tabs, with a log line.
--
-- A J.SUB_DIVIDER ("|") in subs draws a divider there, on any top tab; Frame.lua (layoutSubs) has its look and size. It never starts or ends a row, whatever is hidden beside it.
--
-- This file loads before Frame.lua (Journal.toc), so the map is in place when Frame.lua adds the upstream tabs.
-- notice: the text of the Work in Progress notice that covers the page each time one of the top tab's sub-tabs opens (Chris, 2026-12-25; showNotice in Frame.lua). A finished tab loses it. A row of J.TOFU_TABS can have one too, for that sub-tab alone.
-- shared: Horde and Alliance characters add to one progress there, so its labels and title are never split by faction, except on the sub-tabs in split (Chris, 2026-12-26; Frame.lua, isShared).
J.SUB_DIVIDER = "|"
J.TOP_TABS = {
	{ key = "achievements", name = "Accomplishments", subs = { "achievements", "titles", "challenges", "progression", "statistics" } },
	{ key = "world", name = "PvE: World", subs = { "explore", "quests", "reputations", "library", "|", "rares", "critters", "bosses", "|", "events" }, shared = true, split = { quests = true } },
	{ key = "pve", name = "PvE: Dungeons & Raids", subs = { "dungeons", "emblems" }, shared = true, notice = "Dungeons & Raids is still being built. You can look around and use it, but some things may be missing or wrong." },
	{ key = "pvp", name = "PvP", subs = { "pvpcombat", "pvpbg", "pvparena", "pvp", "pvpworld", "pvpbounty", "pvpbosses" } },
	{ key = "collections", name = "Collections", subs = { "mounts", "pets", "stable", "toys", "consumables", "appearance", "curiosities", "fish", "gear" }, shared = true },
	{ key = "professions", name = "Professions", subs = { "profoverview", "professions", "profsecondary", "profother", "profpath", "profcatalog" }, shared = true },
	{ key = "character", name = "Character", subs = { "trygear", "charpet", "stats", "companions", "spells", "talents", "group", "guild", "who", "services" } },
	{ key = "info", name = "Server", subs = { "server", "patches", "report", "directory" } },
}
J.TOP_TAB_DEFAULT = "info"

-- Section key to { top = top tab key, rank = place in its row, group = how many dividers come before it }.
J.TAB_GROUP = {}
for _, top in ipairs(J.TOP_TABS) do
	local group = 0
	for rank, key in ipairs(top.subs) do
		if key == J.SUB_DIVIDER then group = group + 1 else J.TAB_GROUP[key] = { top = top.key, rank = rank, group = group } end
	end
	-- Its line in the Key Bindings window; Bindings.xml has a JOURNAL_TAB_<KEY> for each.
	_G["BINDING_NAME_JOURNAL_TAB_" .. top.key:upper()] = "Tab: " .. top.name
end

J.TOFU_TABS = {
	achievements = { name = "Achievements", order = 60, prefixes = { "ACH" }, file = "TofuAchievements.lua" }, -- the Accomplishments sub-tabs share TofuAccomplish.lua
	statistics = { name = "Statistics", order = 61, prefixes = { "STAT" }, file = "TofuStatistics.lua", notice = "Statistics works, but it still needs one last audit before it is finished. Until then, some numbers may be missing or wrong." },
	titles = { name = "Titles", order = 62, prefixes = { "TTL" }, file = "TofuTitles.lua" },
	challenges = { name = "Challenges & Progression", order = 63, prefixes = { "CHL" }, file = "TofuChallenges.lua" },
	progression = { name = "Progression", order = 64, prefixes = {}, file = "TofuProgression.lua" }, -- shares CHL
	stable = { name = "Stable", order = 45, prefixes = { "STB" }, file = "TofuCollectStable.lua" },
	gear = { name = "Gear Vault", order = 65, prefixes = { "GEAR" }, file = "TofuGear.lua" },
	professions = { name = "Primary", order = 70, prefixes = { "PROF" }, file = "TofuProfessions.lua" },
	profsecondary = { name = "Secondary", order = 71, prefixes = {}, file = "TofuProfessions.lua" }, -- shares PROF
	profother = { name = "Other", order = 72, prefixes = {}, file = "TofuProfessions.lua" }, -- shares PROF
	profoverview = { name = "Overview", order = 73, prefixes = { "CRF" }, file = "TofuProfessionOverview.lua" },
	profpath = { name = "Leveling Path", order = 74, prefixes = {}, file = "TofuProfessionOverview.lua", notice = "Leveling Path is still being built. None of it works yet; the page says what it will do." },
	profcatalog = { name = "Compendium", order = 75, prefixes = { "CMP" }, file = "TofuCompendium.lua" },
	explore = { name = "Exploration", order = 72, prefixes = { "EXP" }, file = "TofuExplore.lua" },
	rares = { name = "Rares", order = 75, prefixes = { "BTY" }, file = "TofuBounty.lua" },
	critters = { name = "Critters", order = 76, prefixes = {}, file = "TofuBounty.lua" }, -- shares BTY
	bosses = { name = "World Bosses", order = 77, prefixes = {}, file = "TofuBounty.lua" }, -- shares BTY
	library = { name = "Library", order = 78, prefixes = { "LIB" }, file = "TofuLibrary.lua" },
	reputations = { name = "Reputations", order = 79, prefixes = { "REP" }, file = "TofuReputations.lua" },
	events = { name = "World Events", order = 79.5, prefixes = { "WEV" }, file = "TofuWorldEvents.lua" },
	pvp = { name = "Honor Rank", order = 80, prefixes = { "PVP" }, file = "TofuPvpRank.lua" }, -- the PvP top tab's sub-tabs share the server prefix PVP; shared code: TofuPvp.lua
	pvpbg = { name = "Battlegrounds", order = 81, prefixes = {}, file = "TofuPvpBattlegrounds.lua" },
	pvparena = { name = "Arena", order = 82, prefixes = {}, file = "TofuPvpArena.lua" },
	pvpworld = { name = "Objectives", order = 83, prefixes = {}, file = "TofuPvpWorld.lua" },
	pvpbounty = { name = "Bounties", order = 84, prefixes = {}, file = "TofuPvpBounty.lua" },
	pvpcombat = { name = "World", order = 84, prefixes = {}, file = "TofuPvpCombat.lua" },
	pvpbosses = { name = "Faction Bosses", order = 84, prefixes = {}, file = "TofuPvpBosses.lua" },
	emblems = { name = "Badges and Emblems", order = 86, prefixes = { "EMB" }, file = "TofuEmblems.lua", notice = "Badges and Emblems is still being built. You can look around and use it, but some things may be missing or wrong." },
	services = { name = "Services & Settings", order = 89, prefixes = { "SVC" }, file = "TofuServices.lua" },
	stats = { name = "Attributes & Skills", order = 89, prefixes = { "CST" }, file = "TofuStats.lua" },
	trygear = { name = "Equipment", order = 89, prefixes = { "CST" }, file = "TofuTryGear.lua" },
	spells = { name = "Spellbook", order = 89, prefixes = {}, file = "TofuSpells.lua" }, -- no server side, as Talents, Group, and Who
	talents = { name = "Talents", order = 89, prefixes = {}, file = "TofuTalents.lua" },
	guild = { name = "Guild", order = 89, prefixes = { "PPL" }, file = "TofuGuild.lua" }, -- shared by these three: TofuPeople.lua
	group = { name = "Group", order = 89, prefixes = { "GRP" }, file = "TofuGroup.lua" },
	who = { name = "Who", order = 89, prefixes = {}, file = "TofuWho.lua" },
	charpet = { name = "Pet", order = 89, prefixes = {}, file = "TofuCharPet.lua", notice = "Pet is still being built. None of it works yet; the page says what it will do." }, -- not pets, which is Collections' page of companions
	companions = { name = "Mounts & Companions", order = 89, prefixes = {}, file = "TofuCompanions.lua", notice = "Mounts & Companions is still being built. None of it works yet; the page says what it will do." },
	report = { name = "Report an Issue", order = 89, prefixes = {}, file = "TofuReport.lua", notice = "Report an Issue is still being built. None of it works yet; the page says what it will do." },
	patches = { name = "Patch Notes", order = 89, prefixes = { "PNT" }, file = "TofuPatches.lua" },
	server = { name = "Wiki", order = 90, prefixes = { "SRV" }, file = "TofuServer.lua" },
}

-- Adds a reserved Tofu tab when spec.enabled is true. Returns its panel, or nil while it is hidden.
function Journal.TofuTab(key, spec)
	local reserved = J.TOFU_TABS[key]
	assert(reserved, "Journal.TofuTab: '" .. tostring(key) .. "' is not a reserved Tofu tab")
	spec = spec or {}
	if not spec.enabled then return nil end
	return Journal.RegisterTab({
		key = key, name = spec.name or reserved.name, order = reserved.order, icon = spec.icon,
		build = spec.build, onShow = spec.onShow, onHide = spec.onHide,
	})
end
