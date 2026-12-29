-- The first tab on the right of an instance's page. About: its difficulties with your lockout on each, what it takes to get in, where the entrance is and what lies outside of it, what progression says about it, its wings, and its quests. A boss: the fight, by core's boss view (CoreBossView.lua). A rare: the same under the places it can stand at.

local J = Journal

local GREY, GREEN, RED = { 0.62, 0.62, 0.62 }, { 0.3, 1, 0.3 }, { 1, 0.35, 0.35 }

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
	d.Gap(8)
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
	elseif r.kind == "Q" then what = "Complete the quest " .. r.name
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
		line = "Reward from the quest " .. r.sourceName .. (r.where ~= "" and (" (" .. r.where .. ")") or "")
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

local function difficulties(ctx, st)
	heading("Difficulty")
	for _, v in ipairs(J.VariantsFor(ctx.inst, J.view.tier)) do
		local line = (v == ctx.variant and "|cffffd200" or "|cffffffff") .. J.ModeLabel(ctx.inst, v) .. "|r  " .. v.label
		local vs = st and st.variants[v.id]
		if J.IsLocked(v) then
			line = line .. "\n" .. J.StageTag(v.reqState)
		elseif vs and vs.saved then
			local killed, total = 0, 0
			for _, b in ipairs(ctx.bosses or {}) do
				if not b.rare and J.BossOnVariant(b, v) then
					total = total + 1
					if J.Killed(st, v, b) then killed = killed + 1 end
				end
			end
			local left = math.max(0, (vs.resetIn or 0) - (GetTime() - (vs.at or GetTime())))
			line = line .. "\n|cff80c0ffsaved, " .. killed .. "/" .. total .. " defeated" .. (left > 0 and ", resets in " .. J.Duration(left) or "") .. "|r"
		end
		d.Line(line)
	end
	buttonRow({ { "Number of players", function () J.ToggleScaling() end } })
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

local function levels(low, high, best)
	return (low == high and low or low .. "-" .. high) .. ((best or 0) ~= 0 and ", best at " .. best or "")
end

local function about(ctx)
	local inst, variant, st, mine = ctx.inst, ctx.variant, statusOf(ctx), serial
	d.Begin()
	d.Line(inst.name, 1, 0.82, 0, "GameFontNormalLarge")
	local low, high, best = J.TierLevels(inst, J.view.tier)
	d.Note((inst.raid and "Raid" or "Dungeon") .. " for level " .. levels(low, high, best))
	difficulties(ctx, st)

	local reqs = st and st.requirements[variant.id]
	if reqs and #reqs > 0 then
		heading("To enter")
		for _, r in ipairs(reqs) do requirement(r) end
	end
	progression(inst, variant)

	heading("Entrance")
	d.Line(J.NonEmpty(inst.zone) or "Unknown", 1, 1, 1)
	if J.NonEmpty(inst.zone) and J.Has(J.HELLO_MAP_PINS) then buttonRow({ { "Show on map", function () J.ShowOnMap("E", inst.id) end } }) end
	local outside = J.InstanceOutside(inst)
	if outside then
		heading("Outside the " .. (inst.raid and "raid" or "dungeon"))
		d.Line("The way in leads through " .. outside .. ".")
		buttonRow({ { "Show the way in", function () J.OpenInstanceOutside(inst) end } })
	end

	if #inst.wings > 0 then
		heading("Wings")
		for _, w in ipairs(inst.wings) do d.Line("|cffffd200" .. w.name .. "|r  level " .. levels(w.minLevel, w.maxLevel, w.targetLevel)) end
	end

	heading("Quests")
	local line = d.Note("Loading...")
	J.LoadQuests(inst, function (quests)
		if not quests or mine ~= serial then return end
		quests = J.QuestsForTier(inst, J.view.tier, quests)
		local available, active, done = 0, 0, 0
		for _, q in ipairs(quests) do
			-- one finished before counts too, as in the Quests tab
			if q.state == J.QUEST.DONE or bit.band(q.flags or 0, 128) ~= 0 then done = done + 1
			elseif q.state == J.QUEST.AVAILABLE then available = available + 1
			elseif q.state == J.QUEST.ACTIVE or q.state == J.QUEST.COMPLETE then active = active + 1 end
		end
		line:SetText(#quests == 0 and "None in here." or string.format("%d quests: |cffffd200%d to pick up|r, |cff80c0ff%d in your log|r, %d done.", #quests, available, active, done))
		line:SetTextColor(1, 1, 1)
	end)
	d.Gap(14)
	d.End()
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
	local spec = { key = inst.id .. ":" .. boss.key .. ":" .. variant.id, title = boss.name, notes = {}, scale = J.ScaleNow(ctx.scale), pick = (boss.display or 0) > 0 and J.PickUnit or nil, picked = ctx.unit or boss.display, phase = ctx.phase }
	if boss.rare then table.insert(spec.notes, { "A rare: it isn't there every run.", { 0.75, 0.75, 1 } })
	elseif J.Killed(statusOf(ctx), variant, boss) then table.insert(spec.notes, { "Defeated this lockout (" .. J.ModeLabel(inst, variant) .. ")", GREEN }) end
	-- The abilities are drawn when they come, and again with each other answer: an older server never sends those.
	local ready = false
	local function draw() if ready and mine == serial then fight.Show(spec) end end
	J.LoadFight("INSN", { inst.id, boss.key, variant.id }, function (numbers) spec.fight = numbers draw() end)
	J.LoadFightTimes("INSF", { inst.id, boss.key, variant.id }, function (times) spec.times = times draw() end)
	if boss.rare then J.LoadRarePlaces(inst, boss, variant, function (places) spec.before = placesOf(places) draw() end) end
	J.LoadAbilities(inst, boss, variant, function (units)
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
		if pane.last ~= ctx.inst.id then
			pane.last = ctx.inst.id
			d.area:ScrollToTop()
		end
		about(ctx)
	end
end

J.On("STATUS", function () if pane:IsVisible() and J.ctx.inst then pane:Refresh(J.ctx) end end)

J.RegisterPane("overview", pane, true)
