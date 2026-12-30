-- Tofu Worldview fork: what there is to know about a quest besides its work and its rewards: what ends it, what it asks for, how often it comes, and its rotation. The one place that says it, for every list and pane of quests:
--   J.LoadQuestSource(id, done)          what the server knows of where a quest comes from and what ends it (QSTI, src/JournalQuests.cpp); done(nil) when it can't say
--   J.QuestDetails(q, src)               the entries, a list of { key, icon, label, color, text, note, click, tip }; key: "limited", "gone", "choice", "event", "needs", "repeats", or "rotation". src nil: only what the quest's own row says
--   J.QuestDetailLines(q, src)           the same as lines of text
--   J.CreateQuestDetails(parent)         draws them in three columns: view:Reset(), view:Draw(entries, y, width, x) returns the y below them
-- The V row's bits (Data.lua): 128 something besides a stage or a level ends the quest, 256 which it has for this character.

local J = Journal
local Q = J.QUEST

local VIOLET, RED, GRAY, GOLD, GREEN = "c299ff", "ff8060", "a8a298", "ffd200", "5fd35f"
local ICONS = {
	limited = "Interface\\Icons\\INV_Misc_PocketWatch_01", gone = "Interface\\RaidFrame\\ReadyCheck-NotReady", choice = "Interface\\Icons\\INV_Misc_Note_01", event = "Interface\\Icons\\INV_Misc_PocketWatch_02",
	needs = "Interface\\Icons\\INV_Misc_Key_03", repeats = "Interface\\GossipFrame\\DailyQuestIcon", rotation = "Interface\\Icons\\INV_Misc_Dice_01",
}
local LABELS = { limited = "Limited time", gone = "Gone", choice = "Pick one", event = "World event", needs = "Requires", repeats = "Repeats", rotation = "Rotation" }
local COLORS = { limited = VIOLET, gone = RED }
local CHECK = " |TInterface\\RaidFrame\\ReadyCheck-Ready:14|t"
local MOST = 6 -- lines of one kind

local function paint(color, text) return "|cff" .. color .. text .. "|r" end
local function has(q, bit_) return bit.band(q.bits or 0, bit_) ~= 0 end

-----------------------------------------
-- asking the server

local sources, sourcesAt = {}, {}
-- { givers = { { index, kind, entry, map, zone, area, x, y (0 to 1, nil off the map), here, name, place, where, era, ends (the progression stages it is there for) } }, item, spots = { [source index] = { zone, x, y, here } }, note, why, permanent, unobtainable,
--   ends = { { kind ("Q", "T", or "R"), id, value, over, have, name (nil: a hidden quest) } }, choice = { { id, have, name } }, needs = { { kind, id, met, value, have, name } }, rotation = { on, count } }, or nil. have of a quest: 0 not taken, 1 in the log, 2 turned in.
function J.LoadQuestSource(id, done)
	if sources[id] and GetTime() - sourcesAt[id] < 20 then done(sources[id]) return end
	J.Fetch("QSTI" .. id, "QSTI", { tostring(id) }, function (result)
		local out = { givers = {}, spots = {}, ends = {}, choice = {}, needs = {} }
		local function at(v) v = tonumber(v) or -1 return v >= 0 and v / 1000 or nil end
		local function name(v) return J.Unescape(tostring(v or "-")) end
		for _, r in ipairs(result.rows) do
			if r[1] == "G" then
				table.insert(out.givers, { index = r[2], kind = r[3], entry = r[4], map = r[5], zone = r[6], area = r[7], x = at(r[8]), y = at(r[9]), here = r[10] == 1,
					name = name(r[11]), place = name(r[12]), where = name(r[13]), era = tonumber(r[14]) or 0, ends = tonumber(r[15]) or 0 })
			elseif r[1] == "I" then
				out.item = r[2]
			elseif r[1] == "P" then
				out.spots[r[2]] = { map = r[3], zone = r[4], x = at(r[5]), y = at(r[6]), here = r[7] == 1 }
			elseif r[1] == "D" then
				out.note = name(r[2])
			elseif r[1] == "Y" then
				out.permanent, out.why = r[2] == 1, name(r[3])
			elseif r[1] == "U" then
				out.unobtainable = name(r[3])
			elseif r[1] == "E" then
				table.insert(out.ends, { kind = r[2], id = r[3], value = tonumber(r[4]) or 0, over = r[5] == 1, have = tonumber(r[6]) or 0, name = J.NonEmpty(name(r[7])) })
			elseif r[1] == "X" then
				table.insert(out.choice, { id = r[2], have = tonumber(r[3]) or 0, name = name(r[4]) })
			elseif r[1] == "N" then
				table.insert(out.needs, { kind = r[2], id = r[3], met = r[4] == 1, value = tonumber(r[5]) or 0, have = tonumber(r[6]) or 0, name = name(r[7]) })
			elseif r[1] == "O" then
				out.rotation = { on = r[2] == 1, count = tonumber(r[3]) or 0 }
			end
		end
		return out
	end, function (out)
		if out then sources[id], sourcesAt[id] = out, GetTime() end
		done(out)
	end)
end
local function forget() sources = {} end
J.On("QUESTS_CHANGED", forget)
J.On("CACHE_RESET", forget)
J.On("ZONE", forget)

-----------------------------------------
-- reputation in words

local RANK_STARTS = { -42000, -6000, -3000, 0, 3000, 9000, 21000, 42000, 43000 } -- hated to exalted, and where that ends
local function rankOf(value)
	for rank = 8, 2, -1 do if value >= RANK_STARTS[rank] then return rank end end
	return 1
end
local function rankName(rank) return _G["FACTION_STANDING_LABEL" .. rank] or tostring(rank) end
local function progress(value)
	local rank = rankOf(value)
	return rankName(rank) .. ", " .. J.Number(value - RANK_STARTS[rank]) .. " of " .. J.Number(RANK_STARTS[rank + 1] - RANK_STARTS[rank])
end
-- A limit of the data in words: the core's own are often one short of a standing's start, or one past it.
local function standing(value)
	local rank = rankOf(value + 1)
	if math.abs(value - RANK_STARTS[rank]) <= 1 then return rankName(rank) end
	return progress(value)
end

-----------------------------------------
-- the entries

local function openQuest(id) return function () Journal.OpenQuest(id) end end
local OPENS = {
	q = openQuest, l = openQuest,
	r = function (id) return J.IsReputation and J.IsReputation(id) and function () Journal.OpenReputation(id) end or nil end,
	a = function (id) return Journal.OpenAchievement and function () Journal.OpenAchievement(id) end or nil end,
}
local TIPS = { q = "Click to open this quest.", l = "Click to open this quest.", r = "Click to open this reputation.", a = "Click to open this achievement." }

function J.QuestDetails(q, src)
	local out, count = {}, {}
	-- link: what a click opens, a kind of OPENS and an id
	local function add(key, text, note, link, id)
		count[key] = (count[key] or 0) + 1
		if count[key] > MOST then return end
		local click = link and OPENS[link] and OPENS[link](id) or nil
		table.insert(out, { key = key, icon = count[key] == 1 and ICONS[key] or nil, label = count[key] == 1 and LABELS[key] or "", color = COLORS[key] or GRAY, text = text, note = note, click = click, tip = click and TIPS[link] or nil })
	end
	local mine = not has(q, 1)
	local once = q.state == Q.DONE and bit.band(q.flags or 0, 7) == 0 -- done, and it doesn't come back: nothing can end it or be missing

	if not once then
		-- what ended it, or will
		if (q.endStage or 0) > 0 and J.Has(J.HELLO_PROGRESSION) then
			local stage, tier = J.state or 18, J.TIER_NAMES and J.TIER_NAMES[q.endStage]
			if stage < q.endStage then
				add("limited", "Goes away for good at progression stage " .. q.endStage .. (tier and " (" .. tier .. ")" or "") .. ".", "You are at stage " .. stage .. ".")
			else
				add("gone", "It went away at progression stage " .. q.endStage .. ".")
			end
		end
		if (q.endLevel or 0) > 0 and mine then
			local level = UnitLevel("player") or 0
			if level > q.endLevel then add("gone", "It can only be done up to level " .. q.endLevel .. ".") else add("limited", "Can't be done after level " .. q.endLevel .. ".", "You are level " .. level .. ".") end
		end
		local ends = src and src.ends or {}
		for _, e in ipairs(ends) do
			local name = e.name and paint(GOLD, e.name)
			if e.kind == "R" then
				local text = standing(e.value)
				if e.value <= 1 then
					add("limited", "Only while you are below " .. text .. " with " .. name .. ".", mine and "You are " .. progress(e.have) .. "." or nil, "r", e.id)
				elseif e.over and mine then
					add("gone", "Your standing with " .. name .. " has reached " .. text .. ".", "It comes back if your standing falls.", "r", e.id)
				else
					add("limited", "Goes away at " .. text .. (text:find(",") and ", with " or " with ") .. name .. ".", mine and "You are " .. progress(e.have) .. "." or nil, "r", e.id)
				end
			elseif e.over and mine then
				if not name then add("gone", "Something you did later ended it.")
				elseif e.kind == "T" then add("gone", "You took " .. name .. ", which it leads to.", "Another character can still do it.", "q", e.id)
				else add("gone", "You turned in " .. name .. ", which ended it.", "Another character can still do it.", "q", e.id) end
			elseif name then
				local where = e.kind == "Q" and (e.have == 1 and "It is in your quest log." or "You haven't turned it in yet.") or "You haven't taken it yet."
				add("limited", "Goes away " .. (e.kind == "T" and "once you take " or "for good once you turn in ") .. name .. ".", mine and where or nil, "q", e.id)
			elseif #ends == 1 then
				add("limited", "Goes away once you get further in its story.")
			end
		end

		local choice = src and src.choice or {}
		for i, c in ipairs(choice) do
			if c.have == 2 and q.state == Q.MISSED then add("gone", "You did " .. paint(GOLD, c.name) .. " instead.", "Another character can still do it.", "q", c.id) end
			add("choice", (i == 1 and "Only one of these can be done: this one, or " or "or ") .. paint(GOLD, c.name) .. "." .. (c.have == 2 and CHECK or ""), c.have == 1 and "It is in your quest log." or nil, "q", c.id)
		end
		-- missed, and nothing above says why
		if src and not count.gone then
			if q.state == Q.MISSED then add("gone", "Missed for good on this character.") elseif has(q, 2) then add("gone", "This character missed it.", "Another character can still do it.") end
		end

		for _, n in ipairs(src and src.needs or {}) do
			local name = paint(GOLD, n.name)
			local text = n.kind == "r" and standing(n.value) .. " with " .. name or n.kind == "s" and name .. " " .. n.value or n.kind == "a" and "The achievement " .. name or n.kind == "l" and name .. " in your quest log" or name
			add("needs", text .. (n.met and CHECK or ""), not n.met and (n.kind == "r" and "You are " .. progress(n.have) .. "." or n.kind == "s" and "You have " .. n.have .. ".") or nil, n.kind, n.id)
		end
	end

	if has(q, 4) then add("event", "Only while its world event runs.") end
	local rotation = src and src.rotation
	if (rotation or has(q, 8)) and not (q.reset and q.reset.set) then
		add("rotation", (rotation and rotation.count > 1 and "One of " .. rotation.count .. " quests that take turns. " or "One of a set that takes turns. ") .. (has(q, 8) and "Not on offer today." or "On offer today."))
	end
	local flags = q.flags or 0
	if bit.band(flags, 1) ~= 0 then
		local left = not q.reset and GetQuestResetTime and GetQuestResetTime() or 0
		add("repeats", "Daily." .. (left > 0 and " Resets in " .. J.Duration(left) .. "." or ""))
	elseif bit.band(flags, 2) ~= 0 then add("repeats", "Weekly.")
	elseif bit.band(flags, 4) ~= 0 then add("repeats", "It can be turned in again and again.") end
	return out
end

function J.QuestDetailLines(q, src)
	local lines = {}
	for _, e in ipairs(J.QuestDetails(q, src)) do
		table.insert(lines, (e.label ~= "" and paint(e.color == GRAY and GOLD or e.color, e.label .. ":") .. " " or "") .. e.text .. (e.note and " " .. paint(GRAY, e.note) or ""))
	end
	return lines
end

-----------------------------------------
-- drawing them

local TEXT_X, MARGIN = 118, 6
function J.CreateQuestDetails(parent)
	local view = {}
	local rows = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, parent)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetSize(16, 16)
		b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 4, -3)
		local function text(font)
			local fs = b:CreateFontString(nil, "OVERLAY", font)
			fs:SetJustifyH("LEFT")
			fs:SetJustifyV("TOP")
			return fs
		end
		b.label, b.text, b.note = text("GameFontHighlight"), text("GameFontHighlight"), text("GameFontHighlightSmall")
		b.label:SetPoint("TOPLEFT", b, "TOPLEFT", 26, -4)
		b.label:SetWidth(TEXT_X - 28)
		b.text:SetPoint("TOPLEFT", b, "TOPLEFT", TEXT_X, -4)
		b.note:SetPoint("TOPLEFT", b.text, "BOTTOMLEFT", 0, -1)
		J.CreateHighlight(b, 0.2)
		b:SetScript("OnClick", function (self) if self.click then self.click() end end)
		J.SetTooltip(b, function (tip, self) if self.tip then tip:SetText(self.tip, 0.5, 0.8, 0.5) end end)
		return b
	end)
	view.rows = rows
	function view:Reset() rows:Reset() end
	function view:Draw(entries, y, width, x)
		for _, e in ipairs(entries) do
			local b = rows:Get()
			b.click, b.tip = e.click, e.tip
			b:EnableMouse(e.click ~= nil)
			b.icon:SetTexture(e.icon)
			b.label:SetText(e.label ~= "" and paint(e.color, e.label) or "")
			b.text:SetWidth(width - TEXT_X - MARGIN)
			b.text:SetText(e.text)
			b.note:SetWidth(width - TEXT_X - MARGIN)
			b.note:SetText(e.note and paint(GRAY, e.note) or "")
			local h = math.max(22, 8 + (b.text:GetStringHeight() or 12) + (e.note and (b.note:GetStringHeight() or 10) + 1 or 0))
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", parent, "TOPLEFT", x or 0, -y)
			b:SetSize(width, h)
			y = y + h
		end
		return y + 2
	end
	return view
end
