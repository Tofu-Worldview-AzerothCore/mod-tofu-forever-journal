-- Tofu Worldview fork: World's Critters tab (key critters), laid out as the Stable's Bestiary (Chris, 2026-12-30). Server commands BTYC and BTYP (src/JournalTofuBounty.cpp); what it shares with Rares and World Bosses is J.Bounty (TofuBounty.lua). Docs: claude/cj/world.md, Rares, Critters, and World Bosses.
--
-- Left: the critters by kind, place, or expansion, and the pinned ones. What nobody can meet stands under Unobtainable, gray and in no total (Chris, 2026-12-31). Middle: a row for each critter, green once somebody of the view killed it or gave it a /love, with a skull once it was killed; a click opens it to the places where it lives, each a click from Exploration's map or the dungeon's page. Right: the critter picked, large.

local J = Journal
local B = J.Bounty

local KEY = "critters"
local LIST_WIDTH = 290 -- as the Bestiary's
local SKULL = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
local ICONS = "Interface\\Icons\\"

-- What Organize calls a kind: a group, and in it families with the names of their critters, by the models they have (CreatureDisplayInfo.dbc). A critter no family names goes by a word of its name (words), else to the last family.
local KINDS = {
	{ id = "small", name = "Small Mammals", icon = "Spell_Magic_PolymorphRabbit", families = {
		{ id = "rats", name = "Rats and Mice", icon = "INV_Misc_Monster_MouseTail", words = { "rat", "mouse", "vermin" }, names = {} },
		{ id = "rabbits", name = "Rabbits and Hares", icon = "Spell_Magic_PolymorphRabbit", words = { "rabbit", "hare", "bunny", "wabbit", "wolpertinger" }, names = { "Fizzles", "Fluffy", "Thudder" } },
		{ id = "squirrels", name = "Squirrels and Marmots", icon = "INV_Misc_MonsterTail_03", words = { "squirrel", "marmot", "lemming", "prairie dog", "gopher" }, names = { "Noarm", "Nibbles", "Trapped Animal" } },
		{ id = "skunks", name = "Skunks", icon = "INV_Misc_Pelt_03", words = { "skunk" }, names = { "Flora" } },
	} },
	{ id = "farm", name = "Farm and Pasture", icon = "Spell_Nature_Polymorph_Cow", families = {
		{ id = "cattle", name = "Cows and Pigs", icon = "Spell_Nature_Polymorph_Cow", words = { "cow", "swine", "piglet", "bovine" }, names = { "Bess" } },
		{ id = "sheep", name = "Sheep and Rams", icon = "Spell_Nature_Polymorph", words = { "sheep", "ewe", "ram" }, names = {} },
		{ id = "chickens", name = "Chickens", icon = "Spell_Magic_PolymorphChicken", words = { "chicken" }, names = { "\"Plucky\" Johnson" } },
		{ id = "horses", name = "Horses", icon = "Ability_Mount_RidingHorse", words = { "horse", "steed", "blanchy" }, names = {} },
	} },
	{ id = "wild", name = "Wild Grazers", icon = "Achievement_WorldEvent_Reindeer", families = {
		{ id = "deer", name = "Deer", icon = "Achievement_WorldEvent_Reindeer", words = { "deer", "fawn", "bambina" }, names = {} },
		{ id = "gazelles", name = "Gazelles", icon = "Ability_Druid_Cower", words = { "gazelle", "talbuk" }, names = {} },
	} },
	{ id = "tame", name = "Cats and Dogs", icon = "Ability_Hunter_Pet_Cat", families = {
		{ id = "cats", name = "Cats", icon = "Ability_Hunter_Pet_Cat", words = { "cat", "bigglesworth" }, names = { "Badluck", "Cleo", "Effsee", "Fuzz", "Narnie", "Niblet", "Salome", "Twinkle", "Underfoot", "Zena" } },
		{ id = "dogs", name = "Dogs", icon = "Ability_Hunter_Pet_Wolf", words = { "dog" }, names = { "Fang", "Fei Fei", "Lady", "Soot", "Spike", "Tinkerbell" } },
	} },
	{ id = "birds", name = "Birds", icon = "INV_Feather_01", families = {
		{ id = "turkeys", name = "Turkeys", icon = "INV_Thanksgiving_Turkey", words = { "turkey" }, names = {} },
		{ id = "penguins", name = "Penguins", icon = "INV_Misc_PenguinPet", words = { "penguin" }, names = {} },
		{ id = "flying", name = "Birds of the Air", icon = "INV_Misc_Birdbeck_01", words = { "parrot", "tickbird", "stormcrow", "bat", "cockatrice", "dragonhawk", "hippogryph", "kaliri", "skytalon" }, names = { "Blackbeak", "Corvax", "Cricket", "Jia", "Molly", "O'Reily", "Ragnarose", "Rook", "Treasure" } },
	} },
	{ id = "water", name = "Water and Swamp", icon = "Spell_Shaman_Hex", families = {
		{ id = "frogs", name = "Frogs and Toads", icon = "Spell_Shaman_Hex", words = { "frog", "toad", "biletoad" }, names = { "Jubjub", "Umpi" } },
		{ id = "snakes", name = "Snakes", icon = "Ability_Hunter_SnakeTrap", words = { "snake", "adder", "moccasin", "serpent", "viper" }, names = { "Serpentshrine Parasite" } },
		{ id = "shells", name = "Crabs, Turtles, and Crocolisks", icon = "Ability_Hunter_Pet_Crab", words = { "crab", "turtle", "crocolisk" }, names = { "Crunchy", "Crusty Bob" } },
		{ id = "fish", name = "Fish", icon = "INV_Misc_Fish_01", words = { "fish", "trout" }, names = {} },
	} },
	{ id = "bugs", name = "Bugs and Crawlers", icon = "Ability_Hunter_Pet_Spider", families = {
		{ id = "spiders", name = "Spiders and Scorpions", icon = "Ability_Hunter_Pet_Spider", words = { "spider", "scorpion", "crawler", "bloodling" }, names = {} },
		{ id = "beetles", name = "Beetles and Roaches", icon = "INV_Pet_Cockroach", words = { "roach", "cockroach", "beetle", "bug", "insect", "termite", "scarab", "swarm", "honeybee" }, names = { "Hazzali Parasite", "Wood Mite" } },
		{ id = "maggots", name = "Maggots and Worms", icon = "Ability_Hunter_Pet_Worm", words = { "maggot", "larva", "parasite", "bloodworm", "worm" }, names = {} },
	} },
	{ id = "odd", name = "Spirits and Oddities", icon = "Spell_Nature_WispSplode", families = {
		{ id = "wisps", name = "Wisps", icon = "Spell_Nature_WispSplode", words = { "wisp" }, names = {} },
		{ id = "others", name = "Others", icon = "INV_Misc_QuestionMark", words = {}, names = { "Sagan" } },
	} },
}
-- What nobody can meet (e.gone), whatever its kind: in every order it stands under this row, and in no total.
local GONE = { id = "gone", name = "Unobtainable", icon = ICONS .. "INV_Misc_Bone_Skull_02", order = 99, tip = "Critters that nothing brings on this server: never released, or of an event that is over." }

local FAMILY_OF, OTHERS = {}, nil -- by name
for i, k in ipairs(KINDS) do
	k.order, k.icon = i, ICONS .. k.icon
	for n, f in ipairs(k.families) do
		f.order, f.icon, f.kind = n, ICONS .. f.icon, k
		for _, name in ipairs(f.names) do FAMILY_OF[name] = f end
		OTHERS = f
	end
end

local function familyOf(name)
	if FAMILY_OF[name] then return FAMILY_OF[name] end
	local words = " " .. name:lower():gsub("[^%a]+", " ") .. " "
	for _, k in ipairs(KINDS) do
		for _, f in ipairs(k.families) do
			for _, word in ipairs(f.words) do if words:find(" " .. word .. " ", 1, true) then return f end end
		end
	end
	return OTHERS
end

local done = B.CritterDone
local function saved() return B.Saved(KEY) end

-----------------------------------------
-- the list: { view, at, entries, copies }, a copy being a critter in one of its places, for the order that has a row for each

local known, asking = {}, {}
J.On("CACHE_RESET", function () known = {} end)

local function num(v) return tonumber(v) or 0 end
local function text(v) return J.Unescape(tostring(v or "-")) end

local function load(view, answer)
	if asking[view] then table.insert(asking[view], answer) return end
	asking[view] = { answer }
	J.Request("BTYC", { view }, function (result)
		local out
		if result then
			out = { view = view, at = J.Now(), entries = {}, copies = {} }
			local byId = {}
			for _, r in ipairs(result.rows) do
				local id = num(r[2])
				if r[1] == "C" then
					local e = { id = id, low = num(r[3]), high = num(r[4]), state = num(r[5]), kills = num(r[6]), lastKill = num(r[7]), name = text(r[8]), killedBy = J.NonEmpty(text(r[9])), killedAt = num(r[10]), lovedBy = J.NonEmpty(text(r[11])), lovedAt = num(r[12]), how = J.NonEmpty(text(r[13])), gone = num(r[14]) == 1, event = J.NonEmpty(text(r[15])), era = 0, places = {} }
					e.family = familyOf(e.name)
					-- When it was first had, whichever came first.
					e.had = e.killedAt > 0 and e.lovedAt > 0 and math.min(e.killedAt, e.lovedAt) or math.max(e.killedAt, e.lovedAt)
					byId[id] = e
					table.insert(out.entries, e)
				elseif r[1] == "P" and byId[id] then
					local where = tostring(r[4])
					local p = { group = num(r[3]), at = num(r[5]), inside = where == "I", opens = (where == "I" or where == "O") and num(r[5]) > 0, id = where:lower() .. num(r[5]), era = num(r[6]), count = num(r[7]), label = text(r[8]), parent = text(r[9]), areas = J.NonEmpty(text(r[10])) }
					table.insert(byId[id].places, p)
				end
			end
			table.sort(out.entries, function (a, b) if a.name ~= b.name then return a.name < b.name end return a.id < b.id end)
			for _, e in ipairs(out.entries) do
				table.sort(e.places, function (a, b)
					local x, y = B.ORDER[a.parent] or 5, B.ORDER[b.parent] or 5
					if x ~= y then return x < y end
					return a.label < b.label
				end)
				-- It is open to a character as soon as one of its places is.
				if #e.places == 0 then table.insert(out.copies, setmetatable({ first = true }, { __index = e })) end -- nothing gives it
				for i, p in ipairs(e.places) do
					e.era = i == 1 and p.era or math.min(e.era, p.era)
					table.insert(out.copies, setmetatable({ place = p, era = p.era, first = i == 1 }, { __index = e }))
				end
			end
			known[view] = out
		end
		local list = asking[view]
		asking[view] = nil
		for _, fn in ipairs(list) do fn(out) end
	end)
end

-----------------------------------------
-- what is said about one

local GRAY = { 0.6, 0.6, 0.6 }

local function levels(e) return e.low == e.high and tostring(e.low) or e.low .. "-" .. e.high end

-- The event a critter is there for, in the violet of what doesn't stay.
local function limited(e) return "|cffc299ffLimited time: " .. e.event .. "|r" end

-- Why nobody can meet it.
local function whyGone(e) return e.event and e.event .. " is over on this server." or "Nothing on this server brings it." end

local function facts(e)
	local out = { e.family.name, "level " .. levels(e) }
	if B.Loved(e.state) then table.insert(out, "|cffff99ccLoved" .. B.ByWhom(e.lovedBy, e.lovedAt) .. "|r") end
	if B.Killed(e.state) then table.insert(out, "|cff66ff66Killed" .. B.ByWhom(e.killedBy, e.killedAt) .. "|r") end
	if e.event then table.insert(out, limited(e)) end
	if e.gone then
		table.insert(out, "|cffff5555Unobtainable|r")
	elseif not done(e) then
		table.insert(out, "|cffff6666Not yet: kill it, or target it and type /love|r")
	end
	if J.StageLocked(e.era) then table.insert(out, J.StageTag(e.era)) end
	return out
end

local function factsHover(tip, o)
	local e = o.entry
	tip:SetText(e.name, 1, 1, 1)
	for _, l in ipairs(B.KillLines(e)) do tip:AddLine(l[1], l[2][1], l[2][2], l[2][3], true) end
	if B.Loved(e.state) then
		local who = B.ByWhom(e.lovedBy, e.lovedAt)
		tip:AddLine("|cffff99ccLoved|r" .. (who ~= "" and who or " (an achievement shows it)"), 1, 1, 1, true)
	else
		tip:AddLine("Not loved yet: target it and type /love", 1, 1, 1, true)
	end
	if e.event then tip:AddLine(limited(e), 1, 1, 1, true) end
	if e.gone then tip:AddLine(whyGone(e) .. " It counts in no total.", 1, 0.33, 0.33, true) else tip:AddLine("Either one collects it.", 1, 0.82, 0, true) end
	tip:AddLine("ID " .. e.id, 0.6, 0.6, 0.6)
end

-- The hover's line on the skull; whether there was anything to say.
local function killedMark(tip, killed)
	if killed then tip:AddLine("Killed", 1, 0.82, 0) end
	return killed
end

-----------------------------------------
-- the page

local wanted -- the zone a link asked for (J.OpenBounty)

local function build(panel)
	-- spread: the critters opened to their places, by ID.
	local state = { spread = {}, lines = {} }
	local list

	local function byPlace() return saved().organize == "place" end

	-- A click on a place: its ground on Exploration, or the page of the dungeon or raid.
	local function openPlace(e, p)
		if p.inside then J.OpenInstance(p.at) return end
		local mine = {}
		state.asked = mine
		J.OpenGround("BTYP", { tostring(e.id), tostring(p.group) }, { zone = p.at, name = e.name, label = e.name .. ", level " .. levels(e), place = p.label, wanted = function () return state.asked == mine and panel:IsVisible() end })
	end

	-- The critters that pass (panel.Page.entries), each with its places under it while it is open.
	local function lines()
		local out = {}
		for _, e in ipairs(panel.Page.entries) do
			table.insert(out, { entry = e })
			if state.spread[e.id] then
				for _, p in ipairs(e.places) do table.insert(out, { entry = e, place = p }) end
				if #e.places == 0 then table.insert(out, { entry = e, nowhere = true }) end
			end
		end
		return out
	end

	local function drawRows()
		local page = panel.Page
		if not list or not page or not page.entries then return end
		local count, offset = list.Begin()
		for i = 1, count do
			local b, r = list.rows[i], state.lines[offset + i]
			b.row = r
			J.SetShown(b, r ~= nil)
			if r and r.nowhere then
				b:Fill({ cell = "Nowhere", sub = whyGone(r.entry) })
			elseif r and r.place then
				local p, locked = r.place, J.StageLocked(r.place.era)
				b:Fill({ cell = p.at == 0 and "Summoned" or p.label, side = p.count > 0 and p.count .. (p.count == 1 and " spot" or " spots") or p.at > 0 and "summoned" or "", sub = (r.entry.event and limited(r.entry) or p.areas or p.parent) .. (locked and "  |cffff6655(stage " .. p.era .. ")|r" or "") })
			elseif r then
				local e = r.entry
				b:Fill({ label = e.name, icon = e.family.icon, level = 0, open = state.spread[e.id] or false, done = done(e), gray = e.gone, color = e.gone and GRAY or nil, mark = B.Killed(e.state), locked = J.StageLocked(e.era) and not done(e), picked = page.picked ~= nil and page.picked.id == e.id })
			end
		end
		list.Update(#state.lines, page.message)
	end

	local function click(b)
		local r = b.row
		if not r or r.nowhere then return end
		if r.place then
			if not r.place.opens then return end
			-- Back returns to the critter it was a place of.
			if not panel.Page.picked or panel.Page.picked.id ~= r.entry.id then panel.Page.Select(r.entry) end
			J.Step(openPlace, r.entry, r.place)
			return
		end
		-- The first click on a critter shows it with its places, the next puts them away.
		local e, page = r.entry, panel.Page
		state.spread[e.id] = not (page.picked and page.picked.id == e.id and state.spread[e.id]) or nil
		page.Select(e)
	end

	local function hover(tip, b)
		local r = b.row
		if not r then return end
		local e, p = r.entry, r.place
		if r.nowhere then tip:SetText(whyGone(e), 1, 1, 1, 1, true) return end
		if not p then
			tip:SetText(e.name, 1, 1, 1)
			killedMark(tip, B.Killed(e.state))
			return
		end
		tip:SetText(e.name, 1, 1, 1)
		tip:AddLine(p.label .. (p.areas and ": " .. p.areas or ""), 0.75, 0.75, 0.75, true)
		if e.event then tip:AddLine(limited(e), 1, 1, 1, true) end
		if J.StageLocked(p.era) then tip:AddLine(J.LockLine(p.era), 1, 0.4, 0.3, true) end
		if p.opens then tip:AddLine(p.inside and "Click to open its page" or "Click to reveal in map", 0.5, 0.9, 0.5) end
	end

	local page = J.CreateCatalogPage(panel, {
		key = KEY, saved = saved, loading = "Loading the critters...",
		data = {
			perView = true,
			peek = function (view) return known[view] end,
			load = load,
			outdated = function (view) return B.Outdated(known[view]) end,
			items = function (data) return byPlace() and data.copies or data.entries end,
			report = function (data)
				local n, total = 0, 0
				for _, e in ipairs(data.entries) do
					if not e.gone then
						total = total + 1
						if done(e) then n = n + 1 end
					end
				end
				J.ReportProgress(KEY, data.view, n, total, B.SECTIONS.C.tip)
			end,
		},
		organize = {
			orders = {
				{ key = "kind", name = "By kind", tip = "What sort of animal it is.", path = function (e) return e.gone and { GONE } or { e.family.kind, e.family } end },
				{ key = "place", name = "By place", tip = "Where they live: continents and their zones, dungeons and raids, and what is summoned.", path = function (e)
					if e.gone then return { GONE } end
					local p = e.place or e.places[1]
					return p and { B.LandNode("C", p.parent), { id = p.id, name = p.label, icon = J.NameIcon(p.label) } }
				end },
				J.OrderBy(J.Derive(J.FACETS.expansion, { of = function (_, e) return e.gone and GONE or J.FACETS.expansion:of(e) end }), function (e) return e.gone and {} or { e.family } end, { tip = "Which part of the progression opens the first place of each on this server." }),
			},
			-- A search looks through every place at once, so there a critter is listed once. The page asks with a view, the sidebar without.
			keep = function (e, view) return not view or e.first ~= false or not panel.Page or not panel.Page.Searching() end,
			count = function (e)
				if e.gone then return 0, 0 end
				return done(e) and 1 or 0, 1
			end,
			pinned = J.Derive(J.PINNED, { is = function (e) return e.first ~= false and J.IsPinned(KEY, e.id) end }),
		},
		search = { delay = 0.2, match = function (e, words)
			if e.name:lower():find(words, 1, true) or e.family.name:lower():find(words, 1, true) or tostring(e.id) == words then return true end
			for _, p in ipairs(e.places) do if p.label:lower():find(words, 1, true) then return true end end
			return false
		end },
		list = {
			width = LIST_WIDTH, draw = function () end,
			head = {
				key = KEY, label = "Collected", had = "When", title = "Recent critters", none = "The next critter you kill or /love shows here.",
				tip = "By when it was first killed or given a /love.",
				newest = function (n) return J.Newest(panel.Page.data and panel.Page.data.entries or {}, n, function (e) return e.had end) end,
				icon = function (e) return e.family.icon end,
				click = function (e) panel.Page.ShowEntry(e) end,
				tooltip = function (tip, e)
					tip:SetText(e.name, 1, 1, 1)
					tip:AddLine((e.lovedAt == e.had and "Loved" .. B.ByWhom(e.lovedBy, e.had) or "Killed" .. B.ByWhom(e.killedBy, e.had)), 1, 0.82, 0)
					tip:AddLine("Click to show it.", 0.6, 0.8, 1)
				end,
			},
			sort = function (entries)
				local sort = J.CollectionSort(KEY)
				if sort then J.SortByDate(entries, sort, done, function (e) return e.had end, function (a, b) if a.name ~= b.name then return a.name < b.name end return a.id < b.id end) end
			end,
		},
		detail = {
			-- One is always shown, as in the Bestiary.
			default = function (p) return p.entries[1] end,
			panel = function (frame)
				local show = J.CreateShowcase(frame, { pins = { KEY }, mark = SKULL, marks = function (tip, o) return killedMark(tip, o.mark) end, facts = factsHover })
				show.frame:SetAllPoints(frame)
				return { show = show, Show = function (e)
					if not e then show.Set(nil) return end
					show.Set({ id = e.id, name = e.name, icon = e.family.icon, mark = B.Killed(e.state), facts = facts(e), entry = e }, e.id, J.StageLocked(e.era) and not done(e))
				end }
			end,
		},
		scene = {
			mode = function () return "list" end,
			build = function (frame)
				local host = J.CreateInset(frame)
				host:SetAllPoints(frame)
				list = J.CreateList(host, J.OPENING_ROW, function (b)
					J.CreateOpeningRow(b, { mark = SKULL })
					b:SetScript("OnClick", click)
					J.SetTooltip(b, hover)
				end, drawRows)
			end,
			draw = function (_, p)
				-- Another category, search, or order starts at its top.
				local now = p.org.Order() .. "/" .. tostring(p.org.Row()) .. "/" .. p.search:Text()
				if state.now ~= now then
					state.now = now
					list.Top()
				end
				state.lines = lines()
				drawRows()
			end,
		},
	})

	J.On("COLLECTION_PINS", function (key) if key == KEY and panel:IsVisible() then page.Draw() end end)
	J.On("START_OVER", function () state.spread, state.asked, state.now = {}, nil, nil end)

	function panel.Open()
		local zone = wanted
		wanted = nil
		if zone then page.OpenAt("place", "o" .. zone) end
		page.Open()
	end
end

-- From a link, with a zone or without; TofuBounty.lua has opened the page before when it was not on screen.
function B.WantCritters(zone) wanted = zone end
J.On("BOUNTY_TARGET", function (section)
	local panel = J.Bounty.critters
	if section == "C" and panel and panel:IsVisible() then panel.Open() end
end)

Journal.TofuTab(KEY, {
	enabled = true,
	icon = B.SECTIONS.C.icon,
	build = function (panel) B.critters = panel build(panel) end,
	onShow = function (panel) if panel.Open then panel.Open() end end,
})
