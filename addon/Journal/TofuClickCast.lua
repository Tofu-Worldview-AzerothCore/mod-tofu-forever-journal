--[[ mod-forever-journal, Tofu Worldview fork: click casting. A click on a unit frame, with any mouse button and any of Shift, Ctrl, and Alt, casts the spell bound to it, or targets, opens the menu, sets the focus, assists, or runs a macro. It works from the login on, without the Journal ever being opened and without the server's part of it. The clicks are bound on the Spellbook in its Bind mode (TofuSpells.lua); the panel at its right is made here (C.CreatePanel).

Unit frames come from two places, each with a check box:
  - ClickCastFrames, the global table every addon with unit frames writes to (Grid2, and the game's raid pullouts with the help of a hook): ClickCastFrames[frame] = true adds a frame, nil takes it away. It stays empty itself, so that every write is heard.
  - The game's own frames in BLIZZARD, found by name.

How a click finds its action (the game's SecureTemplates.lua): an attribute is looked for as <modifiers><name><button>, then *<name><button>, <modifiers><name>*, *<name>*, and <name>. Only the first, exact one is ever set here, so a frame's own *type1 or *type2 still answers every click that isn't bound. Before the action is looked up, <modifiers>helpbutton<button> and harmbutton<button> give the click another name by whether the unit can be assisted or attacked: that is how one click holds a friendly and a hostile spell.

What an attribute was before is kept, and comes back when the click is unbound. An attribute that somebody else has changed since is left alone. Attributes change out of combat only; what happens in combat waits for its end. ]]

local J = Journal
local C = {}
J.ClickCast = C

local BUTTONS = { LeftButton = 1, RightButton = 2, MiddleButton = 3, Button4 = 4, Button5 = 5 }
local BUTTON_NAMES = { "Left", "Right", "Middle", "Button 4", "Button 5" }
local MODIFIERS = { { "alt-", "Alt-", "IsAltKeyDown" }, { "ctrl-", "Ctrl-", "IsControlKeyDown" }, { "shift-", "Shift-", "IsShiftKeyDown" } } -- in the order the game puts them in an attribute's name
local SETS = { "help", "harm", "any" } -- whom a click is for: who can be assisted, who can be attacked, or every unit
local WHOM = { help = "on friends", harm = "on enemies" }
local OTHER = { help = "journalhelp", harm = "journalharm" } -- a click's other name; the Journal's own, so that nobody else's attributes are under it

local BLIZZARD, isBlizzard = { "PlayerFrame", "PetFrame", "TargetFrame", "TargetFrameToT", "TargetofTargetFrame", "FocusFrame" }, {}
for i = 1, 4 do
	table.insert(BLIZZARD, "PartyMemberFrame" .. i)
	table.insert(BLIZZARD, "PartyMemberFrame" .. i .. "PetFrame")
end
for i = 1, 5 do table.insert(BLIZZARD, "ArenaEnemyFrame" .. i) end -- there once Blizzard_ArenaUI is loaded
for _, name in ipairs(BLIZZARD) do isBlizzard[name] = true end

local frames = {} -- what ClickCastFrames holds
local dressed = {} -- by frame: each attribute set here, as { set = its value now, was = its value before }
local ready = false -- the character's data is there

-----------------------------------------
-- what is bound

-- JournalCharDB.clicks, the player's own data (CoreReset.lua, KEEP): [1] and [2], the clicks of each specialization, by "<set>:<modifiers><button>"; addons = false and blizzard = true, the two check boxes away from how they start; imported, Clique's were taken over.
local function saved()
	if not JournalCharDB then return {} end
	JournalCharDB.clicks = JournalCharDB.clicks or {}
	return JournalCharDB.clicks
end

local function groupNow() return GetActiveTalentGroup(false, false) or 1 end

local function clicksOf(group)
	local s = saved()
	s[group] = s[group] or {}
	return s[group]
end

local function parse(key) return key:match("^(%l+):(.-)(%d)$") end

-- A name that ends with a bracket needs an empty rank after it, or the game takes the bracket for the rank: Faerie Fire (Feral)().
local function castName(e)
	if e.rank then return e.name .. "(" .. e.rank .. ")" end
	return e.name:find("%)$") and e.name .. "()" or e.name
end

-- Every attribute a frame needs now.
local function attributes()
	local out = {}
	for key, e in pairs(clicksOf(groupNow())) do
		local set, held, button = parse(key)
		local suffix = button
		if OTHER[set] then
			out[held .. set .. "button" .. button] = OTHER[set] .. button
			suffix = "-" .. OTHER[set] .. button
		end
		out[held .. "type" .. suffix] = e.kind
		if e.kind == "spell" then
			out[held .. "spell" .. suffix] = castName(e)
		elseif e.kind == "macro" then
			out[held .. (e.text and "macrotext" or "macro") .. suffix] = e.text or e.name
		end
		if e.unit then out[held .. "unit" .. suffix] = e.unit end
	end
	return out
end

-----------------------------------------
-- the frames

local NOTHING = {}

-- Out of combat only.
local function dress(frame, wanted)
	local have = dressed[frame]
	if not (have and next(have)) then
		if not next(wanted) then return end
		have = have or {}
		dressed[frame] = have
		frame:RegisterForClicks("AnyUp")
	end
	for name, a in pairs(have) do
		if wanted[name] == nil then
			if frame:GetAttribute(name) == a.set then frame:SetAttribute(name, a.was) end
			have[name] = nil
		end
	end
	for name, value in pairs(wanted) do
		local a, now = have[name], frame:GetAttribute(name)
		if not a or a.set ~= now then
			a = { was = now }
			have[name] = a
		end
		a.set = value
		if now ~= value then frame:SetAttribute(name, value) end
	end
end

local function dressAll()
	local wanted, on = attributes(), {}
	if C.Option("addons") then for frame in pairs(frames) do on[frame] = true end end
	if C.Option("blizzard") then
		for _, name in ipairs(BLIZZARD) do if _G[name] then on[_G[name]] = true end end
	end
	for frame in pairs(on) do dress(frame, wanted) end
	for frame in pairs(dressed) do if not on[frame] then dress(frame, NOTHING) end end
end

local function refresh() if ready then J.AfterCombat("click-cast", dressAll) end end

local function register(frame, on)
	if type(frame) ~= "table" or not (frame.SetAttribute and frame.RegisterForClicks) or isBlizzard[frame:GetName() or ""] then return end
	frames[frame] = on and true or nil
	if not ready then return end
	if InCombatLockdown() then refresh() return end
	dress(frame, on and C.Option("addons") and attributes() or NOTHING)
end

-- Takes over ClickCastFrames: what is in it already, and every write from now on. The table stays the same one, because an addon may hold it; only when it is somebody else's listener (Clique's) is a new one put before it, which passes every write on.
local function listen()
	local was = ClickCastFrames
	local theirs, entries = type(was) == "table" and getmetatable(was) ~= nil, {}
	for frame, on in pairs(type(was) == "table" and was or {}) do entries[frame] = on end
	for frame, on in pairs(Clique and Clique.ccframes or {}) do entries[frame] = on end
	ClickCastFrames = setmetatable(theirs and {} or wipe(was or {}), { __index = frames, __newindex = function (_, frame, on)
		if theirs and on then was[frame] = on end
		register(frame, on) -- over what the other has set, and taken off before the other takes off its own
		if theirs and not on then was[frame] = on end
	end })
	for frame, on in pairs(entries) do register(frame, on) end
end

-- The Raid tab's pullouts are made when one is pulled out.
hooksecurefunc("CreateFrame", function (_, name, _, template)
	local button = template == "RaidPulloutButtonTemplate" and name and _G[name .. "ClearButton"]
	if not button then return end
	ClickCastFrames = ClickCastFrames or {}
	ClickCastFrames[button] = true
end)

-- Clique is loaded before the Journal (Journal.toc, OptionalDeps) and takes the table over at the login, with what is in it by then. So with Clique the Journal comes after that.
local withClique = type(Clique) == "table"
if not withClique then listen() end

-----------------------------------------
-- binding

local function changed()
	refresh()
	J.Fire("CLICKS_CHANGED")
end

-- The two check boxes: addons starts on, blizzard off.
function C.Option(name) if name == "addons" then return saved().addons ~= false end return saved()[name] == true end
function C.SetOption(name, on)
	saved()[name] = on and true or false
	changed()
end

-- The click the player is making, such as "ctrl-shift-1", or nil for a button that can't be bound.
function C.ClickOf(button)
	if not BUTTONS[button] then return nil end
	local held = ""
	for _, m in ipairs(MODIFIERS) do if _G[m[3]]() then held = held .. m[1] end end
	return held .. BUTTONS[button]
end

function C.ClickText(click)
	local text = ""
	for _, m in ipairs(MODIFIERS) do if click:find(m[1], 1, true) then text = text .. m[2] end end
	return text .. BUTTON_NAMES[tonumber(click:sub(-1))]
end

-- Whom a spell is for. One that is both, such as Holy Shock, or neither, such as a totem, is for every unit.
function C.SetOf(slot, book)
	local help, harm = IsHelpfulSpell and IsHelpfulSpell(slot, book), IsHarmfulSpell and IsHarmfulSpell(slot, book)
	if help and not harm then return "help" elseif harm and not help then return "harm" end
	return "any"
end

-- e: { kind = "spell", "macro", "target", "menu", "focus", or "assist", name, rank, icon, unit, text (a macro's own text, from Clique) }. The newest takes the click for whom it is for: one for every unit takes it whole, one for friends or enemies leaves it to the other.
function C.Bind(click, e, set)
	local clicks = clicksOf(groupNow())
	if set == "any" then for _, s in ipairs(SETS) do clicks[s .. ":" .. click] = nil end end
	clicks[set .. ":" .. click] = e
	changed()
end

function C.Unbind(key)
	clicksOf(groupNow())[key] = nil
	changed()
end

-- The clicks of this specialization, by button: { key, e, click (its name), whom }.
function C.List()
	local out = {}
	for key, e in pairs(clicksOf(groupNow())) do
		local set, held, button = parse(key)
		table.insert(out, { key = key, e = e, click = C.ClickText(held .. button), whom = WHOM[set], order = button .. string.format("%02d", #held) .. held .. set })
	end
	table.sort(out, function (a, b) return a.order < b.order end)
	return out
end

-- The names of the clicks that cast a spell. highest: it is the highest rank known, which a click without a rank casts.
function C.ClicksOf(name, rank, highest)
	local out = {}
	for _, c in ipairs(C.List()) do
		if c.e.kind == "spell" and c.e.name == name and (c.e.rank == rank or not c.e.rank and highest) then table.insert(out, c.click) end
	end
	return out
end

-----------------------------------------
-- from Clique

-- Once for each character, while Clique is still installed: the clicks of its profile, which Dongle keeps as CliqueDB.profiles[CliqueDB.profileKeys["<name> - <realm>"]], and with a profile for each specialization in CliqueDB.char. Its out of combat clicks are left out. A click the player has bound in the Journal already stays as it is.
local PLAIN = { target = "Target", menu = "Menu", focus = "Focus", assist = "Assist" }
local ICONS = { target = "Interface\\Icons\\Ability_Hunter_SniperShot", menu = "Interface\\Icons\\INV_Misc_Note_01", focus = "Interface\\Icons\\Ability_Hunter_MasterMarksman", assist = "Interface\\Icons\\Ability_DualWield", macro = "Interface\\Icons\\INV_Misc_QuestionMark" }

local function plainAction(kind) return { kind = kind, name = PLAIN[kind], icon = ICONS[kind] } end
local function macroAction(index)
	local name, icon = GetMacroInfo(index)
	return name and { kind = "macro", name = name, icon = icon or ICONS.macro } or nil
end

local function fromClique(t)
	if t.type == "spell" and t.arg1 then
		local rank = tonumber(t.arg2) and "Rank " .. t.arg2 or J.NonEmpty(t.arg2)
		return { kind = "spell", name = t.arg1, rank = rank, icon = t.texture, unit = J.NonEmpty(t.arg5) }
	elseif t.type == "macro" and t.arg1 then
		return macroAction(t.arg1)
	elseif t.type == "macro" and t.arg2 then
		return { kind = "macro", name = "Macro from Clique", icon = t.texture or ICONS.macro, text = (tostring(t.arg2):gsub("target%s*=%s*clique", "target=mouseover")) }
	elseif PLAIN[t.type or ""] then
		local e = plainAction(t.type)
		if t.type ~= "menu" then e.unit = J.NonEmpty(t.arg1) end
		return e
	end
end

-- "1", "harmbutton1", and "helpbutton1" with "Shift-Ctrl-" as the Journal writes them: the click and whom it is for.
local function clickFromClique(t)
	local kind, number = tostring(t.button or ""):match("^(%a-)b?u?t?t?o?n?(%d+)$")
	if not BUTTON_NAMES[tonumber(number) or 0] then return nil end
	local held, text = "", tostring(t.modifier or ""):lower()
	for _, m in ipairs(MODIFIERS) do if text:find(m[1], 1, true) then held = held .. m[1] end end
	return held .. number, WHOM[kind] and kind or "any"
end

local function import()
	local s = saved()
	if s.imported or type(CliqueDB) ~= "table" then return end
	s.imported = true
	local L, who = Clique and Clique.Locals or {}, UnitName("player") .. " - " .. GetRealmName()
	local own = CliqueDB.char and CliqueDB.char[who] or {}
	local current = CliqueDB.profileKeys and CliqueDB.profileKeys[who] or who
	local taken, left = 0, 0
	for group = 1, 2 do
		local profile = CliqueDB.profiles and CliqueDB.profiles[own.switchSpec and own[group == 1 and "primaryProfile" or "secondaryProfile"] or current]
		local clicks, mine = clicksOf(group), {}
		for key in pairs(clicks) do mine[key:match(":(.+)$")] = true end
		for _, name in ipairs({ L.CLICKSET_DEFAULT or "Default", L.CLICKSET_HELPFUL or "Helpful actions", L.CLICKSET_HARMFUL or "Harmful actions" }) do
			for _, t in pairs(profile and profile.clicksets and profile.clicksets[name] or {}) do
				local click, set = clickFromClique(t)
				local e = click and not mine[click] and fromClique(t)
				if e then clicks[set .. ":" .. click] = e end
				if group == groupNow() and not (click and mine[click]) then
					if e then taken = taken + 1 else left = left + 1 end
				end
			end
		end
	end
	if taken + left > 0 then
		J.Print("Click casting is part of the Spellbook now. Taken over from Clique: " .. taken .. "." .. (left > 0 and " Not possible here: " .. left .. "." or "") .. " You can turn Clique off.")
	end
	J.Fire("CLICKS_CHANGED")
end

-----------------------------------------
-- when

local group
local events = CreateFrame("Frame")
for _, e in ipairs({ "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE", "PLAYER_ENTERING_WORLD", "ADDON_LOADED" }) do events:RegisterEvent(e) end
events:SetScript("OnEvent", function (_, event, addon)
	if not ready then return end
	if event == "ADDON_LOADED" then
		if addon == "Blizzard_ArenaUI" then refresh() end
		return
	end
	if event ~= "PLAYER_ENTERING_WORLD" and groupNow() == group then return end
	group = groupNow()
	changed()
end)

J.On("LOGIN", function ()
	ready, group = true, groupNow()
	refresh()
	if withClique then
		J.After(3, function () -- Clique has its frames by then, and the game its macros
			listen()
			import()
			refresh()
		end)
	end
end)

-----------------------------------------
-- the panel beside the Spellbook's spells in Bind mode

local ACTIONS = { { "target", "Target", "Targets the unit." }, { "menu", "Menu", "Opens the unit's menu." }, { "focus", "Focus", "Makes the unit your focus." }, { "assist", "Assist", "Targets what the unit has as its target." } }
local GENERAL_MACROS = 36 -- the game's MAX_ACCOUNT_MACROS: a character's own start after these

-- x, y: where it starts on the page; it goes on to the page's lower right corner. pane.Draw() draws it again.
function C.CreatePanel(page, x, y)
	local pane = CreateFrame("Frame", nil, page)
	pane:SetPoint("TOPLEFT", page, "TOPLEFT", x, -y)
	pane:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -4, 4)
	pane:Hide()
	local function card(name, top, height)
		local c = J.CreateTitledCard(pane, name)
		c:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -top)
		c:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, -top)
		c:SetHeight(height)
		return c
	end

	-- What isn't a spell: the action first, then the click for it.
	local picked
	local other = card("Other Actions", 0, 88)
	local function pick(e)
		picked = e
		pane.Draw()
	end
	local actions = J.CreateSwitch(other.body, function (kind) pick(not (picked and picked.kind == kind) and plainAction(kind) or nil) end, 212)
	actions:SetPoint("TOPLEFT", other.body, "TOPLEFT", 8, -4)
	local macro = J.CreateDropdown(other.body, 96, function ()
		local general, own = GetNumMacros()
		local function list(first, count)
			local out = {}
			for i = first, first + count - 1 do
				local e = macroAction(i)
				if e then table.insert(out, { text = e.name, icon = e.icon, notCheckable = true, func = function () CloseDropDownMenus() pick(e) end }) end
			end
			return out
		end
		local items = {}
		if (own or 0) > 0 then table.insert(items, { text = UnitName("player") .. "'s macros", notCheckable = true, hasArrow = true, menuList = list(GENERAL_MACROS + 1, own) }) end
		if (general or 0) > 0 then table.insert(items, { text = "General macros", notCheckable = true, hasArrow = true, menuList = list(1, general) }) end
		if #items == 0 then items[1] = { text = "You have no macros.", notCheckable = true, disabled = true } end
		return items
	end)
	macro:SetPoint("TOPLEFT", actions, "TOPRIGHT", 6, 0)
	local assign = J.CreateButton(other.body, "", 314, 22)
	assign:SetPoint("TOPLEFT", actions, "BOTTOMLEFT", 0, -6)
	assign:RegisterForClicks("AnyUp")
	assign:SetScript("OnClick", function (_, button)
		local e, click = picked, C.ClickOf(button)
		if not (e and click) then return end
		PlaySound("igMainMenuOptionCheckBoxOn")
		picked = nil
		C.Bind(click, e, "any")
	end)
	J.SetTooltip(assign, "Use the mouse button you want, with Shift, Ctrl, or Alt held if you like.")

	local where = card("Works On", 94, 56)
	local boxes = {}
	for i, box in ipairs({ { "addons", "Addon frames", "Grid2 and the unit frames of other addons." }, { "blizzard", "Blizzard unit frames", "The game's own frames of you, your pet, your party, your target, its target, your focus, and the enemies in an arena." } }) do
		local b = J.CreateCheck(where.body, box[2])
		if i == 1 then b:SetPoint("TOPLEFT", where.body, "TOPLEFT", 8, -2) else b:SetPoint("LEFT", boxes[1].label, "RIGHT", 14, 0) end
		b:SetScript("OnClick", function (self) C.SetOption(box[1], self:GetChecked() and true or false) end)
		J.SetTooltip(b, box[3])
		b.option = box[1]
		boxes[i] = b
	end

	local lower, folds = CreateFrame("Frame", nil, pane), {}
	lower:SetPoint("TOPLEFT", where, "BOTTOMLEFT", 0, -6)
	lower:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
	local d = J.CreateDetailPanel(lower, { folds = function () return folds end, redraw = function () pane.Draw() end })
	J.CreatePanelRows(d, { page = "spells", redraw = function () pane.Draw() end })
	local REMOVE = 66
	local removes = d.Pool(function ()
		local b = J.CreateButton(d.content, "Remove", REMOVE, 20)
		b:SetScript("OnClick", function (self) C.Unbind(self.key) end)
		return b
	end)

	function pane.Draw()
		actions:Set(ACTIONS, picked and picked.kind)
		macro:SetText("Macro")
		J.SetEnabled(assign, picked ~= nil)
		assign:SetText(picked and "Click here to bind " .. picked.name or "Pick an action, then click here")
		for _, b in ipairs(boxes) do b:SetChecked(C.Option(b.option)) end
		local list = C.List()
		d.Begin()
		if d.Fold("clicks", "Bindings", #list) then
			if #list == 0 then d.Note("Nothing yet. Click a spell at the left with the mouse button that is to cast it, with Shift, Ctrl, or Alt held if you like.") end
			local width = d.width
			for _, c in ipairs(list) do
				local top, b = d.y, removes:Get()
				d.width = width - REMOVE - 6
				d.Row({ icon = c.e.icon or ICONS.macro, name = c.e.name .. (c.e.rank and " (" .. c.e.rank .. ")" or ""), desc = c.click .. (c.whom and ", " .. c.whom or "") })
				d.width = width
				b.key = c.key
				b:ClearAllPoints()
				b:SetPoint("TOPRIGHT", d.content, "TOPLEFT", width, -top - 6)
			end
		end
		if (GetNumTalentGroups(false, false) or 1) > 1 then
			d.Gap(6)
			d.Note("Each of your two specializations has its own clicks.")
		end
		d.End()
	end
	pane:SetScript("OnShow", pane.Draw)
	pane:SetScript("OnHide", function () picked = nil end)
	J.On("CLICKS_CHANGED", function () if pane:IsVisible() then pane.Draw() end end)
	J.On("START_OVER", function ()
		picked = nil
		wipe(folds)
	end)
	pane.actions, pane.macro, pane.assign, pane.boxes, pane.rows, pane.removes = actions, macro, assign, boxes, d.rows, removes -- for the tests
	return pane
end
