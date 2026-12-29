-- Tofu Worldview fork: the right side of World's Quests page (key quests; the page itself is QuestTab.lua): a compact list of a heading's quests, and beside it a pane for the quest picked, with a map of where it is done. Its source and turn-in open on Exploration. The states, icons, colors, tags, and chains are Quests.lua's (J.QuestLook), which draws the instance page's list.
--
-- The sections (Chains, a subzone, a rotation of Weekly Progress) fold as the chains do; the arrow alone decides, and a quest asked for (list.reveal) opens what it stands in once.
--
-- One line a quest: its state, level, name, who it is limited to, what kind it is, and what it comes from. Chains come first, a line each with a square per quest, and open on a click; the rest stands under the subzone it comes from. Everything else about a quest is in the pane.
--
-- Where a quest comes from is asked with QSTI (src/JournalQuests.cpp); what gives an item that starts one is the source lookup's (W, kind I). A server without QSTI answers with an error, and the pane then shows the giver the list already knows.

local J = Journal
local Q = J.QUEST
local L = J.QuestLook
local Unescape = J.Unescape
local setShown = J.SetShown

local ROW, GAP = 24, 2
local TALL = 38 -- a row with the names of who did it since the reset under the quest's
local ICONS = "Interface\\Icons\\"
local TALK = "Interface\\GossipFrame\\GossipGossipIcon"
local SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
local OBJECT = ICONS .. "INV_Misc_Note_01"
local ELSE = ICONS .. "INV_Misc_Map_01"
local MAX_PIPS = 14
local MARK = 14
local LINK = "|cffffd100" -- what a click opens
-- A line's columns: what was done, what can be done now, the level, and the name.
local DONE_X, NOW_X, LEVEL_X, NAME_X = 4, 21, 40, 65
local INDENT = 14 -- a chain's quests under its line, whose arrow takes this room

-- Why nobody can do a quest, as the list's headings: enum Unobtainable of JournalQuests.cpp.
local UNOBTAINABLE = {
	"Turned off in this version", "Nothing gives it", "Nobody takes it back", "Level out of reach",
	"Broken chain", "Its event is over", "Its giver never appears", "Its item can't be found",
}
local LAST = { ["Started by an item"] = 1, ["Elsewhere"] = 2 }

-----------------------------------------
-- asking the server

local sources, sourcesAt = {}, {}
-- { givers = { { index, kind, entry, map, zone, area, x, y (0 to 1, nil off the map), here, name, place, where, era, ends (the progression stages it is there for) } }, item, spots = { [source index] = { zone, x, y, here } }, note, why, permanent, unobtainable }, or nil.
local function loadSource(id, done)
	if sources[id] and GetTime() - sourcesAt[id] < 20 then done(sources[id]) return end
	J.Fetch("QSTI" .. id, "QSTI", { tostring(id) }, function (result)
		local out = { givers = {}, spots = {} }
		local function at(v) v = tonumber(v) or -1 return v >= 0 and v / 1000 or nil end
		for _, r in ipairs(result.rows) do
			if r[1] == "G" then
				table.insert(out.givers, { index = r[2], kind = r[3], entry = r[4], map = r[5], zone = r[6], area = r[7], x = at(r[8]), y = at(r[9]), here = r[10] == 1,
					name = Unescape(tostring(r[11] or "-")), place = Unescape(tostring(r[12] or "-")), where = Unescape(tostring(r[13] or "-")), era = tonumber(r[14]) or 0, ends = tonumber(r[15]) or 0 })
			elseif r[1] == "I" then
				out.item = r[2]
			elseif r[1] == "P" then
				out.spots[r[2]] = { map = r[3], zone = r[4], x = at(r[5]), y = at(r[6]), here = r[7] == 1 }
			elseif r[1] == "D" then
				out.note = Unescape(tostring(r[2]))
			elseif r[1] == "Y" then
				out.permanent, out.why = r[2] == 1, Unescape(tostring(r[3]))
			elseif r[1] == "U" then
				out.unobtainable = Unescape(tostring(r[3]))
			end
		end
		return out
	end, function (out)
		if out then sources[id], sourcesAt[id] = out, GetTime() end
		done(out)
	end)
end
J.On("QUESTS_CHANGED", function () sources = {} end)
J.On("CACHE_RESET", function () sources = {} end)
J.On("ZONE", function () sources = {} end)

-----------------------------------------
-- a quest's line

local function kindIcon(q)
	if q.giverKind == "I" then return J.ItemIcon(q.giverEntry) end
	if q.giverKind == "G" then return OBJECT end
	if q.giverKind == "C" then return TALK end
	return ELSE
end

-- What a quest stands under when it is in no chain.
local function hubOf(q)
	if (q.unobtainable or 0) > 0 then return UNOBTAINABLE[q.unobtainable] or "Unobtainable" end
	if (q.type or 0) >= 1001 then return "Dungeon Finder" end
	if q.giverKind == "I" then return "Started by an item" end
	local where = q.where ~= "" and q.where or nil
	if q.areaName then return q.areaName .. (where and where ~= q.areaName and (", " .. where) or "") end
	return where or "Elsewhere"
end

local function quietHighlight(b)
	J.CreateHighlight(b, 0.2)
end

local function text(parent, font, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
	fs:SetJustifyH(justify or "LEFT")
	return fs
end

local function linkOf(q)
	return string.format("|cffffff00|Hquest:%d:%d|h[%s]|h|r", q.id, q.level or 0, q.name)
end

local function makeRow(c, list)
	local r = CreateFrame("Button", nil, c)
	r:SetHeight(ROW)
	r.band = r:CreateTexture(nil, "BACKGROUND")
	r.band:SetAllPoints(r)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(16, 16)
	r.check = r:CreateTexture(nil, "ARTWORK")
	r.check:SetSize(15, 15)
	r.level = text(r, "GameFontHighlightSmall", "RIGHT")
	r.level:SetWidth(20)
	r.name = text(r, "GameFontNormal")
	r.name:SetHeight(14)
	r.source = r:CreateTexture(nil, "ARTWORK")
	r.source:SetSize(15, 15)
	r.who = text(r, "GameFontHighlightSmall")
	r.who:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", NAME_X, 5)
	r.who:SetHeight(12)
	-- How far the quest's own line stands above the row's middle.
	function r:SetLift(lift)
		if self.lift == lift then return end
		self.lift = lift
		self.check:SetPoint("LEFT", self, "LEFT", DONE_X, lift)
		self.icon:SetPoint("LEFT", self, "LEFT", NOW_X, lift)
		self.level:SetPoint("LEFT", self, "LEFT", LEVEL_X, lift)
		self.name:SetPoint("LEFT", self, "LEFT", NAME_X, lift)
		self.source:SetPoint("RIGHT", self, "RIGHT", -5, lift)
	end
	r:SetLift(0)
	r.side = text(r, "GameFontHighlightSmall", "RIGHT")
	r.marks = {} -- { icon, slash } from the left
	-- Who the quest is limited to, right before the given distance from the row's right edge; returns the distance left of them. q nil: none.
	function r:SetMarks(q, right, lift)
		local marks = q and L.marksOf(q) or {}
		for i = 1, math.max(#marks, #self.marks) do
			local m = self.marks[i]
			if marks[i] then
				if not m then
					m = { icon = self:CreateTexture(nil, "ARTWORK"), slash = self:CreateTexture(nil, "OVERLAY") }
					m.icon:SetSize(MARK, MARK)
					m.slash:SetAllPoints(m.icon)
					self.marks[i] = m
				end
				m.icon:ClearAllPoints()
				m.icon:SetPoint("RIGHT", self, "RIGHT", -right - (#marks - i) * (MARK + 1), lift)
				L.paintMark(m.icon, m.slash, marks[i])
			elseif m then
				m.icon:Hide()
				m.slash:Hide()
			end
		end
		return #marks > 0 and right + #marks * (MARK + 1) + 4 or right
	end
	quietHighlight(r)
	r:SetScript("OnClick", function (self)
		local q = self.quest
		if IsModifiedClick("CHATLINK") then
			if not ChatEdit_InsertLink(linkOf(q)) then ChatFrame_OpenChat(linkOf(q)) end
			return
		end
		PlaySound("igMainMenuOptionCheckBoxOn")
		if self.crumb then
			Journal.OpenQuest(q.id) -- a breadcrumb of another heading: go there
		else
			list:Pick(q.id)
		end
	end)
	r:SetScript("OnEnter", function (self)
		local q = self.quest
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(q.name, 1, 0.82, 0)
		if self.crumb then
			local st = J.QUEST_STATES[q.state] or J.QUEST_STATES[Q.LOCKED]
			GameTooltip:AddLine(st.text, st.color[1], st.color[2], st.color[3])
			GameTooltip:AddLine("A breadcrumb: an optional quest that sends you to this chain. It counts as a quest, and it is missed once you take the quest it leads to. Click to go to it.", 1, 1, 1, true)
		else
			local status, color = L.statusOf(q, list.view)
			GameTooltip:AddLine(status, color[1], color[2], color[3])
			local tags = L.tagsOf(q)
			if #tags > 0 then GameTooltip:AddLine(table.concat(tags, ", "), 0.94, 0.86, 0.66) end
			local who = L.whoOf(q)
			if who then GameTooltip:AddLine(who, 1, 1, 1, true) end
			local from = L.giverText(q)
			if from ~= "" then GameTooltip:AddLine(from, 0.75, 0.75, 0.75, true) end
			if q.reset and q.reset.set then GameTooltip:AddLine(L.oneOf(q) .. ".", 0.75, 0.75, 0.75) end
			if q.reset and not q.reset.own then
				GameTooltip:AddLine(" ")
				for _, str in ipairs(L.resetLines(q)) do GameTooltip:AddLine(str, 1, 1, 1) end
			end
		end
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function () GameTooltip:Hide() end)
	return r
end

local function makeGroup(c, list)
	local g = CreateFrame("Button", nil, c)
	g:SetHeight(ROW)
	g.band = g:CreateTexture(nil, "BACKGROUND")
	g.band:SetAllPoints(g)
	g.band:SetTexture(1, 0.82, 0, 0.1)
	g.toggle = g:CreateTexture(nil, "ARTWORK")
	g.toggle:SetSize(J.CARET_SIZE, J.CARET_SIZE)
	g.toggle:SetPoint("LEFT", g, "LEFT", DONE_X + 1, 0)
	g.icon = g:CreateTexture(nil, "ARTWORK")
	g.icon:SetSize(16, 16)
	g.icon:SetPoint("LEFT", g, "LEFT", INDENT + NOW_X, 0)
	g.check = g:CreateTexture(nil, "ARTWORK")
	g.check:SetSize(15, 15)
	g.check:SetPoint("LEFT", g, "LEFT", INDENT + DONE_X, 0)
	g.name = text(g, "GameFontNormal")
	g.name:SetPoint("LEFT", g, "LEFT", NAME_X, 0)
	g.name:SetHeight(14)
	g.count = text(g, "GameFontHighlightSmall", "RIGHT")
	g.count:SetPoint("RIGHT", g, "RIGHT", -6, 0)
	g.pips = {}
	quietHighlight(g)
	g:SetScript("OnClick", function (self)
		PlaySound("igMainMenuOptionCheckBoxOn")
		L.setGroupOpen(self.key, not self.open)
		list:Render(list.quests, list.all)
	end)
	g:SetScript("OnEnter", function (self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(self.chain, 1, 0.82, 0)
		GameTooltip:AddLine(self.done .. " of " .. self.total .. " done", 1, 1, 1)
		if self.startsAt then GameTooltip:AddLine(self.startsAt, 0.75, 0.75, 0.75, true) end
		GameTooltip:Show()
	end)
	g:SetScript("OnLeave", function () GameTooltip:Hide() end)
	return g
end

local function makeHub(c, list)
	local h = CreateFrame("Button", nil, c)
	h:SetHeight(18)
	h.toggle = h:CreateTexture(nil, "ARTWORK")
	h.toggle:SetSize(J.CARET_SIZE, J.CARET_SIZE)
	h.toggle:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 4, 3)
	h.name = text(h, "GameFontNormalSmall")
	h.name:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 20, 3)
	h.name:SetHeight(12)
	quietHighlight(h)
	h:SetScript("OnClick", function (self)
		PlaySound("igMainMenuOptionCheckBoxOn")
		L.setSectionOpen(self.key, not self.open)
		list:Render(list.quests, list.all)
	end)
	h.name:SetTextColor(0.8, 0.7, 0.5)
	h.count = text(h, "GameFontHighlightSmall", "RIGHT")
	h.count:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", -6, 3)
	h.count:SetTextColor(0.65, 0.6, 0.5)
	h.line = h:CreateTexture(nil, "ARTWORK")
	h.line:SetTexture(0.6, 0.5, 0.3, 0.5)
	h.line:SetHeight(1)
	h.line:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 2, 0)
	h.line:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", -2, 0)
	return h
end

-----------------------------------------
-- the pane of the quest picked

local MOST_NOTES = 5 -- lines of who did it beside the map; one more line opens the rest

local function createPane(host, list)
	local pane = { data = {} }
	local scroll = J.CreateScrollArea(host)
	scroll:SetPoint("TOPLEFT", host, "TOPLEFT", 10, -10)
	scroll:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -28, 8)
	pane.scroll = scroll
	local c = scroll.content

	local empty = text(host, "GameFontDisable", "CENTER")
	empty:SetPoint("TOP", host, "TOP", 0, -80)
	empty:SetWidth(240)
	empty:SetText("Pick a quest on the left.")

	local title = text(c, "GameFontNormalLarge")
	local sub = text(c, "GameFontHighlightSmall")
	local state = text(c, "GameFontHighlight")
	pane.title, pane.state = title, state
	local heads = J.CreateDividers(c)
	-- the quest's own mark, large, in a dark box beside the title
	local badge = CreateFrame("Frame", nil, c)
	badge:SetSize(36, 36)
	badge:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
	badge:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
	badge:SetBackdropColor(0.1, 0.08, 0.05, 1)
	badge:SetBackdropBorderColor(0.7, 0.58, 0.32, 1)
	badge.icon = badge:CreateTexture(nil, "ARTWORK")
	badge.icon:SetSize(24, 24)
	badge.icon:SetPoint("CENTER", badge, "CENTER", 0, 0)
	local lines = J.CreatePool(function () return text(c, "GameFontHighlight") end)
	local questMap
	local noMap = text(c, "GameFontDisableSmall")

	local rows = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, c)
		b.band = b:CreateTexture(nil, "BACKGROUND")
		b.band:SetAllPoints(b)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetSize(18, 18)
		b.check = b:CreateTexture(nil, "ARTWORK")
		b.check:SetSize(16, 16)
		b.check:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -4)
		b.caret = b:CreateTexture(nil, "ARTWORK")
		b.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
		b.caret:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -5)
		b.title = text(b, "GameFontHighlight")
		b.detail = text(b, "GameFontHighlightSmall")
		b.detail:SetPoint("TOPLEFT", b.title, "BOTTOMLEFT", 0, -1)
		b.detail:SetTextColor(0.72, 0.72, 0.72)
		quietHighlight(b)
		b:SetScript("OnClick", function (self) if self.click then self.click() end end)
		b:SetScript("OnEnter", function (self)
			if self.what and questMap then questMap:Light(self.what) end
			if self.tip then
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				if type(self.tip) == "function" then self.tip(GameTooltip) else GameTooltip:SetText(self.tip, 1, 1, 1, 1, true) end
				GameTooltip:Show()
			end
			if not self.item then return end
			J.ShowItemTooltip(self, self.item)
			if self.choice then GameTooltip:AddLine("One of these rewards, your choice.", 0.8, 0.8, 0.8) end
			if self.tip then GameTooltip:AddLine(self.tip, 0.5, 0.8, 0.5) end
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function (self)
			if self.what and questMap then questMap:Light(nil) end
			GameTooltip:Hide()
		end)
		return b
	end)

	-- In a search: to the quest in the list it belongs to.
	local toZone = J.CreateButton(c, "", 110, 22)
	toZone:SetScript("OnClick", function ()
		PlaySound("igMainMenuOptionCheckBoxOn")
		Journal.OpenQuest(pane.quest.id)
	end)
	J.SetTooltip(toZone, "Ends the search and opens this quest among the others of its heading.")
	pane.toZone = toZone

	-- For a quest done inside an instance, in place of the map: its picture, and a click opens its own map.
	local dungeon = CreateFrame("Button", nil, c)
	dungeon.edge = J.CreateInset(dungeon)
	dungeon.edge:SetAllPoints(dungeon)
	dungeon.art = dungeon:CreateTexture(nil, "BACKGROUND")
	dungeon.art:SetPoint("TOPLEFT", dungeon, "TOPLEFT", 3, -3)
	dungeon.art:SetPoint("BOTTOMRIGHT", dungeon, "BOTTOMRIGHT", -3, 3)
	dungeon.shade = dungeon:CreateTexture(nil, "BORDER")
	dungeon.shade:SetTexture(0, 0, 0, 0.65)
	dungeon.shade:SetPoint("BOTTOMLEFT", dungeon.art, "BOTTOMLEFT", 0, 0)
	dungeon.shade:SetPoint("BOTTOMRIGHT", dungeon.art, "BOTTOMRIGHT", 0, 0)
	dungeon.shade:SetHeight(40)
	dungeon.name = text(dungeon, "GameFontNormal")
	dungeon.name:SetPoint("BOTTOMLEFT", dungeon, "BOTTOMLEFT", 9, 22)
	dungeon.name:SetPoint("BOTTOMRIGHT", dungeon, "BOTTOMRIGHT", -9, 22)
	dungeon.hint = text(dungeon, "GameFontHighlightSmall")
	dungeon.hint:SetPoint("BOTTOMLEFT", dungeon, "BOTTOMLEFT", 9, 8)
	quietHighlight(dungeon)
	dungeon:SetScript("OnClick", function (self) pane:OpenDungeon(self.inst, self.what) end)
	pane.dungeon = dungeon

	-- A quest that progression swaps for another one: a button for each version, in the order of the stages.
	local versions = J.CreatePool(function ()
		local b = J.CreateButton(c, "", 110, 22)
		b:SetScript("OnClick", function (self)
			PlaySound("igMainMenuOptionCheckBoxOn")
			if self.version.id ~= pane.quest.id then list:PickVersion(self.version.id) end
		end)
		J.SetTooltip(b, function (tip, self)
			local v = self.version
			tip:SetText(L.stagesText(v.era, v.endStage), 0.76, 0.6, 1)
			tip:AddLine((v.state == Q.DONE and "Done. " or "") .. "This quest is another one in other progression stages. Each version is kept and counts on its own.", 1, 1, 1, true)
		end)
		return b
	end)
	pane.versions = versions
	local function drawVersions(q, width, y)
		versions:Reset()
		if not q.versions or #q.versions < 2 or not J.Has(J.HELLO_PROGRESSION) then return y end
		local same = {}
		for _, v in ipairs(q.versions) do
			local key = v.era .. "-" .. v.endStage
			same[key] = (same[key] or 0) + 1
		end
		local across = #q.versions > 3 and 2 or #q.versions
		local w = math.floor((width - (across - 1) * 4) / across)
		for i, v in ipairs(q.versions) do
			local b = versions:Get()
			b.version = v
			local name = L.stagesText(v.era, v.endStage) .. (same[v.era .. "-" .. v.endStage] > 1 and v.level > 0 and ", level " .. v.level or "")
			b:SetText((v.state == Q.DONE and "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12:0:0|t " or "") .. (v.id == q.id and "|cffffd200" or "|cffc299ff") .. name .. "|r")
			b:SetWidth(w)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", c, "TOPLEFT", (i - 1) % across * (w + 4), -y - math.floor((i - 1) / across) * 24)
		end
		return y + math.ceil(#q.versions / across) * 24 + 4
	end

	-- The sources: { icon, title, detail, item, map, zone, area, x, y, here, placed, drop = index }
	local function sourceList()
		local q, d, out = pane.quest, pane.data, {}
		local src = d.src
		if not src then
			if d.failed and q.giver ~= "" then
				table.insert(out, { icon = kindIcon(q), title = q.giver, detail = q.where, item = q.giverKind == "I" and q.giverEntry or nil, placed = q.giverKind ~= "I" })
			end
			return out
		end
		if src.item then
			table.insert(out, { icon = J.ItemIcon(src.item), title = GetItemInfo(src.item) or q.giver, detail = "The item that starts it", item = src.item })
			for _, s in ipairs(d.drops or {}) do
				local name, detail, icon = J.DescribeSource(s)
				local start, who = name:match("^(You start with it): (.+)$")
				if start then name, detail = start, who end
				local spot = src.spots[s.index] or {}
				table.insert(out, { icon = (s.kind == "D" or s.kind == "P") and SKULL or icon or ELSE, title = name, detail = detail, zone = spot.zone, x = spot.x, y = spot.y, here = spot.here,
					placed = s.placed or spot.zone ~= nil, drop = s.index, name = s.name })
			end
			if d.drops and #d.drops == 0 and not src.unobtainable then table.insert(out, { icon = ELSE, title = "No source known", detail = "Nothing in the game's data says what gives it." }) end
		end
		for _, g in ipairs(src.givers) do
			local where = g.place ~= "" and g.place or nil
			if g.where ~= "" and g.where ~= where then where = where and (where .. ", " .. g.where) or g.where end
			-- one of several who give it, each in some stages only
			local stages = #src.givers > 1 and (g.era > 0 or g.ends > 0) and J.Has(J.HELLO_PROGRESSION) and L.stagesText(g.era, g.ends) or nil
			table.insert(out, { icon = g.kind == "G" and OBJECT or TALK, title = g.name, detail = (where or "It has no fixed place: it appears during play.") .. (stages and "\n|cffc299ff" .. stages .. "|r" or ""), map = g.map, zone = g.zone ~= 0 and g.zone or nil, area = g.area, x = g.x, y = g.y,
				here = g.here, placed = g.where ~= "", name = g.name })
		end
		if src.note then table.insert(out, { icon = ELSE, title = (q.type or 0) >= 1001 and L.giverText(q) or src.note }) end
		return out
	end

	-- Whether Exploration has a map with this source or turn-in on it.
	local function onMap(s) return s.zone and s.x and s.y and J.WORLD_ZONES and J.WORLD_ZONES[s.zone] and J.OpenExploreSpot and true or false end
	function pane:OpenSpot(s)
		if onMap(s) then J.OpenExploreSpot(s.zone, { area = s.area, x = s.x, y = s.y, name = s.name or s.title }) end
	end

	-- The instance with a name or a map ID, or nil. The list may still be on its way: then the pane is drawn again when it is here.
	local function instanceOf(key)
		local found, waiting = nil, true
		J.LoadInstances(function (_, all)
			for _, inst in ipairs(all or {}) do if not found and (inst.name == key or inst.map == key) then found = inst end end
			if not waiting and found then pane:Draw() end
		end)
		waiting = false
		return found
	end

	-- Opens an instance on its map; what is an objective ("K<creature>"): a boss is picked there.
	function pane:OpenDungeon(inst, what)
		local creature = what and tonumber(what:match("^K(%d+)$"))
		local function open(boss) J.OpenInstance(inst.id, { tab = "map", boss = boss or false }) end
		if not creature then open() return end
		J.LoadBosses(inst, function (bosses)
			local boss
			for _, b in ipairs(bosses or {}) do if b.display == creature then boss = b.key end end
			open(boss)
		end)
	end

	-- What a click on a source, a turn-in, or an objective opens: its text and function, or nil for a place on no map.
	local function linkOf(s)
		if onMap(s) then return "Click to see it on Exploration.", function () pane:OpenSpot(s) end end
		local inst = s.inside and instanceOf(s.inside) or s.group ~= "do" and s.placed and s.map and instanceOf(s.map)
		if inst then return J.HasInstanceMap(inst) and "Click to open the map of " .. inst.name .. "." or "Click to open the page of " .. inst.name .. ".", function () pane:OpenDungeon(inst, s.what) end end
	end

	-- What the map shows (J.CreateQuestMap's spec), with a note for under it; or nil and why there is none, once that is known.
	local function mapOf(list_, steps, ends)
		if not J.CreateMapCanvas or not J.WORLD_ZONES then return nil end
		local d = pane.data
		local areas, count, best = {}, {}, nil
		for _, a in ipairs(d.places and d.places.areas or {}) do
			if J.WORLD_ZONES[a.zone] then
				table.insert(areas, a)
				count[a.zone] = (count[a.zone] or 0) + 1
				if not best or count[a.zone] > count[best] then best = a.zone end
			end
		end
		-- a quest without any: who takes it back, else what starts it
		local pins, what = {}, nil
		if #areas == 0 and (d.places or d.placesFailed) then
			for i, group in ipairs({ ends, list_ }) do
				if #pins == 0 then
					for _, s in ipairs(group) do if onMap(s) then table.insert(pins, s) what = i == 1 and "who takes it back" or "where it starts" end end
				end
			end
		end
		local spec = { quest = pane.quest.id, steps = steps, areas = areas, clicked = d.places and d.places.clicked, pins = pins, onPin = function (row) pane:OpenSpot(row) end, onZone = function (zone) pane.zone = zone pane:Draw() end, onSize = function () pane:SetLarge(not pane.large) end }
		for _, z in ipairs(J.QuestMapZones(spec)) do if z == pane.zone then spec.zone = z end end -- the player's choice
		if not spec.zone then
			-- the zone of what is left to do, else where most of the work is; of pins the first on the player's continent
			local step = J.QuestNextStep(pane.quest, steps)
			local first
			for _, s in ipairs(pins) do if not first or s.here and not first.here then first = s end end
			spec.zone = step and J.WORLD_ZONES[step.zone] and step.zone or best or first and first.zone
		end
		if not spec.zone then return nil, (d.places or d.placesFailed) and d.src and "No map of a zone to show: this one isn't at a place in the open world." or nil end
		local inside, work
		for _, s in ipairs(steps) do if s.group == "do" then work = true inside = inside or s.inside end end
		return spec, what and (inside and "The work is inside " .. inside .. ". The map shows " .. what .. "." or work and "The game has no area for this one's work. The map shows " .. what .. ".") or nil
	end

	-- The instance a quest is wholly done in, and its one target there, or nil.
	local function dungeonOf(steps)
		local name, what, count = nil, nil, 0
		for _, s in ipairs(steps) do
			if s.group == "do" then
				if not s.inside then return nil end
				name, what, count = name or s.inside, s.what, count + 1
			end
		end
		return name and instanceOf(name), count == 1 and what or nil
	end

	-- The large map takes the whole pane, so that nothing is left to scroll; back at the quest the pane stands where it was.
	function pane:SetLarge(large)
		if large then self.scrolled = scroll:GetVerticalScroll() end
		self.large = large and true or nil
		self:Draw()
		if large then scroll:ScrollToTop() elseif self.scrolled then scroll:SetVerticalScroll(self.scrolled) end
	end

	function pane:Draw()
		local q = self.quest
		setShown(empty, not q)
		setShown(scroll, q ~= nil)
		if not q then return end
		local d = self.data
		local full = math.max(200, scroll:GetWidth() - 6)
		local width, from = full, 0 -- of the column being drawn, and where it starts
		heads:Reset()
		lines:Reset()
		rows:Reset()
		local y = 0
		local function put(fs, gap, x)
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", c, "TOPLEFT", from + (x or 0), -y)
			fs:SetWidth(width - (x or 0))
			y = y + (fs:GetStringHeight() or 12) + (gap or 3)
		end
		local function head(str) y = heads:Put(str, y, width, from) end
		local function line(str) local fs = lines:Get() fs:SetText(str) put(fs, 3) end
		-- a line with an icon: spec = { icon, title, columns (a quest's two icons, L.columnsOf, in place of icon), detail, item, choice, what, lit, click, tip, fold, indent }; what: the step of the map it lights up; fold: a drop-down, open or not; tip: a text, or a function that fills the hover
		local function row(spec)
			local b = rows:Get()
			b.item, b.choice, b.what, b.click, b.tip = spec.item, spec.choice, spec.what, spec.click, spec.tip
			local left = spec.columns and 19 or spec.fold ~= nil and 13 or 0
			setShown(b.caret, spec.fold ~= nil)
			if spec.fold ~= nil then J.SetCaret(b.caret, spec.fold) end
			if spec.columns then
				L.paintColumns(b.check, b.icon, unpack(spec.columns, 1, 4))
			else
				L.paintColumns(b.check, b.icon, nil, false, spec.icon, false)
			end
			b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 3 + left, -3)
			b.title:SetPoint("TOPLEFT", b, "TOPLEFT", 26 + left, -3)
			b.title:SetText(spec.title)
			b.title:SetWidth(width - 30 - left)
			b.detail:SetText(spec.detail or "")
			b.detail:SetWidth(width - 30 - left)
			b.band:SetTexture(1, 0.82, 0, spec.lit and 0.14 or 0)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", c, "TOPLEFT", from, -y)
			local h = math.max(22, 7 + (b.title:GetStringHeight() or 12) + ((spec.detail or "") ~= "" and ((b.detail:GetStringHeight() or 10) + 1) or 0))
			b:SetSize(width, h)
			y = y + h + 1
		end
		-- another quest of its chain or rotation, a click away
		local function member(m)
			row({ columns = { L.columnsOf(m) }, title = (m.id == q.id and "|cffffd200" or "|cffe0e0e0") .. m.name .. "|r", lit = m.id == q.id, click = function () list:Pick(m.id) end })
		end

		local list_, ends = sourceList(), {}
		self.sources = list_
		local steps = J.QuestSteps(q, d.detail, d.places)
		for _, s in ipairs(steps) do if s.group == "end" then table.insert(ends, s) end end
		local inst, target = dungeonOf(steps)
		local spec, note
		if not inst then spec, note = mapOf(list_, steps, ends) end
		if not spec then self.large = nil end
		local large = self.large
		-- the quest at the left, its map at the right; the whole width where there is none, once that is known
		local beside = not large and (inst or spec or not (d.places or d.placesFailed)) and true or false
		local half = math.floor(full * 0.54) -- the left column, at the top and further down
		if beside then width = half end

		title:SetText(q.name)
		title:SetTextColor(L.nameColor(q))
		local mark, markGrey, markDim = L.iconOf(q)
		badge.icon:SetTexture(mark or "Interface\\GossipFrame\\DailyQuestIcon")
		badge.icon:SetDesaturated(markGrey or not mark)
		badge.icon:SetAlpha(markDim and 0.5 or 1)
		put(title, 3, 44)
		local bits = {}
		local level = q.level and q.level > 0 and q.level or q.minLevel
		if level and level > 0 then table.insert(bits, "Level " .. level .. ((q.minLevel or 0) > 0 and q.minLevel < level and (" (from " .. q.minLevel .. ")") or "")) end
		for _, tag in ipairs(L.tagsOf(q)) do table.insert(bits, tag) end
		local who = L.whoOf(q)
		if who then table.insert(bits, who) end
		local stages = L.stagesOf(q)
		if stages then table.insert(bits, "|cffc299ff" .. stages .. "|r") end
		sub:SetText(table.concat(bits, ", "))
		sub:SetTextColor(0.8, 0.74, 0.6)
		put(sub, 4, 44)
		y = math.max(y, 42)
		local function objectives()
			head("OBJECTIVES")
			if not d.detail then line(d.detailFailed and "The objectives couldn't be loaded." or "|cff9d9d9dLoading...|r") return end
			if d.detail.objectives ~= "" then line(d.detail.objectives) end
			local any = false
			-- a target with a page of its own opens it, and so does what one boss alone drops; any other work inside an instance opens the instance's map
			local pages = {}
			for _, k in ipairs(d.detail.kills) do pages["K" .. k.target] = k end
			for _, it in ipairs(d.detail.items) do pages["I" .. it.item] = it end
			for _, s in ipairs(steps) do
				if s.group == "do" then
					any = true
					local target = pages[s.what]
					local page = target and target.page
					local title, detail = s.title, s.detail
					if page and s.item then
						detail = "Dropped by " .. LINK .. target.giver .. "|r" .. (detail and (". " .. detail) or "")
					elseif page then
						local first, last = title:find(target.name, 1, true)
						if first then title = title:sub(1, first - 1) .. LINK .. target.name .. "|r" .. title:sub(last + 1) end
					end
					local tip, click = page and page.tip, page and page.open
					if not page and s.inside then tip, click = linkOf(s) end
					row({ icon = s.icon, title = title, detail = detail, item = s.item, what = s.placed and s.what or nil, tip = tip, click = click })
				end
			end
			if not any and d.detail.objectives == "" then line("|cff9d9d9dNone: turning it in is enough.|r") end
		end
		setShown(state, not large)
		setShown(dungeon, inst and not large)
		local home = list.heading == "search" and q.note or nil
		setShown(toZone, home ~= nil and not large)
		noMap:Hide()
		if questMap and not spec then questMap:Hide() end
		if spec and not questMap then
			questMap = J.CreateQuestMap(c)
			self.questMap = questMap
		end
		if large then
			versions:Reset()
			-- as wide as leaves room for the objectives, so that nothing scrolls
			local top, wide = y + 4, full
			for pass = 1, 2 do
				spec.left = math.floor((full - wide) / 2)
				y = questMap:Draw(spec, wide, top)
				objectives()
				local over = y + 8 - scroll:GetHeight()
				if pass == 2 or over <= 0 then break end
				wide = math.max(340, full - math.ceil(over * 1.5))
				heads:Reset()
				lines:Reset()
				rows:Reset()
			end
			scroll:SetContentHeight(y + 8)
			return
		end

		local status, color = L.statusOf(q, list.view)
		state:SetText(status)
		state:SetTextColor(color[1], color[2], color[3])
		put(state, 3)
		if home then
			toZone:SetText("Show in " .. home)
			toZone:SetWidth(math.min(width, 230))
			toZone:ClearAllPoints()
			toZone:SetPoint("TOPLEFT", c, "TOPLEFT", from, -y - 1)
			y = y + 27
		end
		local why = d.src and (d.src.unobtainable or d.src.why)
		if why and why ~= status and not (q.reset and q.reset.cover) then line("|cffff8060" .. why .. ".|r") end
		-- who has it, and what else to know
		local function some(name, all)
			if #all == 0 then return end
			head(name)
			local most = beside and not self.allNotes and #all > MOST_NOTES + 1 and MOST_NOTES or #all
			for i = 1, most do line(all[i]) end
			if most < #all then row({ title = "|cffffd200+" .. (#all - most) .. " more|r", click = function () self.allNotes = true self:Draw() end }) end
		end
		if q.reset and not q.reset.own then some(q.reset.weekly and "THIS WEEK" or "TODAY", L.resetLines(q)) end
		some("PROGRESS", L.notesOf(q, list.view))

		if beside then
			local left, below = half + 12, 0
			local wide = full - left
			if inst then
				local high = math.floor(wide * 2 / 3)
				dungeon.inst, dungeon.what = inst, target
				dungeon:ClearAllPoints()
				dungeon:SetPoint("TOPLEFT", c, "TOPLEFT", left, 0)
				dungeon:SetSize(wide, high)
				J.SetInstanceArt(dungeon.art, inst, wide, high)
				dungeon.name:SetText(inst.name)
				dungeon.hint:SetText(J.HasInstanceMap(inst) and "Click to open its map" or "Click to open its page")
				below = high + 6
			elseif spec then
				spec.small, spec.left, spec.full = true, left, full
				below = questMap:Draw(spec, wide, 0)
				local zones = J.QuestMapZones(spec)
				local caption = "|cffd8c890" .. J.WORLD_ZONES[spec.zone].name .. (#zones > 1 and ", and " .. (#zones - 1) .. " more zone" .. (#zones > 2 and "s" or "") or "") .. "|r" .. (note and "\n" .. note or "")
				noMap:SetText(caption)
				noMap:ClearAllPoints()
				noMap:SetPoint("TOPLEFT", c, "TOPLEFT", left, -(below - 4))
				noMap:SetWidth(wide)
				noMap:Show()
				below = below + noMap:GetStringHeight()
			end
			y, width = math.max(y, below), full
		elseif note then
			noMap:SetText(note)
			put(noMap, 5)
			noMap:Show()
		end
		y = drawVersions(q, width, y + 2)

		-- a source or a turn-in: a click opens it on Exploration, or on the map of the instance it is in
		local function spot(s)
			local tip, click = linkOf(s)
			row({ icon = s.icon, title = s.title, detail = s.detail, item = s.item, tip = tip or not s.item and s.placed and "It isn't at a place on a map." or nil, click = click })
		end
		-- two columns: what starts it and what to do, and beside them who takes it back and what it gives
		local top = y
		width = half
		head(#list_ > 1 and "SOURCES" or "SOURCE")
		if #list_ == 0 then line(d.src and "|cff9d9d9dNothing is known to give it.|r" or "|cff9d9d9dLoading...|r") end
		-- what gives the item that starts it: grouped, as everywhere (CoreSources.lua)
		local grouped = d.src and d.src.item and d.near and #d.near > 0
		local function groups()
			self.folds = self.folds or {}
			for _, l in ipairs(J.SourceLines(J.GroupSources(d.near, "I", d.src.item), self.folds, function () self:Draw() end)) do
				if l.head then
					row({ icon = l.icon, title = l.text .. "  |cffb0b0b0" .. l.side .. "|r", fold = l.fold, click = l.click })
				elseif l.more then
					row({ title = "|cffffd200" .. l.text .. "|r", click = l.click })
				else
					row({ icon = l.icon, title = l.text, detail = l.detail and l.side and l.detail .. " - " .. l.side or l.detail or l.side, tip = l.tip, click = l.click })
				end
			end
			grouped = false
		end
		for _, s in ipairs(list_) do
			if not s.drop then spot(s) elseif grouped then groups() elseif not d.near or #d.near == 0 then spot(s) end
		end
		objectives()
		local bottom = y
		y, from, width = top, half + 12, full - half - 12
		if #ends > 0 then
			head("TURN IN")
			for _, s in ipairs(ends) do spot(s) end
		end

		-- what it gives
		local pay = L.payText(q)
		if pay ~= "" or #q.rewards + #q.choices > 0 then
			head("REWARDS")
			if pay ~= "" then line(pay) end
			local function reward(it, choice)
				local name, _, quality = GetItemInfo(it.id)
				if not name then J.QueryItem(it.id) end -- ITEM_INFO draws the pane again
				local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
				row({ icon = J.ItemIcon(it.id), title = (color and color.hex or "|cffffffff") .. (name or "Loading...") .. "|r" .. ((it.n or 1) > 1 and (" x" .. it.n) or ""), item = it.id, choice = choice,
					click = function () J.HandleItemClick(it.id, GetItemInfo(it.id), select(3, GetItemInfo(it.id))) end })
			end
			for _, it in ipairs(q.rewards) do reward(it) end
			if #q.choices > 1 then line("|cffc8c8c8" .. (#q.rewards > 0 and "And choose one" or "Choose one") .. "|r") end
			for _, it in ipairs(q.choices) do reward(it, #q.choices > 1) end
		end

		y, from, width = math.max(y, bottom), 0, full

		-- its rotation, and its chain
		if q.reset and q.reset.set then
			head("ROTATION")
			line("|cffc8c8c8" .. L.oneOf(q) .. ".|r")
			for _, m in ipairs(list.all or {}) do if m.reset and m.reset.set == q.reset.set then member(m) end end
		end
		local members = {}
		if q.group then
			for _, m in ipairs(list.all or {}) do if m.group == q.group then table.insert(members, m) end end
		end
		if q.group or q.leadsTo then
			head("CHAIN")
			if q.group then line("|cffffd200" .. (q.chainName or q.name) .. "|r") end
			if (q.steps or 0) > 1 then line("|cffc8c8c8Part " .. ((q.step or 0) + 1) .. " of " .. q.steps .. "|r") end
			local startHere = false
			for _, m in ipairs(members) do if q.start and m.id == q.start.id then startHere = true end end
			if q.start and not startHere then line("|cffc8c8c8" .. L.chainText(q) .. "|r") end
			if q.leadsTo then line("|cffc8c8c8Leads to " .. q.leadsTo.name .. "|r") end
			for _, m in ipairs(#members > 1 and members or {}) do member(m) end
		end

		scroll:SetContentHeight(y + 8)
	end

	-- Shows a quest, or nothing. The same one again only gets the new state of it.
	function pane:Show(q)
		if not q then
			self.quest = nil
			self:Draw()
			return
		end
		local again = self.quest and self.quest.id == q.id
		self.quest = q
		if not again then
			self.data, self.zone, self.large, self.scrolled, self.allNotes = {}, nil, nil, nil, nil
			if self.folds then self.folds.all = nil end
			scroll:ScrollToTop()
		end
		local d = self.data
		local function got(key, failed)
			return function (value)
				if self.data ~= d then return end
				if value then d[key] = value elseif not d[key] then d[failed] = true end
				self:Draw()
			end
		end
		self:Draw()
		if not d.detail then J.LoadQuestDetail(q.id, got("detail", "detailFailed")) end
		if not d.places then J.LoadQuestPlaces(q.id, got("places", "placesFailed")) end
		loadSource(q.id, function (src)
			got("src", "failed")(src)
			if src and src.item and not d.drops and self.data == d then
				J.LoadItemSources(src.item, got("drops", "dropsFailed"))
				J.LoadSourcesNear("I", src.item, got("near", "nearFailed"))
			end
		end)
	end
	J.On("ITEM_INFO", function () if pane.quest and host:IsVisible() then pane:Draw() end end)
	pane:Draw()
	return pane
end

-----------------------------------------
-- the list

-- J.CreateQuestLog(listHost, paneHost): list:Render(quests, all), list.view, list:Reset(), list:ScrollTo(id), list.highlight as J.CreateQuestList's; list.heading is the heading shown (its sections' open state is its own); list.reveal is a quest whose section and chain the next Render opens; list.open is the quest the player picked, list.shown the one the pane shows (the first worth doing when none is picked), list:Pick(id) picks one, list.pane is the pane.
function J.CreateQuestLog(listHost, paneHost)
	local list = {}
	local scroll = J.CreateScrollArea(listHost)
	scroll:SetPoint("TOPLEFT", listHost, "TOPLEFT", 6, -6)
	scroll:SetPoint("BOTTOMRIGHT", listHost, "BOTTOMRIGHT", -26, 6)
	scroll:SetScript("OnMouseWheel", function (self, delta)
		local max = math.max(0, self.content:GetHeight() - self:GetHeight())
		self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 60)))
	end)
	list.scroll = scroll
	list.pane = createPane(paneHost, list)
	local c = scroll.content
	local rows = J.CreatePool(function () return makeRow(c, list) end)
	local groups = J.CreatePool(function () return makeGroup(c, list) end)
	local hubs = J.CreatePool(function () return makeHub(c, list) end)
	list.rows = rows
	local measure = text(c, "GameFontHighlightSmall")
	measure:Hide()

	local function paint(r)
		local id = r.quest.id
		if id == list.shown and not r.crumb then r.band:SetTexture(1, 0.82, 0, 0.22) else r.band:SetTexture(1, 1, 1, 0.04) end
	end

	local function find(id)
		for _, q in ipairs(list.all or {}) do if q.id == id then return q end end
	end

	function list:Reset()
		self.open, self.highlight, self.shown = nil, nil, nil
		scroll:ScrollToTop()
	end

	function list:ScrollTo(id)
		local y = self.rowY and self.rowY[id]
		if not y then return false end
		scroll:SetVerticalScroll(math.max(0, math.min(math.max(0, c:GetHeight() - scroll:GetHeight()), y - 40)))
		return true
	end

	function list:Pick(id)
		self.open, self.shown = id, id
		if not (self.rowY and self.rowY[id]) and find(id) then -- picked in the pane, and its chain is closed
			self.reveal = id
			self:Render(self.quests, self.all)
			self:ScrollTo(id)
			return
		end
		for i = 1, rows.used do paint(rows.items[i]) end
		self.pane:Show(find(id))
	end

	-- Another version of a quest: here when this heading lists it, else under its own.
	function list:PickVersion(id)
		if find(id) then self:Pick(id) elseif Journal.OpenQuest then Journal.OpenQuest(id) end
	end

	function list:Render(quests, all)
		self.quests = quests or {}
		self.all = all or self.quests
		rows:Reset()
		groups:Reset()
		hubs:Reset()
		self.rowY = {}
		-- the quest the pane shows: the one picked, else the one it showed, else the first worth doing
		local wanted = self.open or self.shown
		local shown = wanted and find(wanted) or nil
		if not shown then
			local best = 9
			for _, q in ipairs(self.quests) do
				local rank = (q.state == Q.COMPLETE and 1) or (q.state == Q.ACTIVE and 2) or (q.state == Q.AVAILABLE and not L.doneBefore(q) and 3) or (not L.memberDone(q) and q.state ~= Q.MISSED and 4) or 5
				if rank < best then best, shown = rank, q end
			end
		end
		self.shown = shown and shown.id or nil

		local full = math.max(200, scroll:GetWidth() - 6)
		local y = 0

		local function place(q, x, crumb)
			local r = rows:Get()
			local width = full - x
			r.quest, r.crumb = q, crumb
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", c, "TOPLEFT", x, -y)
			r:SetWidth(width)
			self.rowY[q.id] = self.rowY[q.id] or y
			paint(r)
			local side, right = "", 24
			local who = q.reset and not q.reset.own and L.whoDid(q, width - NAME_X - 6, measure) or ""
			local lift = who ~= "" and 7 or 0
			r:SetHeight(who ~= "" and TALL or ROW)
			r:SetLift(lift)
			if q.reset and q.reset.cover then
				who, lift = "|cff7fae7fCovered by " .. q.reset.cover .. "|r", 7
				r:SetHeight(TALL)
				r:SetLift(lift)
			end
			r.who:SetText(who)
			r.who:SetWidth(width - NAME_X - 6)
			if crumb then
				L.paintColumns(r.check, r.icon, L.crumbColumns(q))
				r.level:SetText("")
				r.name:SetText(q.name)
				r.name:SetTextColor(0.75, 0.75, 0.75)
				r.source:SetTexture(kindIcon(q))
				side = "|cff9d9d9dBreadcrumb|r"
			else
				L.paintColumns(r.check, r.icon, L.columnsOf(q))
				local level = q.level and q.level > 0 and q.level or q.minLevel or 0
				local color = GetQuestDifficultyColor and GetQuestDifficultyColor(level) or { r = 1, g = 0.82, b = 0 }
				r.level:SetText(level > 0 and level or "")
				r.level:SetTextColor(color.r, color.g, color.b)
				r.name:SetText(q.name)
				local gray = L.memberDone(q)
				if q.reset then gray = q.state == Q.DONE or q.reset.cover ~= nil end -- another character's doing leaves it to do here
				if gray then r.name:SetTextColor(0.55, 0.55, 0.55) else r.name:SetTextColor(L.nameColor(q)) end
				r.source:SetTexture(kindIcon(q))
				side = L.sideText(q)
			end
			r.side:SetText(side)
			r.side:ClearAllPoints()
			r.side:SetPoint("RIGHT", r, "RIGHT", -right, lift)
			if side ~= "" then right = right + (r.side:GetStringWidth() or 0) + 5 end
			right = r:SetMarks(not crumb and q or nil, right, lift)
			r.name:SetWidth(math.max(40, width - NAME_X - right))
			y = y + (who ~= "" and TALL or ROW) + GAP
		end

		local function hub(key, name, note)
			local h = hubs:Get()
			h.key, h.open = key, L.sectionOpen(key)
			J.SetCaret(h.toggle, h.open)
			y = y + (y > 0 and 4 or 0)
			h:ClearAllPoints()
			h:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -y)
			h:SetWidth(full)
			h.name:SetText(name)
			h.count:SetText(note or "")
			h.name:SetWidth(math.max(40, full - 34 - (h.count:GetStringWidth() or 0)))
			y = y + 21
			return h.open
		end

		local function chain(item)
			local first, members = item.quests[1], {}
			for _, m in ipairs(item.crumbs) do table.insert(members, m) end
			for _, m in ipairs(item.quests) do table.insert(members, m) end
			local open = L.groupOpen(item.group)
			local g = groups:Get()
			g.key, g.open, g.chain, g.done, g.total = item.group, open, first.chainName or first.name, item.done, item.total
			local startHere = false
			for _, m in ipairs(item.quests) do if first.start and m.id == first.start.id then startHere = true end end
			g.startsAt = first.start and not startHere and L.chainText(first) or nil
			g:ClearAllPoints()
			g:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -y)
			g:SetWidth(full)
			J.SetCaret(g.toggle, open)
			L.paintColumns(g.check, g.icon, L.chainColumns(item))
			-- a square per quest, or the numbers for a long chain
			local pips, right = item.total <= MAX_PIPS, 6
			for i = 1, math.max(#g.pips, pips and item.total or 0) do
				local p = g.pips[i]
				if pips and i <= item.total then
					if not p then
						p = g:CreateTexture(nil, "ARTWORK")
						p:SetSize(6, 6)
						g.pips[i] = p
					end
					local k = item.total - i
					p:ClearAllPoints()
					p:SetPoint("RIGHT", g, "RIGHT", -8 - k * 8, 0)
					if i <= item.done then p:SetTexture(0.44, 0.78, 0.32, 1) else p:SetTexture(0.42, 0.36, 0.24, 1) end
					p:Show()
				elseif p then
					p:Hide()
				end
			end
			if pips then
				g.count:SetText("")
				right = 14 + item.total * 8
			else
				g.count:SetText(item.done .. "/" .. item.total)
				right = 14 + (g.count:GetStringWidth() or 30)
			end
			g.name:SetText(g.chain)
			g.name:SetWidth(math.max(40, full - NAME_X - right))
			y = y + ROW + GAP
			if open then
				for _, m in ipairs(members) do if m.crumb then place(m.crumb, INDENT, true) else place(m, INDENT) end end
			end
		end

		-- the sections: Chains, then a rotation with two or more quests here, or the place a quest comes from
		local inSet, givers = {}, {}
		for _, q in ipairs(self.all) do
			local set = q.reset and q.reset.set
			if set then
				inSet[set] = (inSet[set] or 0) + 1
				if givers[set] == nil then givers[set] = q.giver or "" elseif givers[set] ~= q.giver then givers[set] = "" end
			end
		end
		local function sectionOf(q)
			local set = q.reset and q.reset.set
			if not set or inSet[set] < 2 then return hubOf(q), hubOf(q) end
			local name = L.oneOf(q)
			return "set " .. set, givers[set] ~= "" and (givers[set] .. ": " .. name:sub(1, 1):lower() .. name:sub(2)) or name, true
		end
		local function keyOf(section) return tostring(self.heading or 0) .. ":" .. section end
		local chains, sections, order = {}, {}, {}
		for _, item in ipairs(L.buildItems(self.quests, self.all)) do
			if item.quest then
				local section, name, rotation = sectionOf(item.quest)
				if not sections[section] then
					sections[section] = { name = name, rotation = rotation, quests = {}, at = #order }
					table.insert(order, section)
				end
				table.insert(sections[section].quests, item.quest)
			else
				table.insert(chains, item)
			end
		end
		local reveal = self.reveal
		self.reveal = nil
		if reveal then
			for _, item in ipairs(chains) do
				for _, list_ in ipairs({ item.quests, item.crumbs }) do
					for _, m in ipairs(list_) do
						if (m.crumb and m.crumb.id or m.id) == reveal then
							L.setGroupOpen(item.group, true)
							L.setSectionOpen(keyOf("Chains"), true)
						end
					end
				end
			end
			for section, s in pairs(sections) do
				for _, q in ipairs(s.quests) do if q.id == reveal then L.setSectionOpen(keyOf(section), true) end end
			end
		end
		if #chains > 0 and hub(keyOf("Chains"), "Chains", #chains .. (#chains == 1 and " chain" or " chains")) then
			for _, item in ipairs(chains) do chain(item) end
		end
		table.sort(order, function (a, b)
			local la, lb = LAST[a] or 0, LAST[b] or 0
			if la ~= lb then return la < lb end
			return sections[a].at < sections[b].at
		end)
		for _, section in ipairs(order) do
			local s, done = sections[section], 0
			for _, q in ipairs(s.quests) do if L.memberDone(q) then done = done + 1 end end
			local note = done .. "/" .. #s.quests
			if s.rotation then note = done > 0 and "|cff40ff40Done|r" or "" end
			if hub(keyOf(section), s.name, note) then
				for _, q in ipairs(s.quests) do place(q, 0) end
			end
		end
		scroll:SetContentHeight(y + 4)
		self.pane:Show(shown)
	end

	return list
end
