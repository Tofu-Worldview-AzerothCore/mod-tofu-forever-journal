-- Tofu Worldview fork: Equipment's Titles view (Chris, 2026-12-31): this character's five newest titles over its favorites, to put one on without leaving the page. Every title is on Accomplishments, Titles, where favorites are chosen too.
--
-- One line a title: icon, the character's name with it, the day it was earned, and a box that puts it on. The one in use is green, and stands on top by itself when it is neither new nor a favorite. A click on a title opens it in place: where it comes from, and the button that makes it a favorite or takes it out. Favorites are the account's (J.TogglePin, kind "titles"); those this character lacks are only counted.
--
-- No server side of its own: the titles are J.Titles' (TofuTitles.lua). TofuTryGear.lua has the switch and gives the view its room.

local J = Journal
local T = J.Titles
local PINS = "titles"
local RECENT = 5
local ROW, IN, DEEP = 26, 24, 38
local EARNED, EQUIP = 66, 0 -- how far a column's right edge is from the row's
local WIDE_DATE, WIDE = 84, 60

local opened, turned, closed = {}, {}, {} -- the titles opened, by section and id; what was closed inside them; and the sections closed
J.On("START_OVER", function () for _, t in ipairs({ opened, turned, closed }) do wipe(t) end end)

-- What the view lists: the sections with their titles, and how many favorites this character lacks.
local function read()
	local held, recent, favorites, worn, others = {}, {}, {}, nil, 0
	for _, t in ipairs(T.Data().list) do
		local favorite = J.IsPinned(PINS, t.id)
		if t.doneHere then
			held[t.id] = true
			if t.mine and t.mine.date > 0 then table.insert(recent, t) end
			if favorite then table.insert(favorites, t) end -- the list is by name
			if t.bit == T.Worn() then worn = t end
		elseif favorite then
			others = others + 1
		end
	end
	table.sort(recent, function (a, b)
		if a.mine.date ~= b.mine.date then return a.mine.date > b.mine.date end
		return a.id > b.id
	end)
	for i = #recent, RECENT + 1, -1 do recent[i] = nil end
	local sections = {
		{ key = "recent", name = "Recent", list = recent, empty = "The next title you earn shows here." },
		{ key = "favorites", name = "Favorites", list = favorites, empty = "No favorites yet. Click a title above and press Favorite, or choose from all your titles with the button below." },
	}
	local listed = worn == nil or J.IsPinned(PINS, worn.id)
	for _, t in ipairs(recent) do listed = listed or t == worn end
	if not listed then table.insert(sections, 1, { key = "worn", name = "Equipped", list = { worn } }) end
	return sections, others
end

local function makeRow(parent, redraw)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(ROW)
	J.CreateEntryRow(b)
	b.earned = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.earned:SetPoint("CENTER", b, "RIGHT", -EARNED - WIDE_DATE / 2, 0)
	local box = T.CreateWearBox(b)
	box:SetSize(20, 20)
	box:SetPoint("CENTER", b, "RIGHT", -EQUIP - WIDE / 2, 0)
	J.CreateHighlight(b, 0.2)
	b:SetScript("OnClick", function (self)
		PlaySound("igMainMenuOptionCheckBoxOn")
		opened[self.key] = not opened[self.key] or nil
		redraw()
	end)
	J.SetTooltip(b, function (tip, self)
		tip:AddLine(self.entry.text, 1, 0.82, 0)
		tip:AddLine(opened[self.key] and "Click to close it." or "Click to see where it comes from, or to change your favorites.", 0.6, 0.8, 1, true)
	end)
	return b
end

-- The view, hidden until its page shows it; it draws itself then.
function J.CreateTitleView(parent)
	local view = CreateFrame("Frame", nil, parent)
	view:Hide()
	local function redraw() if view:IsVisible() then view.Draw() end end
	local heads = J.CreateColumnHeads(view, J.CreateOrder({
		{ key = "title", name = "Title", left = 30, width = 120, tip = "Your newest titles and your favorites. Click one to open it." },
		{ key = "earned", name = "Earned", right = EARNED, width = WIDE_DATE, center = true, tip = "When this character earned it. Some titles from quests have no date." },
		{ key = "equip", name = "Equip", right = EQUIP, width = WIDE, center = true, tip = "Tick a title to wear it, and untick it to wear none." },
	}), redraw)
	heads:SetPoint("TOPLEFT", view, "TOPLEFT", 8, 0)
	heads:SetPoint("TOPRIGHT", view, "TOPRIGHT", -36, 0) -- where the rows end, left of the scroll bar
	local host = CreateFrame("Frame", nil, view)
	host:SetPoint("TOPLEFT", heads, "BOTTOMLEFT", -8, -2)
	host:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", 0, 32)
	local d = J.CreateDetailPanel(host, { folds = function () return turned end, redraw = redraw })
	J.CreatePanelRows(d, { page = "trygear", redraw = redraw })
	local rows = d.Pool(function () return makeRow(d.content, redraw) end)
	local bars = d.Pool(function ()
		return J.CreateSectionBar(d.content, function (bar)
			closed[bar.key] = not closed[bar.key] or nil
			redraw()
		end)
	end)
	local buttons = d.Pool(function ()
		local b = J.CreateButton(d.content, "Favorite", 90, 22)
		b:SetScript("OnClick", function (self) J.TogglePin(PINS, self.id) end)
		J.SetTooltip(b, function (tip, self)
			local on = J.IsPinned(PINS, self.id)
			tip:AddLine(on and "Unfavorite" or "Favorite")
			tip:AddLine(on and "Takes it out of Favorites, here and on Accomplishments, Titles, for all your characters." or "Keeps it in Favorites, here and on Accomplishments, Titles, for all your characters that have it.", 1, 1, 1, true)
		end, "ANCHOR_TOP")
		return b
	end)
	local choose = J.CreateButton(view, "Choose Favorites", 150, 24)
	choose:SetPoint("BOTTOM", view, "BOTTOM", 0, 2)
	choose:SetScript("OnClick", function () J.OpenSection("titles") end)
	J.SetTooltip(choose, function (tip)
		tip:AddLine("Choose Favorites")
		tip:AddLine("Opens Accomplishments, Titles. Click the star of a title there and it appears here, on every character that has it.", 1, 1, 1, true)
	end, "ANCHOR_TOP")

	local failed = false
	local function drawTitle(section, t)
		local b = rows:Get()
		b.entry, b.key = t, section.key .. "/" .. t.id
		b:SetWidth(d.width)
		b:Fill({ icon = T.Icon(t), name = t.text, color = { 1, 1, 1 } })
		b.check:SetSize(20, 20)
		b.name:SetPoint("TOPLEFT", b, "TOPLEFT", 30, -6)
		b.earned:SetText(t.mine and J.FormatDate(t.mine.date) or "|cff808080-|r")
		b.DrawWorn(t)
		d.Put(b, 0, ROW)
		if not opened[b.key] then return end
		if d.Fold(b.key, "Sources", nil, IN) then
			local o = T.SourceRow(t)
			o.indent = DEEP
			d.Row(o)
		end
		d.Gap(4)
		local button = buttons:Get()
		button.id = t.id
		button:SetText(J.IsPinned(PINS, t.id) and "Unfavorite" or "Favorite")
		d.Put(button, DEEP, 22)
		d.Gap(10)
	end

	function view.Draw()
		heads.Draw()
		d.Begin()
		if not T.Data() then
			d.Line(failed and "Your titles couldn't be loaded." or J.LoadingText(), 0.6, 0.6, 0.6)
			d.End()
			return
		end
		local sections, others = read()
		for _, s in ipairs(sections) do
			local bar = bars:Get()
			bar.key = s.key
			bar:SetWidth(d.width)
			bar:Set(s.name, J.Number(#s.list), not closed[s.key])
			d.Put(bar, 0, J.SECTION_BAR + 2)
			if not closed[s.key] then
				for _, t in ipairs(s.list) do drawTitle(s, t) end
				if #s.list == 0 then d.Note(s.empty) end
				if s.key == "favorites" and others > 0 then d.Note(J.Number(others) .. (others == 1 and " more favorite isn't" or " more favorites aren't") .. " earned by this character.") end
			end
			d.Gap(4)
		end
		d.End()
	end

	local function load()
		if J.ServerStatus() then return end
		T.Load(function (answer)
			failed = not answer
			redraw()
		end)
	end
	view:SetScript("OnShow", function () redraw() load() end)
	J.On("READY", function () if view:IsVisible() then load() end end)
	J.On("TITLE_WORN", redraw)
	J.On("COLLECTION_PINS", function (kind) if kind == PINS then redraw() end end)
	d.area:HookScript("OnSizeChanged", redraw)
	local events = CreateFrame("Frame", nil, view)
	events:RegisterEvent("KNOWN_TITLES_UPDATE")
	events:SetScript("OnEvent", function () if view:IsVisible() then J.Debounce("tofu-title-view", 1.0, function () if view:IsVisible() then load() end end) end end)
	return view
end
