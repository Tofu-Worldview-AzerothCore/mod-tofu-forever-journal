-- Tofu Worldview fork: the Titles sub-tab of Accomplishments (claude/cj/achievements.md): every title the server has, who on the account has it, and where it comes from. Shared parts: TofuAccomplish.lua. Server prefix TTL (src/JournalTofuAchievements.cpp).
--
-- Top: the title in use with the count, and the Recently earned card. Below, core's catalog page (CorePage.lua) without a detail panel: the sidebar with All titles, the categories or the expansions (Organize), and one table. Its headings are the sidebar's rows under the one picked; a column sorts everything listed and takes them away until another click in the sidebar. The box in Equipped puts a title on or takes it off; a click on a row opens where the title comes from. The star makes a title a favorite (J.TogglePin, kind "titles"), for the whole account: Favorites is the sidebar's first row, and Equipment's Titles view lists them (Chris, 2026-12-31).
--
-- What Equipment's view (TofuTitleView.lua) shares is J.Titles: Data() the last answer, Load(done), Icon(t), Tooltip(t, tip), SourceRow(t) (the link of a side panel), Worn() (the title in use, by its bit), and CreateWearBox(row) with row.DrawWorn(t), the box and the green of the one in use. Event TITLE_WORN: what is in use may have changed.

local J = Journal
local A = J.Accomplish

local KEY = "titles"
local ICONS = "Interface\\Icons\\"
local TITLE_END = 466 -- where the title's column ends

-- The categories in the sidebar's order. A leaf's id is the server's group (GroupOf in src/JournalTofuAchievements.cpp).
local GROUPS = {
	{ id = "D", name = "Dungeons & Raids", icon = ICONS .. "Achievement_Boss_LichKing" },
	{ id = "P", name = "Player vs. Player", icon = ICONS .. "Achievement_BG_winWSG", children = {
		{ id = "PH", name = "Honor Ranks", icon = ICONS .. "INV_BannerPVP_02", tip = "From lifetime honorable kills." },
		{ id = "PB", name = "Battlegrounds and Combat", icon = ICONS .. "Achievement_BG_winAB" },
	} },
	{ id = "F", name = "Realm Firsts", icon = ICONS .. "INV_Crown_02", tip = A.REALM_FIRST_NOTE, children = {
		{ id = "F2", name = "Classes", icon = ICONS .. "INV_Chest_Plate16", tip = "Level 80 with each class." },
		{ id = "F3", name = "Races", icon = ICONS .. "Achievement_Character_Human_Male", tip = "Level 80 with each race." },
		{ id = "F4", name = "Professions", icon = ICONS .. "Trade_BlackSmithing" },
		{ id = "F5", name = "Raids and Reputation", icon = ICONS .. "INV_Trinket_Naxxramas04" },
	} },
	{ id = "W", name = "World Events", icon = ICONS .. "Achievement_WorldEvent_Lunar", children = {
		{ id = "WH", name = "Holidays", icon = ICONS .. "INV_Holiday_Christmas_Present_01" },
		{ id = "WA", name = "Argent Tournament", icon = ICONS .. "INV_Spear_05" },
	} },
	{ id = "R", name = "Reputation", icon = ICONS .. "Achievement_Reputation_01" },
	{ id = "Q", name = "Quests and Exploration", icon = ICONS .. "INV_Misc_Map02" },
	{ id = "T", name = "Professions", icon = ICONS .. "Trade_Fishing" },
	{ id = "C", name = "Challenge Runs", icon = ICONS .. "INV_Misc_Bone_HumanSkull_01" },
	{ id = "X", name = "Unobtainable", icon = ICONS .. "INV_Misc_Bone_Skull_02", tip = "Arena season titles are given only when an arena season ends, and this server doesn't end seasons. Nothing in the game gives the others." },
}
local LEAVES, PATHS = {}, {} -- a leaf by its id, and the rows of the sidebar on the way to it
for i, g in ipairs(GROUPS) do
	g.order = i
	for k, leaf in ipairs(g.children or { g }) do
		if leaf ~= g then leaf.order = k end
		LEAVES[leaf.id], PATHS[leaf.id] = leaf, leaf == g and { g } or { g, leaf }
	end
end
-- For a server older than this addon, which sends no group.
local GROUP_OF_KIND = { H = "PH", A = "Q", Q = "Q" }

local function mask(v)
	v = tonumber(v) or 0
	return v > 0 and v or nil
end

local function loadTitles(done)
	A.LoadNotes(function () end)
	J.Account.Roster(function ()
		J.Request("TTL", nil, function (result)
			if not result then done(nil) return end
			local out = { list = {}, kills = tonumber(result.meta[2]) or 0 }
			for _, r in ipairs(result.rows) do
				local faction, kind = tostring(r[7] or "-"), tostring(r[4] or "-")
				local t = {
					id = tonumber(r[1]) or 0, bit = tonumber(r[2]) or 0, kind = kind, source = tonumber(r[5]) or 0, need = tonumber(r[6]) or 0,
					faction = faction ~= "-" and faction or nil, name = J.Unescape(tostring(r[8] or "-")), sourceName = J.Unescape(tostring(r[9] or "-")), era = tonumber(r[10]) or 0,
					group = LEAVES[tostring(r[13])] and tostring(r[13]) or GROUP_OF_KIND[kind] or "X", classMask = mask(r[14]), raceMask = mask(r[15]),
				}
				t.points, t.parts = tonumber(r[20]), tonumber(r[21]) or 0 -- of its achievement and all that it takes; none on an older server
				if t.parts == 0 then t.points = nil end
				t.gone = tonumber(r[22]) or 0 -- the stage from which its achievement can't be earned any more
				t.scope = A.ScopeOf(tonumber(r[19]) == 1, t.faction) -- a title of PvP, as its achievement
				if t.name == "" then t.name = GetTitleName and GetTitleName(t.bit) or ("Title " .. t.id) end
				-- "%s the Diplomat" reads "<name> the Diplomat"; the list sorts by the title itself.
				t.text = t.name:gsub("%%s", UnitName("player"))
				t.short = t.name:gsub("%%s", ""):gsub("^[%s,]+", ""):gsub("[%s,]+$", "")
				t.sort = t.short:lower()
				J.Account.Fill(t, A.Earners(r[11], r[16], r[12], r[17]))
				if tonumber(r[3]) == 1 then
					t.doneHere = true
					t.mine = { date = tonumber(r[18]) or 0, name = UnitName("player") }
					t.first = t.first or t.mine
				end
				table.insert(out.list, t)
			end
			table.sort(out.list, function (a, b) return a.sort < b.sort end)
			done(out)
		end)
	end)
end

local data -- the last answer

local function gone(t) return t.group == "X" end

-- The obtainable ones, and their label.
local function counted()
	local out = {}
	for _, t in ipairs(data.list) do if not gone(t) then table.insert(out, t) end end
	return out
end
local function report() A.ReportList(KEY, counted(), J.ViewFor(KEY), "Obtainable titles held.") end

J.UseFilter(KEY, { J.Filters.ByWhom(), J.Filters.Locked(J.DoneIn), J.Filters.Unobtainable(J.DoneIn, gone) })

J.ProvideProgress(KEY, function (fresh)
	if data and not fresh then report() return end
	loadTitles(function (d)
		if d then data = d end
		if data then report() end
	end)
end)

-- Who of a view had it first.
local function firstIn(t, view)
	if view == "C" then return t.doneHere and t.mine or nil end
	if view == "A" or view == "H" then return t.by and t.by[view] or nil end
	return t.first
end

local function firstText(t, view)
	local first = firstIn(t, view)
	if not first then return nil end
	local when = J.FormatDate(first.date)
	return (first.name or "?") .. (when and (" " .. when) or "")
end

-- The character whose name a row shows: the first of the view, on the account view of a title that each faction earns by itself the first of either.
local function shownFirst(t, view)
	local first
	for _, side in ipairs(A.EarnedViews(t, view)) do
		local f = firstIn(t, side)
		if f and (not first or (f.date or 0) > 0 and ((first.date or 0) == 0 or f.date < first.date)) then first = f end
	end
	return first
end

-----------------------------------------
-- where a title comes from

local function sourceText(t)
	if t.kind == "A" then return t.sourceName ~= "" and t.sourceName or A.Info(t.source).name end
	if t.kind == "Q" then return J.QuestText({ name = t.sourceName ~= "" and t.sourceName or "#" .. t.source, team = t.faction }) end
	if t.kind == "H" then return J.Number(t.need) .. " lifetime honorable kills" end
	if t.kind == "X" then return "Given at the end of an arena season" end
	return "Nothing in the game gives it"
end

local function fromAchievement(t) return (t.kind == "A" or t.kind == "H") and t.source > 0 end

local function iconOf(t)
	if fromAchievement(t) then
		local inf = A.Info(t.source)
		if not inf.missing then return inf.icon end
	end
	return LEAVES[t.group].icon
end

-- Opens it; false when there is nothing to open.
local function openSource(t)
	if fromAchievement(t) then Journal.OpenAchievement(t.source) return true end
	if t.kind == "Q" and Journal.OpenQuest then Journal.OpenQuest(t.source) return true end
	return false
end

local function tooltip(t, tip)
	tip:AddLine(t.text, 1, 0.82, 0)
	tip:AddLine(sourceText(t), 1, 1, 1, true)
	local about = fromAchievement(t) and A.Info(t.source).description or ""
	if about ~= "" then tip:AddLine(about, 1, 1, 1, true) end
	if t.points and t.parts > 1 then tip:AddLine(J.Number(t.points) .. " achievement points over the " .. J.Number(t.parts) .. " achievements it takes", 1, 0.82, 0, true) end
	J.AddAccountLines(tip, t)
	if t.kind == "H" and not t.doneHere and t.faction == J.OwnFaction() and data.kills > 0 then tip:AddLine("This character: " .. J.Count(math.min(data.kills, t.need), t.need), 1, 1, 1) end
	if t.first and not t.doneHere then tip:AddLine("This character does not have it.", 0.7, 0.7, 0.7) end
	if J.OtherFaction(t) then tip:AddLine("Only " .. (t.faction == "H" and "Horde" or "Alliance") .. " characters can have it.", 0.7, 0.7, 0.7) end
	if t.group:sub(1, 1) == "F" then tip:AddLine(A.REALM_FIRST_NOTE, 0.7, 0.7, 0.7, true) end
	local leaves = t.kind == "A" and A.GoneNote({ id = t.source, gone = t.gone })
	if leaves then tip:AddLine(leaves, A.PROGRESSION_COLOR[1], A.PROGRESSION_COLOR[2], A.PROGRESSION_COLOR[3], true) end
	for _, text in ipairs(t.kind == "A" and A.SpecialNotes(t.source) or {}) do tip:AddLine(text, 0.7, 0.7, 0.7, true) end
	if t.kind == "H" then tip:AddLine("Every honorable kill counts, bots included. Ranks are kept for life.", 0.7, 0.7, 0.7, true) end
	if fromAchievement(t) or t.kind == "Q" then tip:AddLine("Click to open the " .. (t.kind == "Q" and "quest" or "achievement") .. ".", 0.6, 0.6, 0.6) end
end

-----------------------------------------
-- the title in use, and what Equipment's view shares

-- The client learns of a change from the server a moment after the click, so the click's own choice shows until then.
local asked, askedUntil
local function worn()
	local current = GetCurrentTitle and GetCurrentTitle() or -1
	if asked and (current == asked or GetTime() > askedUntil) then asked = nil end
	return asked or current
end
local function wear(bit_)
	if not SetCurrentTitle then return end
	PlaySound("igMainMenuOptionCheckBoxOn")
	SetCurrentTitle(bit_)
	asked, askedUntil = bit_, GetTime() + 3
	J.Fire("TITLE_WORN")
	J.After(3.2, function () J.Fire("TITLE_WORN") end)
end
local listener = CreateFrame("Frame")
listener:RegisterEvent("UNIT_NAME_UPDATE") -- a title put on or taken off, here or in the character window
listener:SetScript("OnEvent", function (_, _, unit) if unit == "player" then J.Fire("TITLE_WORN") end end)

local T = { Icon = iconOf, Tooltip = tooltip, Worn = worn }
J.Titles = T
function T.Data() return data end
function T.Load(done)
	loadTitles(function (d)
		if d then data = d end
		done(d)
	end)
end
function T.SourceRow(t)
	-- The client lacks the other faction's achievements; the server sent the name of those.
	if fromAchievement(t) and not A.Info(t.source).missing then return J.AchievementRow(t.source) end
	if t.kind == "Q" then return J.QuestRow(t.source, sourceText(t), { icon = iconOf(t) }) end
	return { icon = iconOf(t), text = sourceText(t) }
end
-- row.entry is the title; the caller places the box.
function T.CreateWearBox(row)
	row.worn = row:CreateTexture(nil, "BACKGROUND")
	row.worn:SetAllPoints(row)
	row.worn:SetTexture("Interface\\Buttons\\WHITE8X8")
	row.worn:SetVertexColor(0.1, 0.5, 0.1, 0.5)
	local box = J.CreateCheck(row)
	row.wear = box
	box:SetScript("OnClick", function ()
		local t = row.entry
		if t then wear(worn() == t.bit and -1 or t.bit) end
	end)
	J.SetTooltip(box, function (tip) tip:AddLine(row.entry and worn() == row.entry.bit and "Click to take this title off." or "Click to wear this title.") end)
	function row.DrawWorn(t)
		local on = worn() == t.bit
		J.SetShown(row.worn, on)
		J.SetShown(box, t.doneHere == true)
		box:SetChecked(on)
	end
	return box
end

-- Only a title that somebody on the account has can become a favorite; one that is one can always be taken out.
local function favorite(t) return J.IsPinned(KEY, t.id) end
local function canFavorite(t) return t.first ~= nil or t.doneHere == true end

-----------------------------------------
-- the page

local function saved()
	JournalCharDB.tofuTitles = JournalCharDB.tofuTitles or {}
	return JournalCharDB.tofuTitles
end

local function build(panel)
	local page
	local function view() return J.ViewFor(KEY) end

	local function redraw() if page and page.data and panel:IsVisible() then page.Draw() end end
	J.On("TITLE_WORN", redraw)
	J.On("COLLECTION_PINS", function (kind) if kind == KEY then redraw() end end)

	local orders = {
		{ key = "category", name = "By category", tip = "What each title is given for.", path = function (t) return PATHS[t.group] end },
		J.OrderBy(J.Derive(J.FACETS.expansion, { of = function (_, t) return gone(t) and J.Derive(LEAVES.X, { order = 9 }) or J.FACETS.expansion:of(t) end }), function () return {} end),
	}
	local function pathOf(t)
		for _, o in ipairs(orders) do if o.key == page.org.Order() then return o.path(t) or {} end end
		return {}
	end

	local closed = {} -- the headings the player closed
	J.On("START_OVER", function () closed = {} end)
	-- The rows of the sidebar right under the one picked, each with its titles.
	local function headings(entries)
		if page.Searching() then return nil end
		local row, list, byId = page.org.Row(), {}, {}
		for _, t in ipairs(entries) do
			local path = pathOf(t)
			local node = row == "all" and path[1] or path[1] and path[1].id == row and path[2]
			if not node then return nil end
			local h = byId[node.id]
			if not h then
				h = { key = node.id, name = node.name, order = node.order or 0, open = not closed[node.id], entries = {} }
				h.click = function ()
					closed[h.key] = not closed[h.key] or nil
					page.DrawList()
				end
				byId[node.id] = h
				table.insert(list, h)
			end
			table.insert(h.entries, t)
		end
		table.sort(list, function (a, b) return a.order < b.order end)
		-- What is counted is what there is, whatever the Filter leaves of it.
		for _, h in ipairs(list) do
			local all = {}
			for _, t in ipairs(page.all) do
				local path = pathOf(t)
				local node = path[row == "all" and 1 or 2]
				if node and node.id == h.key then table.insert(all, t) end
			end
			h.figure = A.CountText(all, view())
		end
		return list
	end

	local columns = {
		{ key = "title", name = "Title", left = 36, width = 120, value = function (t) return t.sort end },
		{ key = "first", name = "First by", title = "First earned by", tip = "Who of the characters shown has had it longest.", left = 540, width = 130, value = function (t) local f = shownFirst(t, view()) return f and f.name end },
		{ key = "date", name = "Date", tip = "When its achievement was earned.", first = "down", left = 680, width = 66, value = function (t) local f = shownFirst(t, view()) return f and (f.date or 0) > 0 and f.date or nil end },
		{ key = "points", name = "Points", title = "Achievement points", tip = "The points of its achievement and of every achievement it takes to get there, each counted once. Feats of Strength give none.", first = "down", left = 758, width = 50, value = function (t) return t.points end },
		{ key = "worn", name = "Equipped", tip = "Tick a title to wear it, and untick it to wear none.", first = "down", left = 822, width = 70, center = true, value = function (t) return worn() == t.bit and 2 or t.doneHere and 1 or nil end },
		{ key = "favorite", name = "Favorite", tip = "A star keeps a title in Favorites, here and on Character, Equipment, for all your characters.", first = "down", left = 470, width = 62, center = true, value = function (t) return favorite(t) and 1 or nil end },
	}

	local function makeRow(b)
		-- Core's row, held inside the title's column.
		b.figure:ClearAllPoints()
		b.figure:SetPoint("TOPRIGHT", b, "TOPLEFT", TITLE_END, -4)
		b.marks:ClearAllPoints()
		b.marks:SetPoint("BOTTOMRIGHT", b, "BOTTOMLEFT", TITLE_END, 2)
		b.cells = {}
		for i = 2, 4 do
			local c = columns[i]
			local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			fs:SetPoint("LEFT", b, "LEFT", c.left, 0)
			fs:SetSize(c.width - (c.key == "points" and 12 or 0), 12)
			fs:SetJustifyH(c.key == "points" and "RIGHT" or "LEFT")
			b.cells[c.key] = fs
		end
		T.CreateWearBox(b):SetPoint("CENTER", b, "LEFT", columns[5].left + columns[5].width / 2, 0)
		b.star = J.CreateFavoriteStar(b)
		b.star:SetPoint("CENTER", b, "LEFT", columns[6].left + columns[6].width / 2, 0)
		b.star:SetScript("OnClick", function ()
			if not b.entry then return end
			PlaySound("igMainMenuOptionCheckBoxOn")
			J.TogglePin(KEY, b.entry.id)
		end)
		J.SetTooltip(b.star, function (tip)
			local on = b.entry and favorite(b.entry)
			tip:AddLine(on and "Unfavorite" or "Favorite")
			tip:AddLine(on and "Takes it out of Favorites, here and on Character, Equipment, for all your characters." or "Keeps it in Favorites, the first category of this page, for all your characters. It also appears on Character, Equipment, under Titles, on every character that has it.", 1, 1, 1, true)
		end)
		J.SetTooltip(b, function (tip, self) if self.entry then tooltip(self.entry, tip) end end)
		-- A heading has nothing of a title's.
		local heading = b.Heading
		function b:Heading(h)
			heading(self, h)
			self.worn:Hide()
			self.wear:Hide()
			self.star:Hide()
			for _, fs in pairs(self.cells) do fs:SetText("") end
		end
	end

	local function drawRow(b, t)
		local first = shownFirst(t, view())
		local shade = not first and 0.55
		b:Fill({ icon = iconOf(t), name = t.text, color = shade and { shade, shade, shade }, desc = sourceText(t), marks = t, locked = not first and J.StageLocked(t.era) })
		b.check:SetDesaturated(not first)
		b.cells.first:SetText(first and (first.name or "?") or "-")
		b.cells.date:SetText(first and J.FormatDate(first.date) or "-")
		b.cells.points:SetText(t.points and J.Number(t.points) or "-")
		for _, fs in pairs(b.cells) do fs:SetTextColor(shade or 1, shade or 1, shade or 1) end
		b.DrawWorn(t)
		J.SetShown(b.star, favorite(t) or canFavorite(t))
		b.star:SetOn(favorite(t))
	end

	-----------------------------------------
	-- the title in use, and the Recently earned card

	local useText, countText, countBar, recent
	local function buildTop(strip, made)
		page = made -- its first draw comes before J.CreateCatalogPage returns
		local use = J.CreateInset(strip)
		use:SetPoint("TOPLEFT", strip, "TOPLEFT", 0, 0)
		use:SetSize(256, A.SUMMARY)
		local useHead = use:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		useHead:SetPoint("TOPLEFT", use, "TOPLEFT", 10, -9)
		useHead:SetText("Current title")
		useText = use:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		useText:SetPoint("TOPLEFT", useHead, "BOTTOMLEFT", 0, -4)
		useText:SetPoint("RIGHT", use, "RIGHT", -10, 0)
		useText:SetHeight(14)
		useText:SetJustifyH("LEFT")
		countText = use:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		countText:SetPoint("BOTTOMLEFT", use, "BOTTOMLEFT", 10, 23)
		countBar = A.CreateCountBar(use)
		countBar:SetPoint("BOTTOMLEFT", use, "BOTTOMLEFT", 10, 10)
		countBar:SetPoint("RIGHT", use, "RIGHT", -12, 0)
		recent = A.CreateRecent(strip)
		recent:SetPoint("TOPLEFT", use, "TOPRIGHT", 6, 0)
		recent:SetPoint("RIGHT", strip, "RIGHT", 0, 0)
	end

	local function drawTop()
		local v, current, text = view(), worn(), nil
		for _, t in ipairs(data.list) do if t.bit == current then text = t.text end end
		useText:SetText(text or "None")
		local some = counted()
		countText:SetText(A.CountText(some, v) .. " titles earned")
		countBar:Set(some, v)

		-- Newest first; the ones without a date (quest rewards) after the dated ones.
		local held = {}
		for _, t in ipairs(data.list) do for _, side in ipairs(A.EarnedViews(t, v)) do table.insert(held, { t = t, side = side, id = t.id }) end end
		local function when(h) local first = firstIn(h.t, h.side) return first and first.date or 0 end
		table.sort(held, function (a, b)
			local x, y = when(a), when(b)
			if x ~= y then return x > y end
			if a.id ~= b.id then return a.id > b.id end
			return a.side > b.side
		end)
		local latest = {}
		for i = 1, math.min(5, #held) do
			local t, side = held[i].t, held[i].side
			table.insert(latest, { name = t.short, icon = iconOf(t), who = firstText(t, side), tip = function (tip) tooltip(t, tip) end, click = function () J.Step(page.ShowEntry, t) end })
		end
		recent:Set(latest)
	end

	-----------------------------------------

	-- A link to one title (Journal.OpenTitle), kept until the list is loaded. A view that would hide it gives way, and so does the Filter (page.ShowEntry).
	local wanted
	local function reveal()
		if not wanted or not data or not page or not page.data then return end
		local t
		for _, x in ipairs(data.list) do if x.id == wanted then t = x end end
		wanted = nil
		if not t then return end
		if select(2, J.CountIn(t, view())) == 0 then J.SetMasterView("E") end
		page.ShowEntry(t)
	end

	J.CreateCatalogPage(panel, {
		key = KEY, saved = saved, loading = "Loading titles...",
		top = { height = A.SUMMARY + 6, build = buildTop, draw = drawTop },
		data = {
			peek = function () return data end,
			load = function (_, done)
				T.Load(function (d)
					done(d)
					reveal()
				end)
			end,
			outdated = function () return true end,
			items = function (d) return d.list end,
			report = report,
		},
		organize = {
			orders = orders, tops = true,
			pinned = J.Derive(J.FAVORITES, { tip = "Your favorites, on any character. Each is in its own category too, and those a character has are on Character, Equipment, under Titles.", is = favorite }),
			all = { name = "All titles", icon = ICONS .. "INV_Scroll_11", tip = "Every title there is, under a heading for each part of this list." },
			keep = function (t, v) return select(2, J.CountIn(t, v or view())) > 0 end,
			count = function (t)
				if gone(t) then return 0, 0 end
				return J.CountIn(t, view())
			end,
		},
		-- The hover of a row counts by faction too.
		mark = function (tree)
			local lists = { all = {}, pinned = {} }
			for _, t in ipairs(data.list) do
				if not gone(t) then
					table.insert(lists.all, t)
					if favorite(t) then table.insert(lists.pinned, t) end
					for _, node in ipairs(pathOf(t)) do
						lists[node.id] = lists[node.id] or {}
						table.insert(lists[node.id], t)
					end
				end
			end
			local function add(rows)
				for _, c in ipairs(rows) do
					c.countText = function () return A.CountText(lists[c.id] or {}, view()) end
					add(c.children or {})
				end
			end
			add(tree)
		end,
		search = { match = function (t, words) return (t.text:lower():find(words, 1, true) or t.sourceName:lower():find(words, 1, true)) ~= nil end },
		list = {
			columns = columns, headings = headings, make = makeRow, draw = drawRow, click = openSource,
			before = function (a, b)
				if a.sort ~= b.sort then return a.sort < b.sort end
				return a.id < b.id
			end,
		},
	})
	function panel.Open(id)
		wanted = id
		reveal()
	end

	local events = CreateFrame("Frame", nil, panel)
	events:RegisterEvent("KNOWN_TITLES_UPDATE")
	events:SetScript("OnEvent", function ()
		if panel:IsVisible() then J.Debounce("tofu-titles-update", 1.0, function () if panel:IsVisible() then page.Refresh() end end) end
	end)
end

local titlesPanel = Journal.TofuTab(KEY, {
	enabled = true,
	icon = "Interface\\Icons\\INV_Scroll_11",
	build = build,
	onShow = function (p) if p.Page then p.Page.Open() end end,
})

-- Opens the page on one title, by its id (CharTitles.dbc). Used by the rewards of an achievement.
function Journal.OpenTitle(id)
	if not titlesPanel then return false end
	J.RememberPlace(KEY)
	if not Journal.OpenTab(KEY) then return false end
	titlesPanel.Open(id)
	return true
end
