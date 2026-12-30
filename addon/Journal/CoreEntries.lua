-- The Journal's core: what an entry is to every page: the stage it opens at, whose it is, who did it, and how often it counts in each view. Split from Widgets.lua by purpose; the list of core files is in claude/cj/core.md, What core owns.

local J = Journal

-----------------------------------------
-- Progression gating (Tofu Worldview fork): one look, in every tab, for anything past the character's progression stage. Locked things always show (padlock, gray text, a lock line); a tab hides them only while the player unticks the locked category in its Filter menu, ticked by default.
--
--   J.TIER_NAMES[stage]              raid tier of each progression stage 0 to 18 (mod-individual-progression's ProgressionState)
--   J.StageLocked(stage)             true when stage is past the character's (only with a server that sends progression)
--   J.EraName(stage)                 "Classic", "The Burning Crusade", or "Wrath of the Lich King"
--   J.LockLine(stage)                "Advance to progression stage 9/18 (Serpentshrine Cavern and Tempest Keep) to unlock."
--   J.AddLockLine(tooltip, stage)    adds that line in red when locked; true when it did
--   J.SetLocked(host, locked, opts)  padlock on host, gray opts.texts (font strings), desaturated opts.icon; opts.size, opts.point
--   J.HideLocked(scope)              true while the tab (scope: the tab's key) hides locked entries, per character (the "locked" filter category below)
--   J.SetHideLocked(scope, on)       sets it and fires HIDE_LOCKED (scope, on)
--   J.HideLockedMenuItem(scope, fn)  a single "Hide locked by progression" entry for a tab's EasyMenu Filter dropdown; fn() after a change
--   J.CreateHideLockedCheck(parent, scope, fn)   the same as a check box
--   J.FilterLocked(list, scope, isLocked)        list without its locked entries while the scope hides them; isLocked(entry) defaults to J.StageLocked(entry.era)
--
-- Account-wide display (claude/cj/core.md, Decisions). A tab maps each row to an entry with these fields:
--   era (stage it opens at), doneHere (this character did it), first ({ guid, date, name } of the account's first character to do it, from J.Account.Who; date 0 = not kept), faction ("A", "H", or nil for both), classMask (bit 2^(class-1); nil or 0 for every class), scope ("account" when nil, "faction", or "character"), by ({ A = ..., H = ... }, the first of each faction, as first). J.Account.Fill sets doneHere, first, and by.
--
--   J.DoneState(entry)               "here", "account" (another character did it), "locked" (past the stage and not done on the account), or nil (open, not done)
--   J.DoneButLocked(entry)           done on the account but past this character's stage: shows done, lock line in its tooltip only
--   J.ApplyDoneLook(host, entry, opts)   J.SetLocked for state "locked" only; returns the state
--   J.AddFirstDoneLine(tooltip, first)   "First done 12/19/26 by <name>", or "Done by <name>" when a date isn't kept and nobody can be called first
--   J.AddAccountLines(tooltip, entry)    the first-done line, then the lock line when locked or done but locked
--   J.OtherFaction(entry), J.OtherClass(entry), J.OtherTag(entry)   whether the entry is another faction's or class's, and its tag ("Horde", "Warlock", or "Horde, Warlock"), else nil
-- Completion views: "C" this character, "E" every character of the account, "A" and "H" its Alliance or Horde characters. The view picks whose records count, the entry's scope how often it counts: "account" once; "faction" once per faction in "E"; "character" for this character only. An entry with a faction is not in the other faction's view, and "C" leaves out other factions' and classes' entries. An entry with same (the other faction's version of the very same thing) counts once with it in "E". Otherwise the same rules as src/JournalAccount.h.
--   J.CountIn(entry, view)           done, total of one entry in a view; total 0 when it is not in it
--   J.DoneIn(entry, view)            whether it is in the view and complete there (a "faction" entry in "E": by both)
--   J.CompletionView(key, default)   the view a sub-tab shows: the master view below, or its nearest view when the sub-tab registered its views and lacks that one; default, else "E", until the player picks one
--   J.SetCompletionView(key, view)   sets the master view (one for every tab) and fires COMPLETION_VIEW (key, view)
-- The master view: one choice for all characters of the account (JournalDB.masterView) that every sub-tab follows, set from the button at the left of the title bar (Frame.lua).
--   J.VIEW_ORDER, J.VIEW_NAMES       "E", "H", "A", "C"; "Account", "Horde", "Alliance", "Character"
--   J.MasterView()                   the player's choice, "E" until one is made
--   J.SetMasterView(view, key)       sets it; fires COMPLETION_VIEW (key, view), then MASTER_VIEW (view)
--   J.RegisterViews(key, views)      the views a sub-tab can show, as a set ({ A = true, H = true }); a sub-tab with none registered has one view, and the button is grayed on it
--   J.ViewsOf(key), J.ViewFor(key)   that set or nil; the view the sub-tab shows: the master view when it has it, else the nearest one (Account and Character fall back to the player's faction, then Account, then Character; Horde and Alliance to Account, then Character, then the player's faction)
--   J.OwnFaction()                   "A" or "H"
--   J.CountDone(list, view)          with a view: { done, total }. Without:
--                                    { account = done, total = all, here = done here, hereTotal = this character's faction and class only }
--   J.TotalsText(counts)             "Account 40/120 - This character 12/90"
--
-- An entry may also carry raceMask (bit 2^(race-1); nil or 0 for every race). Its faction follows from the mask when it has none of its own.
--
-- Restriction marks: the faction crest and the race and class icons of what an entry is limited to, whoever looks (J.OtherTag names only what this character lacks).
--   J.EntryFaction(entry)            "A", "H", or nil: its faction, else its races'
--   J.InView(entry, view)            whether the view lists it: "C" what this character can do, "A" and "H" what that faction can, "E" everything
--   J.Restrictions(entry)            { { kind = "faction" | "race" | "class", id, text = "Orc or Troll only" }, ... }; a race limit always brings its faction, and every race of a faction is the faction alone
--   J.RestrictionColor(entry)        r, g, b for its title: the faction's color, else the class's when one class is the only limit, else nil
--   J.CreateMarks(parent, size)      a row of those icons, each with its hover; marks:SetEntry(entry) returns the width it takes (0: nothing, hidden); the page places it. A click on an icon is a click on parent.
--   J.RaceIcon(race, gender, size), J.ClassIcon(class, size), J.CrestIcon(faction, size)   as text (|T...|t); J.RACE_NAME, J.ClassName(class), J.FACTION_CREST[letter] with J.FACTION_CREST_COORDS
--
J.LOCK_TEXTURE = "Interface\\LFGFrame\\UI-LFG-ICON-LOCK"
J.LOCK_COORDS = { 0, 0.71875, 0, 0.875 }
J.LOCKED_TEXT_COLOR = { 0.5, 0.5, 0.5 }
J.LOCK_LINE_COLOR = { 1, 0.33, 0.33 }

J.TIER_NAMES = {
	[0] = "Classic", "Molten Core", "Onyxia", "Blackwing Lair", "Ahn'Qiraj War Effort", "Gates of Ahn'Qiraj", "Ahn'Qiraj", "Naxxramas (level 60)",
	"Karazhan, Gruul, and Magtheridon", "Serpentshrine Cavern and Tempest Keep", "Mount Hyjal and Black Temple", "Zul'Aman", "Sunwell Plateau",
	"Naxxramas, Eye of Eternity, and Obsidian Sanctum", "Ulduar", "Trial of the Crusader", "Icecrown Citadel", "Ruby Sanctum", "Ruby Sanctum",
}

-- Stage numbers as the Tofu tabs already read them (TofuPvp.lua, TofuProfessions.lua): 13 and up Wrath, 8 to 12 Burning Crusade, below that Classic.
function J.EraName(stage)
	stage = tonumber(stage) or 0
	if stage >= 13 then return "Wrath of the Lich King" end
	if stage >= 8 then return "The Burning Crusade" end
	return "Classic"
end

function J.StageLocked(stage)
	stage = tonumber(stage) or 0
	return stage > 0 and J.Has(J.HELLO_PROGRESSION) and stage > (J.state or 18)
end

function J.LockLine(stage)
	stage = tonumber(stage) or 0
	return "Advance to progression stage " .. stage .. "/18 (" .. (J.TIER_NAMES[stage] or J.EraName(stage)) .. ") to unlock."
end

function J.AddLockLine(tooltip, stage)
	if not J.StageLocked(stage) then return false end
	local c = J.LOCK_LINE_COLOR
	tooltip:AddLine(J.LockLine(stage), c[1], c[2], c[3], true)
	return true
end

function J.SetLocked(host, locked, opts)
	opts = opts or {}
	local lock = host.tofuLock
	if locked and not lock then
		lock = J.CreateLock(host, opts.size)
		local p = opts.point or { "TOPRIGHT", host, "TOPRIGHT", -2, -2 }
		lock:SetPoint(p[1], p[2], p[3], p[4], p[5])
		host.tofuLock = lock
	end
	if lock then if locked then lock:Show() else lock:Hide() end end
	for _, fs in ipairs(opts.texts or {}) do
		if locked then
			if not fs.tofuColor then fs.tofuColor = { fs:GetTextColor() } end
			local c = J.LOCKED_TEXT_COLOR
			fs:SetTextColor(c[1], c[2], c[3])
		elseif fs.tofuColor then
			fs:SetTextColor(fs.tofuColor[1], fs.tofuColor[2], fs.tofuColor[3])
			fs.tofuColor = nil
		end
	end
	if opts.icon and opts.icon.SetDesaturated then opts.icon:SetDesaturated(locked and true or false) end
	host.tofuLocked = locked and true or false
end

-- Account-wide display.
-- A class's id by its file name, and back (J.CLASS_FILE).
local CLASS_IDS = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, DEATHKNIGHT = 6, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }
local CLASS_TOKENS = {}
for token, id in pairs(CLASS_IDS) do CLASS_TOKENS[id] = token end

-- This character's class id and faction ("A" or "H").
function J.PlayerClass()
	local _, token = UnitClass("player")
	return CLASS_IDS[token or ""] or 0
end

function J.PlayerFaction()
	local f = UnitFactionGroup("player")
	if f == "Horde" then return "H" end
	if f == "Alliance" then return "A" end
	return nil
end

J.CLASS_FILE, J.CLASS_ID = CLASS_TOKENS, CLASS_IDS
-- Race icon file names (Interface\\Icons\\Achievement_Character_<name>_<Male|Female>); those of female dwarves, gnomes, and undead are from recall, the others are in the client's SpellIcon.dbc.
J.RACE_ICON = { [1] = "Human", [2] = "Orc", [3] = "Dwarf", [4] = "Nightelf", [5] = "Undead", [6] = "Tauren", [7] = "Gnome", [8] = "Troll", [10] = "Bloodelf", [11] = "Draenei" }
J.RACE_NAME = { [1] = "Human", [2] = "Orc", [3] = "Dwarf", [4] = "Night Elf", [5] = "Undead", [6] = "Tauren", [7] = "Gnome", [8] = "Troll", [10] = "Blood Elf", [11] = "Draenei" }
J.RACE_FACTION = { [1] = "A", [3] = "A", [4] = "A", [7] = "A", [11] = "A", [2] = "H", [5] = "H", [6] = "H", [8] = "H", [10] = "H" }
local RACE_TOKENS = { Human = 1, Orc = 2, Dwarf = 3, NightElf = 4, Scourge = 5, Tauren = 6, Gnome = 7, Troll = 8, BloodElf = 10, Draenei = 11 }
local RACE_MASK = { A = 1101, H = 690 }
local ALL_CLASSES = 1535
-- The game's PvP flag icons; the crest fills the top left of the texture.
J.FACTION_CREST = { H = "Interface\\TargetingFrame\\UI-PVP-Horde", A = "Interface\\TargetingFrame\\UI-PVP-Alliance" }
J.FACTION_CREST_COORDS = { 0, 0.62, 0, 0.62 }
J.FACTION_COLOR = { A = "6aa8ff", H = "ff5a4a" }
J.FACTION_NAME = { A = "Alliance", H = "Horde" }
-- A name in its class's color.
function J.ClassColored(name, class)
	local file = CLASS_TOKENS[class]
	local c = file and RAID_CLASS_COLORS and RAID_CLASS_COLORS[file]
	return c and string.format("|cff%02x%02x%02x%s|r", math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255), name) or name
end
J.FACTION_RGB = { A = { 0.42, 0.66, 1 }, H = { 1, 0.35, 0.29 } } -- the same colors as numbers

local function playerRaceId()
	local _, token = UnitRace("player")
	return RACE_TOKENS[token or ""] or 0
end

function J.ClassIcon(class, size)
	local file = CLASS_TOKENS[class]
	local c = file and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[file]
	if not c then return "" end
	size = size or 16
	return string.format("|TInterface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes:%d:%d:0:0:256:256:%d:%d:%d:%d|t", size, size, c[1] * 256, c[2] * 256, c[3] * 256, c[4] * 256)
end

local function raceIconPath(race, gender)
	return "Interface\\Icons\\Achievement_Character_" .. J.RACE_ICON[race] .. (gender == 1 and "_Female" or "_Male")
end

J.RaceIconPath, J.PlayerRaceId = raceIconPath, playerRaceId

function J.RaceIcon(race, gender, size)
	if not J.RACE_ICON[race] then return "" end
	size = size or 16
	return string.format("|T%s:%d:%d|t", raceIconPath(race, gender), size, size)
end

-- A faction's crest as text, or "" for neither faction.
function J.CrestIcon(faction, size)
	size = size or 16
	return J.FACTION_CREST[faction] and string.format("|T%s:%d:%d:0:0:64:64:0:40:0:40|t", J.FACTION_CREST[faction], size, size) or ""
end

-- A class's name as the client shows it.
function J.ClassName(class)
	local file = CLASS_TOKENS[class]
	return file and (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[file] or file) or nil
end

local function className(mask)
	local names = {}
	for id = 1, 11 do
		local token = CLASS_TOKENS[id]
		if token and bit.band(mask, 2 ^ (id - 1)) ~= 0 then
			table.insert(names, (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[token]) or (token:sub(1, 1) .. token:sub(2):lower()))
		end
	end
	return table.concat(names, " or ")
end

local function raceMask(entry)
	return tonumber(entry and entry.raceMask) or 0
end

function J.EntryFaction(entry)
	if not entry then return nil end
	if entry.faction then return entry.faction end
	local mask = raceMask(entry)
	if mask == 0 then return nil end
	local a, h = bit.band(mask, RACE_MASK.A) ~= 0, bit.band(mask, RACE_MASK.H) ~= 0
	if a and not h then return "A" end
	if h and not a then return "H" end
	return nil
end

function J.OtherRace(entry)
	local mask = raceMask(entry)
	if mask == 0 then return false end
	local id = playerRaceId()
	return id ~= 0 and bit.band(mask, 2 ^ (id - 1)) == 0
end

function J.OtherFaction(entry)
	local f = J.EntryFaction(entry)
	local mine = J.PlayerFaction()
	return f ~= nil and mine ~= nil and f ~= mine
end

function J.OtherClass(entry)
	local mask = tonumber(entry and entry.classMask) or 0
	local id = J.PlayerClass()
	return mask ~= 0 and id ~= 0 and bit.band(mask, 2 ^ (id - 1)) == 0
end

function J.OtherTag(entry)
	local parts = {}
	if J.OtherFaction(entry) then table.insert(parts, J.FACTION_NAME[J.EntryFaction(entry)]) end
	if J.OtherClass(entry) then table.insert(parts, className(tonumber(entry.classMask) or 0)) end
	if #parts == 0 then return nil end
	return table.concat(parts, ", ")
end

local function joinOr(names)
	if #names < 3 then return table.concat(names, " or ") end
	return table.concat(names, ", ", 1, #names - 1) .. ", or " .. names[#names]
end

function J.Restrictions(entry)
	local out = {}
	local f, mask = J.EntryFaction(entry), raceMask(entry)
	if f then table.insert(out, { kind = "faction", id = f, text = J.FACTION_NAME[f] .. " only" }) end
	local wide = f and RACE_MASK[f] or RACE_MASK.A + RACE_MASK.H
	if mask ~= 0 and bit.band(mask, wide) ~= wide then
		local ids, names = {}, {}
		for id = 1, 11 do
			if J.RACE_NAME[id] and bit.band(mask, 2 ^ (id - 1)) ~= 0 then
				table.insert(ids, id)
				table.insert(names, J.RACE_NAME[id])
			end
		end
		for _, id in ipairs(ids) do table.insert(out, { kind = "race", id = id, text = joinOr(names) .. " only" }) end
	end
	local classes = tonumber(entry and entry.classMask) or 0
	if classes ~= 0 and bit.band(classes, ALL_CLASSES) ~= ALL_CLASSES then
		local ids, names = {}, {}
		for id = 1, 11 do
			if CLASS_TOKENS[id] and bit.band(classes, 2 ^ (id - 1)) ~= 0 then
				table.insert(ids, id)
				table.insert(names, J.ClassName(id))
			end
		end
		for _, id in ipairs(ids) do table.insert(out, { kind = "class", id = id, text = joinOr(names) .. " only" }) end
	end
	return out
end

function J.RestrictionColor(entry)
	local f = J.EntryFaction(entry)
	if f and J.FACTION_RGB[f] then return unpack(J.FACTION_RGB[f]) end
	local only
	for _, r in ipairs(J.Restrictions(entry)) do
		if r.kind ~= "class" or only then return nil end
		only = r.id
	end
	local c = only and RAID_CLASS_COLORS and RAID_CLASS_COLORS[CLASS_TOKENS[only]]
	if c then return c.r, c.g, c.b end
	return nil
end

function J.CreateMarks(parent, size)
	size = size or 16
	local marks = CreateFrame("Frame", nil, parent)
	marks:SetSize(1, size)
	marks:Hide()
	local icons = {}
	local function icon(i)
		local b = icons[i]
		if b then return b end
		b = CreateFrame("Button", nil, marks)
		b:SetSize(size, size)
		b:SetPoint("LEFT", marks, "LEFT", (i - 1) * (size + 2), 0)
		b.tex = b:CreateTexture(nil, "ARTWORK")
		b.tex:SetAllPoints(b)
		b:SetScript("OnEnter", function (self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:AddLine(self.text, 1, 1, 1)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		b:SetScript("OnClick", function (_, button)
			local click = parent:GetScript("OnClick")
			if click then click(parent, button) end
		end)
		icons[i] = b
		return b
	end
	function marks:SetEntry(entry)
		local list = J.Restrictions(entry)
		for i, r in ipairs(list) do
			local b = icon(i)
			b.text = r.text
			if r.kind == "faction" then
				local c = J.FACTION_CREST_COORDS
				b.tex:SetTexture(J.FACTION_CREST[r.id])
				b.tex:SetTexCoord(c[1], c[2], c[3], c[4])
			elseif r.kind == "race" then
				b.tex:SetTexture(raceIconPath(r.id))
				b.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
			else
				local c = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[CLASS_TOKENS[r.id]] or { 0, 1, 0, 1 }
				b.tex:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
				b.tex:SetTexCoord(c[1], c[2], c[3], c[4])
			end
			b:Show()
		end
		for i = #list + 1, #icons do icons[i]:Hide() end
		local width = #list * (size + 2)
		self:SetWidth(math.max(1, width))
		if #list > 0 then self:Show() else self:Hide() end
		return width
	end
	return marks
end

function J.DoneOnAccount(entry)
	return entry and (entry.doneHere or entry.first ~= nil)
end

function J.DoneState(entry)
	if not entry then return nil end
	if entry.doneHere then return "here" end
	if entry.first then return "account" end
	if J.StageLocked(entry.era) then return "locked" end
	return nil
end

function J.DoneButLocked(entry)
	return J.DoneOnAccount(entry) and J.StageLocked(entry.era) or false
end

function J.ApplyDoneLook(host, entry, opts)
	local state = J.DoneState(entry)
	J.SetLocked(host, state == "locked", opts)
	return state
end

function J.FormatDate(t)
	t = tonumber(t) or 0
	if t <= 0 then return nil end
	return date("%m/%d/%y", t)
end

function J.AddFirstDoneLine(tooltip, first)
	if not first then return false end
	local name = first.name or (J.Account and J.Account.Name(first.guid)) or "another character"
	local when = J.FormatDate(first.date)
	tooltip:AddLine(when and ("First done " .. when .. " by " .. name) or ("Done by " .. name), 1, 0.82, 0, true)
	return true
end

function J.AddAccountLines(tooltip, entry)
	if not entry then return end
	J.AddFirstDoneLine(tooltip, entry.first)
	if J.StageLocked(entry.era) then
		local c = J.LOCK_LINE_COLOR
		tooltip:AddLine(J.LockLine(entry.era), c[1], c[2], c[3], true)
	end
end

function J.CountIn(entry, view)
	if not entry then return 0, 0 end
	if view == "C" or entry.scope == "character" then
		local side = J.PlayerFaction()
		if J.OtherFaction(entry) or J.OtherRace(entry) or J.OtherClass(entry) or ((view == "A" or view == "H") and side ~= view) then return 0, 0 end
		return entry.doneHere and 1 or 0, 1
	end
	if view == "A" or view == "H" then
		local f = J.EntryFaction(entry)
		if f and f ~= view then return 0, 0 end
		return entry.by and entry.by[view] and 1 or 0, 1
	end
	if entry.scope == "faction" then
		local doneA, totalA = J.CountIn(entry, "A")
		local doneH, totalH = J.CountIn(entry, "H")
		return doneA + doneH, totalA + totalH
	end
	return J.DoneOnAccount(entry) and 1 or 0, 1
end

function J.InView(entry, view)
	return select(2, J.CountIn(entry, view)) > 0
end

function J.DoneIn(entry, view)
	local done, total = J.CountIn(entry, view)
	return total > 0 and done == total
end

J.VIEW_ORDER = { "E", "H", "A", "C" }
J.VIEW_NAMES = { E = "Account", H = "Horde", A = "Alliance", C = "Character" }
local VIEWS = { E = true, H = true, A = true, C = true }
local registeredViews = {}

function J.OwnFaction()
	return J.PlayerFaction() or "A"
end

function J.MasterView()
	local v = JournalDB and JournalDB.masterView
	return VIEWS[v] and v or "E"
end

function J.SetMasterView(view, key)
	if not VIEWS[view] or not JournalDB then return end
	JournalDB.masterView = view
	J.Fire("COMPLETION_VIEW", key, view)
	J.Fire("MASTER_VIEW", view)
end

-- Each character had a choice of its own until 2026-12-30: the first one to log in after that gives its own to all.
J.On("LOGIN", function ()
	if not JournalDB or not JournalCharDB then return end
	JournalDB.masterView = JournalDB.masterView or JournalCharDB.masterView
	JournalCharDB.masterView = nil
end)

function J.RegisterViews(key, views)
	registeredViews[key] = views
end

function J.ViewsOf(key)
	return registeredViews[key]
end

function J.ViewFor(key)
	local choice = J.MasterView()
	local views = registeredViews[key]
	if not views or views[choice] then return choice end
	local own = J.OwnFaction()
	local other = own == "A" and "H" or "A"
	local order = (choice == "A" or choice == "H") and { "E", "C", own, other } or { own, "E", "C", other }
	for _, v in ipairs(order) do
		if views[v] then return v end
	end
	return choice
end

function J.CompletionView(key, default)
	if not registeredViews[key] and not (JournalDB and JournalDB.masterView) then return default or "E" end
	return J.ViewFor(key)
end

function J.SetCompletionView(key, view)
	J.SetMasterView(view, key)
end

-- done and total added up over what test takes of a list (all of it without one); count(entry) gives an entry's two, nil for none.
function J.SumCounts(list, test, count)
	local done, total = 0, 0
	for _, e in ipairs(list or {}) do
		if not test or test(e) then
			local d, t = count(e)
			done, total = done + (d or 0), total + (t or 0)
		end
	end
	return done, total
end

-- The characters of a list ({ me, team = "A" or "H" }) that a view shows. meFirst: this one before the others.
function J.CharactersIn(list, view, meFirst)
	local out = {}
	for _, c in ipairs(list or {}) do
		if view == "E" or (view == "C" and c.me) or c.team == view then table.insert(out, meFirst and c.me and 1 or #out + 1, c) end
	end
	return out
end

function J.CountDone(list, view)
	if view then
		local c = { done = 0, total = 0 }
		for _, e in ipairs(list or {}) do
			local done, total = J.CountIn(e, view)
			c.done, c.total = c.done + done, c.total + total
		end
		return c
	end
	local c = { account = 0, total = 0, here = 0, hereTotal = 0 }
	for _, e in ipairs(list or {}) do
		c.total = c.total + 1
		if J.DoneOnAccount(e) then c.account = c.account + 1 end
		if not J.OtherFaction(e) and not J.OtherRace(e) and not J.OtherClass(e) then
			c.hereTotal = c.hereTotal + 1
			if e.doneHere then c.here = c.here + 1 end
		end
	end
	return c
end

function J.TotalsText(c)
	return "Account " .. c.account .. "/" .. c.total .. " - This character " .. c.here .. "/" .. c.hereTotal
end
