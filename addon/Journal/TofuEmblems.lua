-- Tofu Worldview fork: PvE's Badges and Emblems sub-tab: every badge and emblem of the dungeons and raids, where it comes from, how many this character has, and what it buys and from whom. Nothing here is completed, so it has no count. Core's catalog page (CorePage.lua) with core's goods (CoreVendorGoods.lua); where a currency comes from is asked of src/JournalTofuEmblems.cpp (EMB).
--
-- Entries: the goods, and with from = "I" or "Q" the instances and quests that give a currency, which stand in a row of their own under it.

local J = Journal
local KEY = "emblems"

-- stage: from which one there is any. about: what the panel says while nothing is picked; what each instance and quest gives, and until when, comes from the server.
local USURI = "Usuri Brightcoin in Dalaran trades a newer emblem for the one before it, one for one."
local CURRENCIES = {
	{ item = 29434, name = "Badge of Justice", expansion = 2, stage = 8, about = "The heroic dungeons and the raids of The Burning Crusade give it, and so do their daily quests." },
	{ item = 40752, name = "Emblem of Heroism", expansion = 3, stage = 13, about = "The first emblem of Northrend. Heroic dungeons stop giving it when Ulduar opens. " .. USURI },
	{ item = 40753, name = "Emblem of Valor", expansion = 3, stage = 13, about = "Northrend's first raids give it, and heroic dungeons while Ulduar is the newest raid. " .. USURI },
	{ item = 45624, name = "Emblem of Conquest", expansion = 3, stage = 14, about = "Ulduar gives it, and heroic dungeons and older raids while Trial of the Crusader is the newest raid. " .. USURI },
	{ item = 47241, name = "Emblem of Triumph", expansion = 3, stage = 15, about = "Trial of the Crusader gives it, and once Icecrown Citadel is open every heroic dungeon and older raid of Northrend. " .. USURI },
	{ item = 49426, name = "Emblem of Frost", expansion = 3, stage = 16, about = "Icecrown Citadel and The Ruby Sanctum give it, and so do the weekly raid quest and the first random heroic dungeon of the day." },
	{ item = 44990, name = "Champion's Seal", expansion = 3, stage = 15, about = "The daily quests of the Argent Tournament in Icecrown give it." },
}
local byItem, ids = {}, {}
for i, c in ipairs(CURRENCIES) do
	c.order = i
	byItem[c.item] = c
	table.insert(ids, c.item)
end
local FROM = { id = "from", order = 0, name = "Where it comes from", icon = "Interface\\Icons\\INV_Misc_Map_01" }
local REPEATS = { D = "Daily quest", W = "Weekly quest", M = "Monthly quest", R = "Repeatable quest", N = "Quest" }

local function never() return false end
J.UseFilter(KEY, { J.GoodFilters(), J.Filters.Locked(never) })
J.RegisterViews(KEY, { E = true, A = true, H = true, C = true })

local function saved()
	JournalCharDB.tofuEmblems = JournalCharDB.tofuEmblems or {}
	return JournalCharDB.tofuEmblems
end

local function held(c) return GetItemCount(c.item) or 0 end

-----------------------------------------
-- the data: asked once, and again when the character's stage has changed

local known

-- since(item): the stage from which there is any of a currency.
local function parseSources(result, since)
	local out = {}
	for _, r in ipairs(result.rows) do
		local item = tonumber(r[2])
		local function n(i) return tonumber(r[i]) or 0 end
		if item and r[1] == "I" then
			local label = J.NonEmpty(J.Unescape(tostring(r[10])))
			local ends = n(9) < 255 and n(9) or 0
			-- Gone by the character's stage: another row says what the bosses give now.
			if J.LeaveState(ends) ~= "gone" then
				table.insert(out, { from = "I", asked = item, id = table.concat({ item, "I", n(3), n(4), n(8), tostring(label) }, "/"), instance = n(3), variant = n(4) ~= 255 and n(4) or nil, bosses = n(5), fewest = n(6), most = n(7), era = math.max(since(item), n(8)), ends = ends, label = label, name = J.Unescape(tostring(r[11])) })
			end
		elseif item and r[1] == "Q" then
			table.insert(out, J.QuestWho({ from = "Q", asked = item, id = item .. "/Q/" .. n(3), quest = n(3), most = n(4), fewest = n(4), repeats = tostring(r[5]), era = math.max(since(item), n(6)), name = J.Unescape(tostring(r[7])) }, r, 8))
		end
	end
	return out
end

-- Where currencies come from, for Currencies too: done(list) or done(nil).
function J.LoadCurrencySources(items, since, done)
	J.Request("EMB", { table.concat(items, ".") }, function (result) done(result and parseSources(result, since) or nil) end)
end

local function load(_, done)
	local list, waiting, failed = {}, 2, false
	local function add(part)
		waiting = waiting - 1
		if part then for _, e in ipairs(part) do table.insert(list, e) end else failed = true end
		if waiting > 0 then return end
		if failed then done(nil) return end
		known = { list = list, stage = J.state }
		done(known)
	end
	J.LoadGoods("T", ids, function (goods)
		for _, g in ipairs(goods or {}) do g.era = math.max(g.era, J.Has(J.HELLO_PROGRESSION) and byItem[g.asked].stage or 0) end
		add(goods)
	end)
	J.LoadCurrencySources(ids, function (item) return byItem[item] and byItem[item].stage or 0 end, add)
end
J.On("CACHE_RESET", function () known = nil end)

-----------------------------------------
-- drawing

local function currencyNode(e)
	local c = byItem[e.asked]
	return { id = "c" .. c.item, order = c.order, name = c.name, icon = J.ItemIcon(c.item), note = J.Number(held(c)), tip = "This character has " .. J.Number(held(c)) .. "." }
end
local function slotNode(e) return e.from and FROM or J.GoodSlot(e) end
local function under(top, node) return J.Derive(node, { id = top.id .. "/" .. node.id }) end

local function amountText(e)
	return e.fewest == e.most and J.Number(e.most) or J.Number(e.fewest) .. " to " .. J.Number(e.most)
end

J.CurrencyAmount = amountText
function J.CurrencyRepeat(e) return REPEATS[e.repeats] or REPEATS.N end
function J.OpenCurrencySource(e)
	if e.from == "I" then J.OpenInstance(e.instance, e.variant and { variant = e.variant } or nil) else Journal.OpenQuest(e.quest) end
end

-- The name of a source: a quest as everywhere (J.QuestText), bare in a row that has the ! as its icon and plain where the row is gray.
function J.CurrencySourceName(e, size, bare)
	if e.from == "I" then return e.name end
	return J.QuestText({ name = e.name, team = e.team, races = e.races, classes = e.classes, repeats = e.repeats ~= "N", bare = bare, plain = J.StageLocked(e.era) }, size)
end

local function drawRow(b, e)
	if not e.from then J.DrawGoodRow(b, e) return end
	local desc
	if e.from == "I" then
		desc = (e.label and e.label .. ", " or "") .. e.bosses .. (e.bosses == 1 and " boss" or " bosses")
	else
		desc = J.CurrencyRepeat(e)
	end
	if J.StageLocked(e.era) then desc = desc .. "  " .. J.StageTag(e.era) elseif J.LeaveTag(e.ends, false) then desc = desc .. "  " .. J.LeaveTag(e.ends, false) end
	b:Fill({ icon = e.from == "I" and "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01" or J.QuestIcon(e.repeats ~= "N"), name = J.CurrencySourceName(e, 14, true), color = { 1, 0.82, 0 }, figure = amountText(e) .. " |T" .. J.ItemIcon(e.asked) .. ":13:13:0:-1|t", locked = J.StageLocked(e.era), desc = desc })
end

local function buildDetail(d, page) J.BuildGoodDetail(d, KEY, function () page.DrawDetail() end) end

local function drawSource(d, e)
	local c = byItem[e.asked]
	d.NoModel()
	d.Line(J.CurrencySourceName(e, 16), 1, 0.82, 0, "GameFontNormalLarge")
	if e.from == "I" then
		if e.label then d.Line(e.label, 0.8, 0.8, 0.8) end
		d.Line(amountText(e) .. " " .. c.name .. " from " .. (e.bosses == 1 and "its boss" or e.bosses .. " bosses") .. ", one kill of each.")
	else
		d.Line(J.CurrencyRepeat(e), 0.8, 0.8, 0.8)
		d.Line("Gives " .. amountText(e) .. " " .. c.name .. ".")
	end
	if J.StageLocked(e.era) then d.Line(J.LockLine(e.era), unpack(J.LOCK_LINE_COLOR)) end
	if J.LeaveTag(e.ends, false) then d.Line(J.LeaveNote(e.ends), unpack(J.PROGRESSION_COLOR)) end
	d.Line("You have " .. J.Number(held(c)) .. " " .. c.name .. ".", 0.8, 0.8, 0.8)
	if not d.Fold("from", "Where to get it") then return end
	local more = { text = J.CurrencySourceName(e, 12, true), figure = amountText(e), locked = J.StageLocked(e.era), click = function () J.OpenCurrencySource(e) end }
	d.Row(e.from == "I" and J.InstanceRow(e.instance, e.name, nil, more) or J.QuestRow(e.quest, e.name, J.Derive({ icon = J.QuestIcon(e.repeats ~= "N") }, more)))
end

local function sort(list)
	table.sort(list, function (a, b)
		if a.asked ~= b.asked then return byItem[a.asked].order < byItem[b.asked].order end
		if a.from ~= b.from then return (a.from or "Z") < (b.from or "Z") end
		if a.from then
			if a.era ~= b.era then return a.era < b.era end
			if a.name ~= b.name then return a.name < b.name end
			return a.id < b.id
		end
		if a.itemLevel ~= b.itemLevel then return a.itemLevel > b.itemLevel end
		if a.name ~= b.name then return a.name < b.name end
		return a.id < b.id
	end)
end

local target -- the row J.OpenBadge asked for, until the page is shown
local function build(panel)
	J.CreateCatalogPage(panel, {
		key = KEY, saved = saved, loading = "Loading the vendors...", itemInfo = true,
		data = {
			peek = function () return known end,
			load = load,
			outdated = function () return known.stage ~= J.state end,
			items = function (data) return data.list end,
			report = function () end,
		},
		organize = {
			orders = {
				{ key = "currency", name = "By currency", tip = "Each badge and emblem by its expansion, and under it where it comes from and what it buys.", path = function (e)
					local top = currencyNode(e)
					return { J.EXPANSIONS[byItem[e.asked].expansion], top, under(top, slotNode(e)) }
				end },
				{ key = "slot", name = "By slot", tip = "Where the goods are worn, and under it what they cost.", path = function (e)
					local top = slotNode(e)
					return { top, under(top, currencyNode(e)) }
				end },
			},
			keep = function (e, view) return J.InView(e, view or J.ViewFor(KEY)) end,
			count = function () return 0, 0 end,
		},
		search = { least = 2, delay = 0.2, match = function (e, words) return e.name:lower():find(words, 1, true) ~= nil end },
		list = { width = 400, draw = drawRow, sort = sort, make = function (b)
			b:SetScript("OnEnter", function (self) if self.entry and self.entry.item then J.ShowItemTooltip(self, self.entry.item) end end)
			b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		end },
		detail = {
			model = 190, kind = "item", build = buildDetail,
			draw = function (d, e) if e.from then drawSource(d, e) else J.DrawGood(d, e) end end,
			intro = function (e)
				local c = byItem[e.asked]
				return c.name, "You have " .. J.Number(held(c)) .. ".\n\n" .. c.about
			end,
		},
	})
	local function open()
		if not target or not panel:IsVisible() then return end
		local id = target
		target = nil
		panel.Page.OpenAt("currency", id)
	end
	panel.OpenTarget = open
	J.On("BADGE_TARGET", open)
	J.OnPurse(function () if panel:IsVisible() and panel.Page.data then panel.Page.Draw() end end)
end

-- Opens the page on a badge or emblem.
function J.OpenBadge(item)
	target = byItem[item] and "c" .. item
	J.RememberPlace(KEY)
	J.OpenSection(KEY)
	J.Fire("BADGE_TARGET")
end

Journal.TofuTab(KEY, {
	enabled = true,
	icon = "Interface\\Icons\\Spell_Holy_ChampionsBond",
	build = build,
	onShow = function (panel)
		if not panel.Page then return end
		panel.Page.Open()
		panel.OpenTarget()
	end,
})
