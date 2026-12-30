-- Tofu Worldview fork: the Who page (Character tab, claude/cj/character.md): the game's /who with columns that sort, and what can be done with somebody it finds (Chris, 2026-12-29). The client's own functions.
--
-- The game's social window opens by itself at every answer (WhoList_Update shows it), and short answers go to the chat instead. While this page is open, or an answer to it is on its way, the window doesn't hear them and every answer comes as a list; afterwards both are as before, so /who typed elsewhere works as always.

local J = Journal

local WAIT = 8 -- seconds for an answer; the server ignores questions asked too fast

local panel, people, box, total
local waiting, asked, taken = false, 0, false
local HINT = "Type a name, a class, a zone, or levels such as 10-20, and press Search."
local message = HINT
local over = false -- the Journal was closed since the last search: what the client still holds of it is not listed

local function take()
	if taken then return end
	taken = true
	if FriendsFrame then FriendsFrame:UnregisterEvent("WHO_LIST_UPDATE") end
	SetWhoToUI(1)
end

local function giveBack()
	if not taken or waiting or (panel and panel:IsVisible()) then return end
	taken = false
	if FriendsFrame then FriendsFrame:RegisterEvent("WHO_LIST_UPDATE") end
	SetWhoToUI(0)
end

local function draw()
	if panel and panel:IsVisible() then people.Draw() end
end

local function search(text)
	box:SetText(text)
	box:ClearFocus()
	take()
	waiting, asked, over = true, asked + 1, false
	local mine = asked
	SendWho(text)
	J.After(WAIT, function ()
		if not waiting or mine ~= asked then return end
		waiting = false
		message = "The server didn't answer. Wait a few seconds and search again."
		draw()
		giveBack()
	end)
	draw()
end

local function rows()
	if over then return {}, HINT end
	if waiting then return {}, "Searching..." end
	local out = {}
	for i = 1, GetNumWhoResults() or 0 do
		local name, guild, level, race, classText, zone, class = GetWhoInfo(i)
		if name then table.insert(out, { name = name, guild = guild or "", level = level, race = race, classText = classText, zone = zone, class = class }) end
	end
	return out, message
end

local function build(p)
	panel = p
	local bar = CreateFrame("Frame", nil, p)
	bar:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
	bar:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
	bar:SetHeight(30)
	box = J.CreateEditBox(bar, 360) -- own: it asks the server on Enter alone, never while typing
	box:SetPoint("LEFT", bar, "LEFT", 12, 0)
	box:SetScript("OnEnterPressed", function (self) search(self:GetText() or "") end)
	J.SetTooltip(box, function (tip)
		tip:AddLine("What to search for")
		tip:AddLine("A word looks in names, guilds, classes, races, and zones. Two numbers are levels: 10-20.", 1, 1, 1, true)
		tip:AddLine("To look in one place only: n-\"name\", g-\"guild\", c-\"class\", r-\"race\", z-\"zone\".", 1, 1, 1, true)
	end, "ANCHOR_BOTTOMRIGHT")
	local go = J.CreateButton(bar, SEARCH or "Search", 90, 22)
	go:SetPoint("LEFT", box, "RIGHT", 8, 0)
	go:SetScript("OnClick", function () search(box:GetText() or "") end)
	local near = J.CreateButton(bar, "Near My Level Here", 150, 22)
	near:SetPoint("LEFT", go, "RIGHT", 4, 0)
	near:SetScript("OnClick", function () search(WhoFrame_GetDefaultWhoCommand()) end)
	total = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	total:SetPoint("RIGHT", bar, "RIGHT", -8, 0)

	local below = CreateFrame("Frame", nil, p)
	below:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, 0)
	below:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
	people = J.CreatePeople(below, {
		hint = "Click somebody for what you can do.",
		rows = rows,
		card = function (q)
			return { name = q.name, class = q.class, sub = "Level " .. (q.level or 0) .. " " .. (q.race or "") .. " " .. (q.classText or ""),
				lines = { { "Guild", q.guild }, { "Zone", q.zone } }, actions = J.PersonActions(q.name, { online = true, guilded = q.guild ~= "" }) }
		end,
		columns = {
			{ key = "name", name = "Name", left = 4, width = 140, text = function (q) return J.PersonColored(q.name, q.class) end, value = function (q) return q.name end },
			{ key = "level", name = "Level", left = 148, width = 40, first = "down", text = function (q) return q.level end, value = function (q) return q.level end },
			{ key = "class", name = "Class", left = 194, width = 100, text = function (q) return q.classText end, value = function (q) return q.classText end },
			{ key = "race", name = "Race", left = 298, width = 90, text = function (q) return q.race end, value = function (q) return q.race end },
			{ key = "guild", name = "Guild", left = 392, width = 200, text = function (q) return q.guild end, value = function (q) return q.guild ~= "" and q.guild or nil end },
			{ key = "zone", name = "Zone", left = 596, width = 220, text = function (q) return q.zone end, value = function (q) return q.zone end },
		},
	})
	local list = people.Draw
	function people.Draw()
		local shown, all = GetNumWhoResults()
		shown, all = over and 0 or shown or 0, over and 0 or all or 0
		total:SetText(waiting and "" or all > shown and J.Number(all) .. " found, the first " .. J.Number(shown) .. " listed" or shown > 0 and J.Number(shown) .. " found" or "")
		list()
	end
	J.On("START_OVER", function ()
		over = true
		box:SetText("")
		box:ClearFocus()
	end)
	J.RegisterPlace("who", { get = function () return { person = people.picked, name = people.picked } end, set = function (p) people.Pick(p.person) end })
	J.Who = { people = people, box = box, search = search, total = total } -- for the tests
	p:HookScript("OnShow", function () take() draw() end)
	p:HookScript("OnHide", giveBack)
end

local events = CreateFrame("Frame")
events:RegisterEvent("WHO_LIST_UPDATE")
events:SetScript("OnEvent", function ()
	if not taken then return end
	waiting = false
	message = "Nobody found."
	draw()
	giveBack()
end)

Journal.TofuTab("who", { enabled = true, icon = "Interface\\Icons\\INV_Misc_Spyglass_03", build = build })
