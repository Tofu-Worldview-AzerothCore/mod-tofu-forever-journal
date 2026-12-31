-- The first tab on the right of an instance's page. Of the instance: how strong its enemies are for a number of players, from when it is open, where it is, your lockout, what it takes to get in, what progression says about it, and how much of it is done. A boss: the fight, by core's boss view (CoreBossView.lua). A rare: the same under the places it can stand at. Generic Drops: what they are.

local J = Journal

local GREY, GREEN, RED = { 0.62, 0.62, 0.62 }, { 0.3, 1, 0.3 }, { 1, 0.35, 0.35 }
local LABEL = 84 -- the width of a fact's name

local pane = CreateFrame("Frame")
local aboutHost, fightHost = CreateFrame("Frame", nil, pane), CreateFrame("Frame", nil, pane)
aboutHost:SetAllPoints(pane)
fightHost:SetAllPoints(pane)
local d = J.CreateDetailPanel(aboutHost)
local fight = J.CreateBossView(fightHost)

-----------------------------------------
-- about: building blocks on the detail panel

local icons = d.Pool(function () return d.content:CreateTexture(nil, "OVERLAY") end)
local buttons = d.Pool(function () return J.CreateButton(d.content, "", 120, 22) end)

-- Buttons beside each other, on as many rows as they need: { { label, onClick }, ... }.
local function buttonRow(list, indent)
	local x = indent or 0
	for _, a in ipairs(list) do
		local b = buttons:Get()
		b:SetText(a[1])
		b:SetWidth(math.max(90, b:GetFontString():GetStringWidth() + 24))
		if x > (indent or 0) and x + b:GetWidth() > d.width then
			x = indent or 0
			d.Gap(24)
		end
		d.Put(b, x, 0)
		b:SetScript("OnClick", a[2])
		x = x + b:GetWidth() + 6
	end
	d.Gap(28)
end

local function heading(text)
	d.Gap(2)
	d.Heading(text)
end

-- A line with a ready-check tick or cross in front. Met reads grey, missing red; a shortcut not taken yet (optional) white.
local function check(ok, str, optional)
	local icon = icons:Get()
	icon:SetTexture(ok and "Interface\\RaidFrame\\ReadyCheck-Ready" or optional and "Interface\\RaidFrame\\ReadyCheck-Waiting" or "Interface\\RaidFrame\\ReadyCheck-NotReady")
	icon:SetSize(14, 14)
	d.Put(icon, 2, 0)
	d.Line(str, unpack(ok and { GREY[1], GREY[2], GREY[3], nil, 20 } or optional and { 1, 1, 1, nil, 20 } or { RED[1], RED[2], RED[3], nil, 20 }))
end

-- One line of "To enter": what it is, then where to get it and buttons that take you there.
-- What a requirement of J.LoadStatus asks for, in words.
function J.RequirementText(r)
	local what
	if r.kind == "L" then what = "Level " .. r.id
	elseif r.kind == "I" then what = "Carry " .. (GetItemInfo(r.id) or r.name)
	elseif r.kind == "Q" then what = "Complete " .. J.QuestText({ name = r.name, plain = true })
	elseif r.kind == "A" then what = "Achievement: " .. r.name end
	if what and r.optional then what = "Optional shortcut: " .. what:sub(1, 1):lower() .. what:sub(2) .. (r.note ~= "" and (" - " .. r.note) or "") end
	return what
end

local function requirement(r)
	local what = J.RequirementText(r)
	if not what then return end
	check(r.have, what, r.optional)

	local line
	local actions = {}
	-- The quest itself shows its giver on the map.
	local function questActions(questId, ofThisInstance)
		table.insert(actions, { "Show quest", function ()
			if ofThisInstance then J.Show({ tab = "quests" }) else Journal.OpenQuest(questId) end
		end })
	end
	local function at(where) return where ~= "" and (", " .. where) or "" end
	if r.source == "G" then
		line = "Given by " .. r.sourceName .. at(r.where)
		questActions(r.sourceId, r.inst == 1)
	elseif r.source == "S" then
		line = "Starts from the item " .. r.sourceName .. ", which drops from " .. r.text .. at(r.where)
		questActions(r.sourceId, false)
		if r.inst > 0 and r.boss > 0 then
			table.insert(actions, { "Show boss", function ()
				J.Show({ page = "instance", instance = r.inst, boss = r.boss, tab = "loot" })
			end })
		elseif r.boss > 0 and J.Has(J.HELLO_MAP_PINS) then
			table.insert(actions, { "Show on map", function () J.ShowOnMap("C", r.boss) end })
		end
	elseif r.source == "Q" then
		line = "Reward from " .. J.QuestText({ name = r.sourceName }) .. (r.where ~= "" and (" (" .. r.where .. ")") or "")
		questActions(r.sourceId, r.inst == 1)
	elseif r.source == "D" then
		line = "Drops from " .. r.sourceName .. at(r.where)
		if r.inst > 0 and r.boss > 0 then
			table.insert(actions, { "Show boss", function ()
				J.Show({ page = "instance", instance = r.inst, boss = r.boss, tab = "loot" })
			end })
		elseif J.Has(J.HELLO_MAP_PINS) then
			table.insert(actions, { "Show on map", function () J.ShowOnMap("C", r.sourceId) end })
		end
	elseif r.source == "V" then
		line = "Sold by " .. r.sourceName .. at(r.where) .. (r.text ~= "" and (", needs " .. r.text) or "")
		if J.Has(J.HELLO_MAP_PINS) then
			table.insert(actions, { "Show on map", function () J.ShowOnMap("C", r.sourceId) end })
		end
	elseif r.source == "B" then
		line = "Defeat " .. r.sourceName .. " first"
		table.insert(actions, { "Show boss", function ()
			J.Show({ page = "instance", instance = r.inst, boss = r.boss, tab = "overview" })
		end })
	end
	if r.kind == "A" then
		table.insert(actions, { "Show achievement", function ()
			if not AchievementFrame and AchievementFrame_LoadUI then AchievementFrame_LoadUI() end
			if AchievementFrame and AchievementFrame_SelectAchievement then
				ShowUIPanel(AchievementFrame)
				AchievementFrame_SelectAchievement(r.id)
			end
		end })
	end
	if line then d.Line(line, GREY[1], GREY[2], GREY[3], nil, 20) end
	if #actions > 0 then buttonRow(actions, 16) end
end

-----------------------------------------
-- about: the page

local serial = 0

local function statusOf(ctx) return ctx.status and ctx.status.inst == ctx.inst.id and ctx.status.value or nil end

-- A fact: its name, and what it is; with go, the row lights up under the mouse and a click follows it. tip: a hover.
local facts = d.Pool(function ()
	local b = CreateFrame("Button", nil, d.content)
	b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.name:SetPoint("TOPLEFT", b, "TOPLEFT", 4, -3)
	b.name:SetTextColor(0.73, 0.68, 0.59)
	b.value = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.value:SetPoint("TOPLEFT", b, "TOPLEFT", LABEL, -3)
	b.value:SetJustifyH("LEFT")
	b.glow = J.CreateHighlight(b, 0.4)
	J.SetTooltip(b, function (tip, self) if self.tip then tip:SetText(self.tip, 1, 1, 1, 1, true) end end)
	b:SetScript("OnClick", function (self) if self.go then self.go() end end)
	return b
end)
local function fact(name, value, color, go, tip)
	local b = facts:Get()
	b.go, b.tip = go, tip
	b:SetWidth(d.width)
	b.name:SetText(name)
	b.value:SetWidth(0)
	b.value:SetText(value)
	local room = d.width - LABEL - 4
	b.value:SetWidth(math.min(room, (b.value:GetStringWidth() or room) + 2))
	color = go and { 1, 0.82, 0 } or color or { 1, 1, 1 }
	b.value:SetTextColor(color[1], color[2], color[3])
	J.SetShown(b.glow, go ~= nil)
	b:SetHeight(b.value:GetStringHeight() + 7)
	d.Put(b, 0, b:GetHeight() + 1)
end

local ramp = J.CreateRamp(d.content, 330)
ramp:Hide()
local function scaling(ctx)
	d.Heading("Scaling")
	local scales = ctx.scale and next(ctx.scale.rows) ~= nil
	J.SetShown(ramp, scales)
	if scales then
		ramp:Draw(ctx.scale)
		d.Put(ramp, 0, J.RAMP_HEIGHT)
	else
		d.Line(ctx.scale and J.FullStrengthText(ctx.inst) or J.LoadingText(), 1, 1, 1)
		d.Gap(4)
	end
end

local function lockout(ctx, st)
	local any = false
	for _, v in ipairs(J.VariantsFor(ctx.inst, J.view.tier)) do
		local vs = st and st.variants[v.id]
		if vs and vs.saved and not J.IsLocked(v) then
			local killed, total = 0, 0
			for _, b in ipairs(ctx.bosses or {}) do
				if not b.rare and not b.unsaved and J.BossOnVariant(b, v) then
					total = total + 1
					if J.Killed(st, v, b) then killed = killed + 1 end
				end
			end
			local left = math.max(0, (vs.resetIn or 0) - (GetTime() - (vs.at or GetTime())))
			fact(any and "" or "Lockout", J.ModeLabel(ctx.inst, v) .. ": saved, " .. killed .. "/" .. total .. " defeated" .. (left > 0 and ", resets in " .. J.Duration(left) or ""), { 0.5, 0.75, 1 })
			any = true
		end
	end
	if not any then fact("Lockout", not st and "..." or not ctx.inst.raid and ctx.variant.difficulty == 0 and "None on normal" or "You are not saved") end
end

-- The stage that opens it, and the one that is reached in here.
local function progression(inst, variant)
	if not J.Has(J.HELLO_PROGRESSION) then return end
	local lines = {}
	if (variant.reqState or 0) > 0 then
		local how = J.STAGE_OPENED_BY[variant.reqState]
		table.insert(lines, { J.StageLine(variant.reqState) .. (how and ": " .. how or "") .. ". You are at stage " .. (J.state or 0) .. ".", J.IsLocked(variant) and RED or GREY })
	end
	for stage = 1, 18 do
		local how = J.STAGE_OPENED_BY[stage]
		if how and how:find(" in " .. inst.name, 1, true) and (stage > (variant.reqState or 0)) then
			table.insert(lines, { how .. " to reach stage " .. stage .. ".", (J.state or 0) >= stage and GREEN or { 1, 1, 1 } })
			break
		end
	end
	if #lines == 0 then return end
	heading("Progression")
	for _, l in ipairs(lines) do d.Line(l[1], unpack(l[2])) end
end

-- Your progress: four small cards, two to a row. A click goes where the rest of it is.
local cards = d.Pool(function ()
	local b = CreateFrame("Button", nil, d.content)
	b:SetHeight(28)
	J.SetBox(b, 1, nil, { 0.09, 0.08, 0.06, 0.8 }, { 0.34, 0.29, 0.18, 1 }, { edgeFile = "Interface\\Buttons\\WHITE8X8" })
	b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.name:SetPoint("LEFT", b, "LEFT", 8, 0)
	b.count = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	b.count:SetPoint("RIGHT", b, "RIGHT", -8, 0)
	J.CreateHighlight(b, 0.15)
	J.SetTooltip(b, function (tip, self) if self.tip then tip:SetText(self.tip, 1, 1, 1, 1, true) end end)
	b:SetScript("OnClick", function (self) if self.go then self.go() end end)
	return b
end)
local placed = 0
local function card(name, tip, go)
	local b, half = cards:Get(), (d.width - 6) / 2
	b.tip, b.go = tip, go
	b.name:SetText(name)
	b.count:SetText("...")
	b.count:SetTextColor(0.6, 0.6, 0.6)
	b:SetWidth(half)
	d.Put(b, placed % 2 * (half + 6), placed % 2 == 1 and 34 or 0)
	placed = placed + 1
	return function (done, total)
		b.count:SetText(done and J.Count(done, total) or "-")
		if done and total > 0 and done >= total then b.count:SetTextColor(0.25, 1, 0.25) else b.count:SetTextColor(1, 1, 1) end
	end
end

-- The achievements of an instance: those of the Journal's category with its name, and of the categories under it. By map, the names that differ from the Dungeon Finder's.
local CATEGORY = { [34] = "The Stockade", [269] = "Opening of the Dark Portal", [509] = "Ruins of Ahn'Qiraj", [531] = "Temple of Ahn'Qiraj", [534] = "Hyjal Summit", [580] = "Sunwell Plateau" }
local function achievementsOf(inst, view, done)
	local A = J.Accomplish
	if not A or not A.CategoryNamed then done(nil) return end
	A.Load(function (ok)
		local category = ok and A.CategoryNamed(CATEGORY[inst.map] or inst.name)
		if not category then done(nil) return end
		local list = {}
		for _, e in ipairs(A.Counted()) do if A.IsUnder(A.CategoryOf(e), category) then table.insert(list, e) end end
		done(#list > 0 and list or nil, view)
	end)
end

local function progress(ctx, mine)
	local inst, view = ctx.inst, J.ViewFor("dungeons")
	local function now(fn) return function (...) if mine == serial then fn(...) end end end
	heading("Your progress")
	placed = 0
	card("Bosses", "Bosses defeated at least once, on any difficulty.")(J.BossCount(inst, view, "bosses"))
	local quests = card("Quests", "Click to list them.", function () J.Show({ tab = "quests" }) end)
	J.LoadQuests(inst, now(function (list)
		list = list and J.QuestsForTier(inst, J.view.tier, list)
		local n = 0
		-- one finished before counts too, as in the Quests tab
		for _, q in ipairs(list or {}) do if q.state == J.QUEST.DONE or bit.band(q.flags or 0, 128) ~= 0 then n = n + 1 end end
		quests(list and n, list and #list)
	end))
	local rares = false
	for _, b in ipairs(ctx.bosses or {}) do rares = rares or b.rare end
	if rares and J.LoadBounty then
		local set = card("Rares", "Rare creatures killed at least once.")
		J.LoadBounty(view, now(function (overview)
			local found
			for _, g in ipairs(overview and overview.groups or {}) do if g.section == "R" and g.instance == inst.id then found = g end end
			set(found and found.killed, found and found.total)
		end))
	end
	local earned = card("Achievements", "Achievements of this " .. (inst.raid and "raid" or "dungeon") .. " earned.")
	achievementsOf(inst, view, now(function (list)
		if not list then earned(nil) return end
		earned(J.Accomplish.Count(list, view))
	end))
	if placed % 2 == 1 then d.Gap(34) end
end

local function about(ctx)
	local inst, variant, st, mine = ctx.inst, ctx.variant, statusOf(ctx), serial
	d.Begin()
	scaling(ctx)
	d.Gap(6)

	local locked = J.IsLocked(variant)
	local reqs, open = st and st.requirements[variant.id] or {}, nil
	for _, r in ipairs(reqs) do if r.kind == "L" and not r.optional then open = r end end
	local level = open and open.id or (variant.minLevel or 0) > 0 and variant.minLevel or nil
	fact("Open from", (level and "Level " .. level or "Any level") .. (locked and ", progression stage " .. variant.reqState or ""), (locked or open and not open.have) and RED or nil) -- own: the stage beside the level
	local zone = J.NonEmpty(inst.zone)
	fact("Location", zone or "Unknown", nil, zone and function () J.OpenEntrance(inst) end or nil, zone and "Click to see the entrance on Exploration." or nil)
	lockout(ctx, st)

	local more = {}
	for _, r in ipairs(reqs) do if r ~= open then table.insert(more, r) end end
	if #more > 0 then
		heading("To enter")
		for _, r in ipairs(more) do requirement(r) end
	end
	progression(inst, variant)
	progress(ctx, mine)
	d.Gap(14)
	d.End()
end

local function aboutTrash()
	d.Begin()
	ramp:Hide()
	d.Line("Generic Drops", 1, 0.82, 0, "GameFontNormal")
	d.Line("What only the other creatures in here drop: nothing that a boss or a rare of it has, and no world drops.")
	d.Gap(4)
	buttonRow({ { "Show the loot", function () J.Show({ tab = "loot" }) end } })
	d.End()
end

-- A quest mob: where it stands and the quests that want it killed, each a link to Quests.
local function aboutTarget(ctx)
	local t, mine = ctx.target, serial
	local function draw(quests)
		if mine ~= serial then return end
		local byId, list = {}, {}
		for _, q in ipairs(quests or {}) do byId[q.id] = q end
		for id in pairs(t.quests) do
			local q = byId[id] or t.titles[id] and { id = id, name = t.titles[id] }
			if q then table.insert(list, q) end
		end
		table.sort(list, function (a, b) if a.name ~= b.name then return a.name < b.name end return a.id < b.id end)
		d.Begin()
		ramp:Hide()
		d.Line(t.name, 1, 0.82, 0, "GameFontNormal")
		d.Line(t.outside and "Outside, " .. J.INSTANCE_MODELS[t.outside].name or "Inside")
		if #t.places > 1 then d.Line("One of " .. #t.places .. " places") end
		if t.places[1].chance < 9995 then d.Line("There " .. J.Chance(t.places[1].chance) .. " of the time") end
		heading("Killed for")
		for _, q in ipairs(list) do fact("Quest", J.QuestText(q), nil, function () Journal.OpenQuest(q.id) end, "Click to open it on Quests.") end
		if #list == 0 then d.Note(quests and "Its quests aren't on this character's list." or J.LoadingText()) end
		d.End()
	end
	draw(nil)
	J.LoadQuests(ctx.inst, draw)
end

-----------------------------------------
-- a boss or a rare

local function placesOf(places)
	return function (p)
		if not places then return end
		p.Gap(4)
		p.Heading(#places == 1 and "Where it stands" or "Where it can stand")
		if #places == 0 then p.Note("The Journal knows no place for it on this difficulty and at your stage.") return end
		for i, place in ipairs(places) do
			local chance = place.chance >= 9995 and "always there" or J.Chance(place.chance) .. " of the time"
			p.Line((#places > 1 and "|cffffd200Place " .. i .. "|r  " or "") .. chance)
			if place.other then p.Line("otherwise " .. place.other, GREY[1], GREY[2], GREY[3], nil, 12) end
		end
	end
end

local function bossFight(ctx)
	local inst, boss, variant, mine = ctx.inst, ctx.boss, ctx.variant, serial
	local only
	for _, m in ipairs(boss.members or {}) do if m.entry == ctx.member then only = m end end
	local spec = { key = inst.id .. ":" .. boss.key .. ":" .. variant.id .. (only and ":" .. only.entry or ""), notes = {}, scale = J.ScaleNow(ctx.scale), pick = (boss.display or 0) > 0 and J.PickUnit or nil, picked = ctx.unit or boss.display }
	if boss.rare then table.insert(spec.notes, { "A rare: it isn't there every run.", { 0.75, 0.75, 1 } })
	elseif J.Killed(statusOf(ctx), variant, boss) then table.insert(spec.notes, { "Defeated this lockout (" .. J.ModeLabel(inst, variant) .. ")", GREEN }) end
	-- Tofu: how to bring it, and when it is there.
	if boss.how then table.insert(spec.notes, { boss.how, { 1, 1, 1 } }) end
	local stage = J.BossStageText(boss)
	if stage then table.insert(spec.notes, { stage .. ".", J.LOCK_LINE_COLOR })
	elseif boss.till < 255 and J.Has(J.HELLO_PROGRESSION) then table.insert(spec.notes, { "Only a Progression character meets it, " .. (boss.till == boss.from + 1 and "at stage " .. boss.from or "before stage " .. boss.till) .. ".", J.PROGRESSION_COLOR }) end
	-- The abilities are drawn when they come, and again with each other answer: an older server never sends those.
	local ready = false
	local function draw() if ready and mine == serial then fight.Show(spec) end end
	if boss.event > 0 then J.WhenEvent(boss.event, function (when, on)
		if not when then return end
		table.insert(spec.notes, { on and "It is there now, " .. when .. "." or "It comes " .. when .. ".", on and GREEN or { 1, 0.82, 0 } })
		draw()
	end) end
	J.LoadFight("INSN", { inst.id, boss.key, variant.id }, function (numbers) spec.fight = numbers draw() end)
	J.LoadFightTimes("INSF", { inst.id, boss.key, variant.id }, function (times) spec.times = times draw() end)
	if boss.rare then J.LoadRarePlaces(inst, boss, variant, function (places) spec.before = placesOf(places) draw() end) end
	J.LoadAbilities(inst, boss, variant, function (units)
		-- Tofu: one boss of a fight that has several is shown alone. A version of the instance can have another creature of the same name in its place.
		if units and only then
			local alone = {}
			for _, u in ipairs(units) do if u.entry == only.entry or u.name == only.name then table.insert(alone, u) end end
			if #alone > 0 then units = alone end
		end
		spec.units, spec.failed = units, not units
		draw()
	end)
	ready = true
	draw()
end

function pane:Refresh(ctx)
	serial = serial + 1
	J.SetShown(aboutHost, not ctx.boss)
	J.SetShown(fightHost, ctx.boss ~= nil)
	if ctx.boss then
		bossFight(ctx)
	else
		local key = ctx.inst.id .. (ctx.trash and "t" or ctx.target and "q" .. ctx.target.creature or "")
		if pane.last ~= key then
			pane.last = key
			d.area:ScrollToTop()
		end
		if ctx.trash then aboutTrash() elseif ctx.target then aboutTarget(ctx) else about(ctx) end
	end
end

J.On("STATUS", function () if pane:IsVisible() and J.ctx.inst then pane:Refresh(J.ctx) end end)

J.On("PLAYERS", function ()
	if not pane:IsVisible() or not J.ctx.inst then return end
	if J.ctx.boss then pane:Refresh(J.ctx) elseif ramp:IsShown() and J.ctx.scale then ramp:Draw(J.ctx.scale) end
end)

J.RegisterPane("overview", pane, true)
