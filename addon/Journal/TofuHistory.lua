-- Tofu Worldview fork: the Journal's Back and Forward buttons and the pages they go through (Chris, 2026-12-26 and 2026-12-29).
--
-- A step is a click that opens something else: another tab or sub-tab, a tab, category, or entry inside a page, or a link. A setting is none: Viewing, Filter, Organize, sorting, a search, the difficulty, how a map or a model is shown, and what is folded. Back and Forward never change a setting.
--
-- J.Step(run, ...) calls run(...) for a click and keeps what was open before when something else is open after it. Core's controls do that by themselves: J.CreateTab, J.CreateRail, the list of J.CreateCatalogPage (page.Pick), J.CreateListHead, and J.Show. A page wraps the clicks on controls of its own. A link that opens an entry only later, or through another page's function, calls J.RememberPlace(key) before it opens it.
--
-- What is open on a page is what it says through J.RegisterPlace(key, spec):
--   get()       a table of plain values, or nil; name is what the buttons' hovers call it. Settings stay out of it, or in it only for set and same
--   set(pick)   opens it again, right after the page is shown
--   same(a, b)  whether two of them are the same thing, for a page whose picks hold more than what is open (all values equal without it). A place that is the same as what is open is passed over
-- A page that registers nothing comes back as it was left, and its own clicks are no steps.
--
-- Ways: the two arrows right of Filter, mouse buttons 4 and 5 over the window, and the key bindings JOURNAL_BACK and JOURNAL_FORWARD. The thumb buttons are read here and not bound, so what the player bound them to still works everywhere else, and they work in combat; the client hands a mouse press to the window under the pointer before it looks at key bindings.
--
-- Kept until logout or /reload, also while the window is closed. A new step after Back drops what Forward led to.

local J = Journal

local MAX_STEPS = 100
local LATE = 5 -- seconds a page may take to open what it was sent back to
local DUNGEON_FIELDS = { "page", "tier", "instance", "boss", "target", "npc", "variant", "tab", "trash" }

local steps, ahead = {}, {} -- the places Back and Forward lead to, the nearest last
local places = {}
local moving = false
local seen = false -- the page in J.view has been on screen since login: the one saved from last time is no step until then
local pushed = 0
local late -- { from, to, at }: a page that still shows from and is on its way to to

function J.RegisterPlace(key, spec) places[key] = spec end

local function currentPlace()
	local v = J.view
	local place = { section = v.section }
	if v.section == "dungeons" then
		place.dungeon = {}
		for _, k in ipairs(DUNGEON_FIELDS) do place.dungeon[k] = v[k] end
		-- A map asked for is shown on the stage beside the tab that is open.
		local tab = v.tab == "map" and v.side or v.tab
		place.dungeon.tab = (tab == "loot" or tab == "quests") and tab or "overview"
	end
	local spec = places[v.section]
	if spec then
		local ok, pick = pcall(spec.get)
		place.pick = ok and pick or nil
	end
	return place
end

local function equal(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	for k, v in pairs(a) do if not equal(v, b[k]) then return false end end
	for k in pairs(b) do if a[k] == nil then return false end end
	return true
end

local function same(a, b)
	if not a or not b or a.section ~= b.section then return false end
	local x, y = a.dungeon, b.dungeon
	if x then
		if x.page ~= y.page then return false end
		-- The difficulty is a setting, and the list's row is not what an instance's page shows.
		if x.page == "instance" then return x.instance == y.instance and (x.boss or nil) == (y.boss or nil) and not x.trash == not y.trash and x.tab == y.tab end
	end
	local spec = places[a.section]
	if spec and spec.same and a.pick and b.pick then return spec.same(a.pick, b.pick) and true or false end
	return equal(a.pick, b.pick)
end

local update

local function push(place)
	if moving or not seen then return end
	pushed = pushed + 1
	late = nil
	wipe(ahead)
	if not same(place, steps[#steps]) then
		table.insert(steps, place)
		if #steps > MAX_STEPS then table.remove(steps, 1) end
	end
	update()
end

-- Remembers what is open now, before something else opens on the same sub-tab. With a key, only while that sub-tab is the one shown: a change of sub-tab is recorded by J.Show.
function J.RememberPlace(key)
	if key and J.view.section ~= key then return end
	push(currentPlace())
end

function J.Step(run, ...)
	if moving then return run(...) end
	local before, count = currentPlace(), pushed
	run(...)
	-- What it called may have kept the step already.
	if pushed == count and not same(before, currentPlace()) then push(before) end
end

-- What is open, or on its way.
local function here()
	local now = currentPlace()
	if not late then return now end
	if GetTime() - late.at < LATE and same(now, late.from) then return late.to end
	late = nil
	return now
end

-- The nearest place of a list that shows something else than what is open, and where it stands. A page the server has turned off since is passed over.
local function nearest(list)
	local now = here()
	for i = #list, 1, -1 do
		if J.SectionName(list[i].section) and not same(list[i], now) then return list[i], i, now end
	end
end

local function open(place)
	if place.dungeon then
		local v = J.view
		local stays = v.section == "dungeons" and v.instance == place.dungeon.instance
		for _, k in ipairs(DUNGEON_FIELDS) do
			if not (stays and (k == "variant" or k == "tier")) then v[k] = place.dungeon[k] end
		end
	end
	J.Show({ section = place.section })
	local spec = places[place.section]
	if spec and place.pick and not (place.dungeon and place.dungeon.page == "instance") then spec.set(place.pick) end
end

-- One step along a list; what is open now goes on the other. False when there is none, or while the window is closed.
local function go(list, other)
	if not J.frame:IsShown() then return false end
	local place, at, now = nearest(list)
	if not place then update() return false end
	for i = #list, at, -1 do table.remove(list, i) end
	table.insert(other, now)
	if #other > MAX_STEPS then table.remove(other, 1) end
	PlaySound("igMainMenuOptionCheckBoxOn")
	local from = currentPlace()
	moving = true
	local ok, err = pcall(open, place)
	moving = false
	late = same(currentPlace(), from) and { from = from, to = place, at = GetTime() } or nil
	if not ok then J.Print("that page couldn't be opened again: " .. tostring(err)) end
	update()
	return true
end

-- The Journal was closed: what comes back is a page that starts over, and nothing leads back from it.
J.On("START_OVER", function ()
	wipe(steps)
	wipe(ahead)
	late, seen = nil, false
	update()
end)

function Journal.Back() return go(steps, ahead) end
function Journal.Forward() return go(ahead, steps) end

-- The places behind and ahead, the nearest last, for the smoke test.
function J.HistorySteps() return steps, ahead end

-----------------------------------------
-- the two arrows, right of Filter

local function stepName(place)
	local name = J.SectionName(place.section) or "the last page"
	local entry = place.pick and place.pick.name
	if place.dungeon then
		local inst = place.dungeon.page == "instance" and J.Instance and J.Instance(place.dungeon.instance)
		entry = inst and inst.name or nil
		if inst and place.dungeon.tab ~= "overview" then entry = entry .. ", " .. place.dungeon.tab end
	end
	return entry and (name .. ": " .. entry) or name
end

local function createArrow(list, o)
	local b = J.CreateButton(J.titleLeft, "", 24, 20)
	b.arrow = b:CreateTexture(nil, "OVERLAY")
	b.arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow") -- the stock arrow points right
	if o.left then b.arrow:SetTexCoord(1, 0, 0, 1) end
	b.arrow:SetSize(12, 14)
	b.arrow:SetPoint("CENTER", b, "CENTER", o.left and -1 or 1, 0)
	if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
	function b:Refresh()
		local place = nearest(list)
		local on = place ~= nil
		if self.on ~= on then
			self.on = on
			J.SetEnabled(self, on)
			local shade = on and 1 or 0.4
			self.arrow:SetVertexColor(shade, shade, shade)
		end
		if self.hovered and self.place ~= place then self:GetScript("OnEnter")(self) end
	end
	b:SetScript("OnClick", o.click)
	b:SetScript("OnEnter", function (self)
		self.hovered = true
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
		GameTooltip:AddLine(o.name)
		local place = nearest(list)
		self.place = place
		if place then
			GameTooltip:AddLine("Takes you " .. o.way .. " to " .. stepName(place) .. ".", 1, 1, 1, true)
			GameTooltip:AddLine("Mouse button " .. o.button .. " over this window does the same.", 0.7, 0.7, 0.7, true)
		else
			GameTooltip:AddLine("No page to go " .. o.way .. " to.", 1, 1, 1, true)
		end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function (self)
		self.hovered = nil
		GameTooltip:Hide()
	end)
	return b
end

J.backButton = createArrow(steps, { name = "Back", way = "back", button = 4, left = true, click = function () Journal.Back() end })
J.backButton:SetPoint("LEFT", J.filterButton, "RIGHT", 6, 0)
J.forwardButton = createArrow(ahead, { name = "Forward", way = "forward", button = 5, click = function () Journal.Forward() end })
J.forwardButton:SetPoint("LEFT", J.backButton, "RIGHT", 4, 0)

update = function ()
	J.backButton:Refresh()
	J.forwardButton:Refresh()
end

-----------------------------------------
-- mouse buttons 4 and 5 over the window

-- Whether the pointer is on the window or anything of it, its tabs below the edge included, and not on another window over it.
local function overJournal()
	local f = GetMouseFocus()
	while f do
		if f == J.frame then return true end
		f = f.GetParent and f:GetParent()
	end
	return false
end

local THUMBS = { { "Button4", Journal.Back }, { "Button5", Journal.Forward } }
local held = {}
local function isDown(button) return IsMouseButtonDown(button) and true or false end

local watcher = CreateFrame("Frame", nil, J.frame)
local waited = 0
watcher:SetScript("OnShow", function () for _, t in ipairs(THUMBS) do held[t[1]] = isDown(t[1]) end end)
watcher:SetScript("OnUpdate", function (_, elapsed)
	seen = seen or J.frame:IsVisible() and true or false
	for _, t in ipairs(THUMBS) do
		local down = isDown(t[1])
		if down and not held[t[1]] and overJournal() then t[2]() end
		held[t[1]] = down
	end
	-- A setting can make the nearest place the one that is open, or another one again.
	waited = waited + (elapsed or 0)
	if waited >= 0.3 then
		waited = 0
		update()
	end
end)

update()
