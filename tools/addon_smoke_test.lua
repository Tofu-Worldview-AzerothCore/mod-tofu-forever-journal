-- Smoke test for the Journal addon outside the game: stubs just enough of the 3.3.5a API,
-- loads the addon in .toc order and answers its requests with a fake mod-forever-journal server,
-- then walks every page and tab.
-- Usage (any Lua 5.3+): lua tools/addon_smoke_test.lua addon/Journal

local dir = arg[1] or "addon/Journal"
-- Run by itself (tools/layout_test.py included), and not cut into another test: a command the fake server doesn't know is then an error.
local alone = tostring(arg[0]):find("addon_smoke_test.lua", 1, true) ~= nil
unpack = table.unpack
bit = {
	band = function (a, b) return math.floor(a) & math.floor(b) end,
	bor = function (a, b) return math.floor(a) | math.floor(b) end,
}
function wipe(t) for k in pairs(t) do t[k] = nil end return t end

local now = 0
function GetTime() return now end

local errors = 0
local function report(where, err)
	errors = errors + 1
	print("ERROR in " .. where .. ": " .. tostring(err))
end

-----------------------------------------
-- frames: tables with scripts; unknown methods are no-ops returning nil

local frameMeta = {}
local allFrames = {}
local attached = 0 -- the client draws the frames in a scroll child in the order they were attached to it, whatever their levels
local function newObject(kind, name, parent)
	local o = { __kind = kind, __name = name, __scripts = {}, __shown = true, __text = "", __width = 100, __height = 500,
		__parent = parent, __enabled = true }
	setmetatable(o, frameMeta)
	if name then _G[name] = o end
	attached = attached + 1
	o.__attached = attached
	table.insert(allFrames, o)
	return o
end

local methods = {}
function methods:SetScript(event, fn) self.__scripts[event] = fn end
function methods:GetScript(event) return self.__scripts[event] end
function methods:HookScript(event, fn)
	local old = self.__scripts[event]
	self.__scripts[event] = function (...) if old then old(...) end fn(...) end
end
function methods:SetAttribute(name, value) self.__attributes = rawget(self, "__attributes") or {} self.__attributes[name] = value end
function methods:GetAttribute(name) local all = rawget(self, "__attributes") return all and all[name] end
function methods:Show() local was = self.__shown; self.__shown = true; if not was and self.__scripts.OnShow then self.__scripts.OnShow(self) end end
function methods:Hide() local was = self.__shown; self.__shown = false; if was and self.__scripts.OnHide then self.__scripts.OnHide(self) end end
function methods:IsShown() return self.__shown end
function methods:IsVisible()
	local f = self
	while f do
		if not rawget(f, "__shown") then return false end
		f = rawget(f, "__parent")
	end
	return true
end
function methods:SetText(t)
	local old = self.__text
	self.__text = t == nil and "" or tostring(t)
	-- Like the client: an edit box's OnTextChanged runs at once, also for text set from code.
	if self.__kind == "EditBox" and old ~= self.__text and self.__scripts.OnTextChanged then
		self.__scripts.OnTextChanged(self)
	end
end
function methods:SetPoint() self.__points = (rawget(self, "__points") or 0) + 1 end
function methods:ClearAllPoints() self.__points = 0 end
function methods:GetNumPoints() return rawget(self, "__points") or 0 end
function methods:GetText() return self.__text end
function methods:SetChecked(c) self.__checked = c and 1 or nil end
function methods:GetChecked() return rawget(self, "__checked") end
function methods:GetWidth() return self.__width end
function methods:GetHeight() return self.__height end
function methods:SetWidth(w) self.__width = w end
function methods:SetHeight(h) self.__height = h end
function methods:SetSize(w, h) self.__width, self.__height = w, h end
function methods:GetName() return self.__name end
function methods:GetFrameLevel()
	local own = rawget(self, "__level")
	if own then return own end
	local p = rawget(self, "__parent")
	return p and p.GetFrameLevel and p:GetFrameLevel() + 1 or 1
end
function methods:SetFrameLevel(l) self.__level = l end
function methods:GetObjectType() return self.__kind end
function methods:GetRegions() return end
function methods:CreateTexture() return newObject("Texture", nil, self) end
function methods:CreateFontString() return newObject("FontString", nil, self) end
function methods:Enable() self.__enabled = true end
function methods:Disable() self.__enabled = false end
function methods:IsEnabled() return self.__enabled and 1 or nil end
function methods:GetParent() return rawget(self, "__parent") end
function methods:SetParent(p) attached = attached + 1 self.__parent, self.__attached = p, attached end
function methods:GetEffectiveScale() return 1 end
function methods:GetPoint()
	if rawget(self, "__point") then return table.unpack(self.__point) end
	return "TOPLEFT", UIParent, "TOPLEFT", 10, -10
end
function methods:SetPoint(...) self.__point = { ... } end
function methods:GetStringHeight() return 14 * math.max(1, math.ceil(#(self.__text or "") / 60)) end
function methods:GetStringWidth() return 6 * #(self.__text or "") end
function methods:GetVerticalScroll() return self.__vscroll or 0 end
function methods:SetVerticalScroll(v) self.__vscroll = v end
-- A slider runs OnValueChanged on every SetValue, from code or the mouse.
function methods:SetValue(v) self.__value = v; if self.__scripts.OnValueChanged then self.__scripts.OnValueChanged(self, v) end end
function methods:GetValue() return rawget(self, "__value") or 0 end
function methods:SetBackdrop(b) self.__backdrop = b end
-- A texture path "loads" unless it names something the test says is missing.
function methods:SetTexture(path) self.__texture = path; return not (type(path) == "string" and path:find("MISSING")) and 1 or nil end
function methods:GetTexture() return self.__texture end
function methods:GetFontString()
	if not rawget(self, "__fs") then self.__fs = newObject("FontString", nil, self) end
	return self.__fs
end
function methods:SetTextColor(r, g, b) self.__color = { r, g, b } end
function methods:GetTextColor() local c = rawget(self, "__color") or { 1, 1, 1 } return c[1], c[2], c[3] end
function methods:GetCenter() return 500, 400 end
function methods:HasFocus() return rawget(self, "__focus") end
function methods:SetFocus() self.__focus = true end
function methods:ClearFocus() self.__focus = nil end
-- Model frames: a creature shows (GetModel names a file) only once the client has it cached.
local cachedCreatures = { [308] = true, [7385] = true, [639] = true }
local creatureRecordsSent = {}
function methods:SetModelScale(scale) self.__scale = scale end
function methods:SetPosition(depth, x, y) self.__x, self.__y = x, y end
function methods:SetFacing(facing) self.__facing = facing end
function methods:SetCreature(entry) self.__scaleAtLoad = self.__scale; self.__creature = entry end
function methods:ClearModel() self.__creature = nil end
function methods:GetModel()
	local c = rawget(self, "__creature")
	return c and cachedCreatures[c] and ("Creature\\C" .. c .. ".m2") or ""
end
function methods:SetLight(on, omni, x, y, z, ambient) self.__ambient = ambient end
frameMeta.__index = function (t, k)
	if methods[k] then return methods[k] end
	if type(k) == "string" and k:match("^%u") then return function () end end
	return nil
end

function CreateFrame(kind, name, parent, template)
	local f = newObject(kind, name, parent)
	if name and template then
		if template:find("Check") then _G[name .. "Text"] = newObject("FontString", nil, f) end
		if template:find("OptionsSlider") then for _, part in ipairs({ "Text", "Low", "High" }) do _G[name .. part] = newObject("FontString", nil, f) end end
		if template:find("ScrollFrame") then _G[name .. "ScrollBar"] = newObject("Slider", nil, f) end
	end
	return f
end

math.atan2 = math.atan2 or math.atan -- the client's Lua 5.1 has it
UnitCastingInfo = UnitCastingInfo or function () end
ClearOverrideBindings = ClearOverrideBindings or function () end
SetOverrideBindingClick = SetOverrideBindingClick or function () end
function InCombatLockdown() return false end
-- the reputation window: nothing met, nothing on its bar
GetNumFactions = GetNumFactions or function () return 0 end
GetWatchedFactionInfo = GetWatchedFactionInfo or function () end
function UnitAffectingCombat() return nil end
local played
function PlaySound(name) played = name end
function GetMoney() return 300000 end
local modified = {}
function IsModifiedClick(what) return modified[what] or false end
function IsShiftKeyDown() return modified.SHIFT or false end
function IsControlKeyDown() return modified.CTRL or false end
function IsAltKeyDown() return modified.ALT or false end
-- No macros; tools/click_cast_test.lua has some.
function GetNumMacros() return 0, 0 end
function GetMacroInfo() end
local inserted
function ChatEdit_InsertLink(link) inserted = link return true end
function ChatFrame_OpenChat() end
local dressedUp
function DressUpItemLink(link) dressedUp = link end
local lastMenu
function EasyMenu(items) lastMenu = items end
function CloseDropDownMenus() end
function UnitName() return "Tester" end
function GetRealmName() return "Evermore" end
function UnitRace() return "Human", "Human" end
function UnitLevel() return 22 end
function UnitClass() return "Warrior", "WARRIOR" end
function UnitSex() return 2 end
function GetLocale() return "enUS" end
local inInstance = false
function IsInInstance() return inInstance end
-- the client's own map: on no zone, until a test puts the player on one
function SetMapToCurrentZone() end
function GetMapInfo() end
function GetPlayerMapPosition() return 0, 0 end
function GetPlayerFacing() return 0 end
function GetCurrentMapDungeonLevel() return 0 end
function GetItemIcon() return "Interface\\Icons\\X" end
local cursorX, buttonsDown = 0, {}
function GetCursorPosition() return cursorX, 0 end
function IsMouseButtonDown(button) return buttonsDown[button] end
local mouseFocus
function GetMouseFocus() return mouseFocus end
function time(when) return when and os.time(when) or math.floor(now or 0) end
date = date or os.date
function GetQuestDifficultyColor() return { r = 1, g = 1, b = 0 } end
function PanelTemplates_TabResize() end
function PanelTemplates_SelectTab(t) t.__selected = true end
function PanelTemplates_DeselectTab(t) t.__selected = false end
function SetPortraitToTexture(tex, path) tex.__portrait = path end
function GameTooltip_ShowCompareItem() end
-- FrameXML's GameTooltip colours (the stock look reads them).
TOOLTIP_DEFAULT_COLOR = { r = 1, g = 1, b = 1 }
TOOLTIP_DEFAULT_BACKGROUND_COLOR = { r = 0.09, g = 0.09, b = 0.19 }
-- As 3.3.5's: the client hands the Dungeon Finder's info out as one table per LFG id, and
-- FrameXML's LFGGetDungeonInfoByID only reads LFGDungeonInfo, which stays nil until the Dungeon
-- Finder list has been opened.
function GetLFDChoiceInfo(into)
	into = into or {}
	local tex = { [6] = "DEADMINES", [18] = "SCARLETMONASTERY", [159] = "NAXXRAMAS" }
	for id = 1, 300 do into[id] = { "x", 1, 1, 1, 1, 1, 1, 0, 1, tex[id] or "MISSING", 0, 5 } end
	return into
end
function LFGGetDungeonInfoByID(id) return LFGDungeonInfo[id] end
-- The Dungeon Finder (TofuLfd.lua): two groups of dungeons and two random ones, as FrameXML's LFDFrame.lua and LFGFrame.lua keep them. LFG is what a test changes; LFG.said, what the addon told the game.
LFG = { mode = nil, roles = { false, true, false, false }, random = { [258] = true, [261] = true }, said = {}, level = nil }
do
	local function say(...) table.insert(LFG.said, table.concat({ ... }, " ")) end
	local function const(v) return function () return v end end
	LFG_RETURN_VALUES = { name = 1, typeID = 2, minLevel = 3, maxLevel = 4, recLevel = 5, minRecLevel = 6, maxRecLevel = 7, expansionLevel = 8, groupID = 9, texture = 10, difficulty = 11, maxPlayers = 12 }
	TYPEID_HEROIC_DIFFICULTY, EXPANSION_LEVEL = 5, 2
	local INFO = { [-2] = { "Classic Dungeons", 0 }, [-5] = { "Lich King Heroic", 5 }, [6] = { "The Deadmines", 1, 15, 25, 18, 0, 0, 0, -2 }, [18] = { "Scarlet Monastery - Library", 1, 28, 42, 32, 0, 0, 0, -2 }, [204] = { "Ahn'kahet: The Old Kingdom", 5, 80, 80, 80, 0, 0, 2, -5 },
		[258] = { "Random Classic Dungeon", 6, 15, 60, 20, 0, 0, 0, 0, "", 0, 5, "" }, [261] = { "Random Lich King Heroic", 6, 15, 80, 20, 0, 0, 2, 0, "", 1, 5, "" } }
	LFGQueuedForList, LFGEnabledList, LFGLockList, LFGCollapseList, LFDHiddenByCollapseList = {}, { [6] = true }, { [18] = 2 }, {}, {}
	local byId = LFGGetDungeonInfoByID
	function LFGGetDungeonInfoByID(id) return LFG.on and INFO[id] or byId(id) end
	function LFGIsIDHeader(id) return id < 0 end
	local function groups()
		for _, h in ipairs({ -2, -5 }) do
			local on, off, open = 0, 0, false
			for id, i in pairs(INFO) do if i[9] == h and not LFGLockList[id] then open = true if LFGEnabledList[id] then on = on + 1 else off = off + 1 end end end
			LFGLockList[h], LFGEnabledList[h] = not open, on == 0 and 0 or off == 0 and 2 or 1
		end
	end
	function LFDQueueFrame_Update()
		LFG.on = true
		LFDDungeonList, LFDHiddenByCollapseList = {}, {}
		for _, id in ipairs({ -2, 6, 18, -5, 204 }) do table.insert(id > 0 and LFGCollapseList[INFO[id][9]] and LFDHiddenByCollapseList or LFDDungeonList, id) end
		groups()
	end
	function LFDList_SetHeaderCollapsed(id, on) LFGCollapseList[id] = on LFDQueueFrame_Update() end
	function LFDList_SetDungeonEnabled(id, on) LFGEnabledList[id] = on end
	function LFDList_SetHeaderEnabled(id, on) for d, i in pairs(INFO) do if i[9] == id then LFGEnabledList[d] = on end end end
	function LFDConstructDeclinedMessage() return "You must obtain better gear." end
	function LFD_IsEmpowered() return GetNumPartyMembers() == 0 or IsPartyLeader() end
	function GetLFGMode() return LFG.mode end
	function GetLFGRoles() return table.unpack(LFG.roles) end
	function SetLFGRoles(...) LFG.roles = { ... } say("roles") end
	function GetAvailableRoles() return true, false, true end
	function GetNumRandomDungeons() return 2 end
	function GetLFGRandomDungeonInfo(i) local id = i == 1 and 258 or 261 return id, INFO[id][1] end
	function IsLFGDungeonJoinable(id) return LFG.random[id] end
	function GetRandomDungeonBestChoice() return LFG.random[261] and 261 or 258 end
	function GetLFGDungeonInfo(id) return table.unpack(INFO[id] or {}, 1, 14) end
	function GetLFGDungeonRewards(id) return LFG.done, 220000, 500, 0, 1000, 1 end
	function GetLFGDungeonRewardInfo() return "Emblem of Frost", "Interface\\Icons\\X", 2 end
	function GetLFGDungeonRewardLink() return "|Hitem:49426|h[Emblem of Frost]|h" end
	function GetTexCoordsForRole() return 0, 1, 0, 1 end
	GetBackgroundTexCoordsForRole = GetTexCoordsForRole
	function GetLFGDeserterExpiration() return LFG.deserter end
	function GetLFGRandomCooldownExpiration() return LFG.cooldown end
	UnitHasLFGDeserter, UnitHasLFGRandomCooldown = const(nil), function () return LFG.tired end
	function CanPartyLFGBackfill() return LFG.lost end
	function GetPartyLFGBackfillInfo() return "Gundrak", 216, 1 end
	for _, name in ipairs({ "ClearAllLFGDungeons", "SetLFGDungeon", "JoinLFG", "LeaveLFG", "PartyLFGStartBackfill", "RequestLFDPlayerLockInfo", "RequestLFDPartyLockInfo" }) do _G[name] = function (...) say(name, ...) end end
	StaticPopup_Hide = StaticPopup_Hide or function () end
	SecondsToTime = SecondsToTime or function (s) return math.floor(s / 60) .. " Min" end
	TANK, HEALER, DAMAGER, GUIDE, SPECIFIC_DUNGEONS, YES, HIDE = "Tank", "Healer", "Damage", "Guide", "Specific Dungeons", "Yes", "Hide"
	ROLE_DESCRIPTION1, ROLE_DESCRIPTION2, ROLE_DESCRIPTION3, GUIDE_TOOLTIP = "Deals damage.", "Protects allies.", "Heals allies.", "Has dungeon experience."
	YOUR_CLASS_MAY_NOT_PERFORM_ROLE, YOU_MAY_NOT_QUEUE_FOR_THIS, YOU_MAY_NOT_QUEUE_FOR_DUNGEON = "Your class may not perform this role.", "You may not queue for this.", "You may not queue for this dungeon."
	LFG_TYPE_RANDOM_DUNGEON, LFD_REWARDS, MONEY_COLON, EXPERIENCE_COLON = "Random Dungeon", "Rewards", "Money:", "Experience:"
	LFD_RANDOM_EXPLANATION = "Using the Dungeon Finder to do a Random Dungeon will earn you extra rewards."
	LFD_RANDOM_REWARD_EXPLANATION1, LFD_RANDOM_REWARD_EXPLANATION2 = "The first random dungeon that you complete each day will earn you:", "Random dungeons which you complete subsequent to the first each day will earn you:"
	LFD_RANDOM_REWARD_PUG_EXPLANATION = "You will also receive the following rewards. They scale with the number of random players included in your group:"
	LFD_LEVEL_FORMAT_SINGLE, LFD_LEVEL_FORMAT_RANGE = "(%d)", "(%d - %d)"
	LEAVE_QUEUE, JOIN_AS_PARTY, FIND_A_GROUP, DESERTER, ON_COOLDOWN, READY = "Leave Queue", "Join as Party", "Find Group", "Deserter", "On Cooldown", "Ready"
	NO_LFD_WHILE_LFR = "You may not queue for a Dungeon while you are listed in the Raid Browser."
	LFG_OFFER_CONTINUE = "A player has left your Dungeon group. Would you like to find another player to finish %s?"
	LFG_DESERTER_YOU, LFG_DESERTER_OTHER = "You recently deserted a Dungeon Finder group and may not queue again for:", "One of your group members has recently deserted a Dungeon Finder group and may not yet queue for another."
	LFG_RANDOM_COOLDOWN_YOU, LFG_RANDOM_COOLDOWN_OTHER = "You recently queued for a Random Dungeon.\nYou may queue for another in:", "One of your group members has recently queued for a Random Dungeon and may not yet queue for another."
end
local bindings = {}
function GetBindingAction(key) return bindings[key] or "" end
function SetBinding(key, action) bindings[key] = action end
function SaveBindings() end
function GetCurrentBindingSet() return 1 end
function GetBindingKey(action) for k, a in pairs(bindings) do if a == action then return k end end end
function select(n, ...) if n == "#" then return #{ ... } end return table.unpack({ ... }, n) end
function UnitFactionGroup() return "Alliance" end
function FauxScrollFrame_GetOffset(f) return rawget(f, "__offset") or 0 end
function FauxScrollFrame_SetOffset(f, o) f.__offset = o end
function FauxScrollFrame_Update(f, total, shown) f.__total = total end
function FauxScrollFrame_OnVerticalScroll(f, value, h, fn) f.__offset = math.floor(value / h + 0.5) fn() end
-- The character's mounts and pets: (creature, name, spell, icon, active)
local companions = { MOUNT = { { 308, "Black Stallion", 470, "Interface\\Icons\\M", false } },
	CRITTER = { { 7385, "Bombay Cat", 10673, "Interface\\Icons\\P", false } } }
function GetNumCompanions(kind) return #companions[kind] end
function GetCompanionInfo(kind, i) return table.unpack(companions[kind][i]) end
local called
function CallCompanion(kind, i) called = kind .. ":" .. i; companions[kind][i][5] = true end
function DismissCompanion(kind) called = "dismiss:" .. kind for _, c in ipairs(companions[kind]) do c[5] = false end end
local picked
function PickupCompanion(kind, i) picked = kind .. ":" .. i end
function PickupItem(id) picked = "item:" .. id end
-- Tofu (C8): the bags hold Orb of Deception (1973) in backpack slot 1; the cursor and hooks for trophy slots.
local cursorItem
NUM_BAG_SLOTS = 4
function GetContainerNumSlots(bag) return bag == 0 and 16 or 0 end
function GetContainerItemLink(bag, slot) if bag == 0 and slot == 1 then return "|cff0070dd|Hitem:1973:0:0:0:0:0:0:0:80|h[Orb of Deception]|h|r" end end
function PickupContainerItem(bag, slot) picked = "bag:" .. bag .. ":" .. slot; cursorItem = (bag == 0 and slot == 1) and 1973 or nil end
function GetCursorInfo() if cursorItem then return "item", cursorItem, "item:" .. cursorItem end end
function ClearCursor() cursorItem = nil end
function GetItemCount(id) return id == 1973 and 1 or 0 end
function hooksecurefunc(owner, name, fn)
	if type(owner) ~= "table" then owner, name, fn = _G, owner, name end
	local orig = owner[name] or function () end
	owner[name] = function (...) local r = { orig(...) } fn(...) return table.unpack(r) end
end
function IsMounted() return false end
-- Orb of Deception (1973) is a trinket, not worn.
function IsEquippableItem(id) return id == 1973 end
function IsEquippedItem() return false end
function Dismount() end
function GetAchievementInfo(id) return id, "Leeroy!", 10, false, nil, nil, nil, "Defeat 50 whelps.", 0, "Interface\\Icons\\A" end
function GetAddOnInfo(name) if name == "DungeonJournal" then return "DungeonJournal", "Dungeon Journal", "", 1 end end
local disabledAddon
function DisableAddOn(name) disabledAddon = name end
function IsAddOnLoaded() return true end

ITEM_QUALITY_COLORS = {}
for i = 0, 7 do ITEM_QUALITY_COLORS[i] = { r = 1, g = 1, b = 1, hex = "|cffffffff" } end
INVTYPE_CHEST, INVTYPE_HEAD, INVTYPE_WEAPON = "Chest", "Head", "One-Hand"
LOCALIZED_CLASS_NAMES_MALE = { WARRIOR = "Warrior", MAGE = "Mage" }
RAID_CLASS_COLORS = { WARRIOR = { r = 0.78, g = 0.61, b = 0.43 }, MAGE = { r = 0.41, g = 0.8, b = 0.94 } }
UIParent = newObject("Frame", "UIParent")
-- Nobody else around: no guild, friends, or group. tools/people_test.lua has its own.
function GetLootMethod() return "group" end
for _, name in ipairs({ "GetNumFriends", "GetNumIgnores", "GetNumGuildMembers", "GetNumPartyMembers", "GetNumRaidMembers", "GetNumWhoResults" }) do _G[name] = _G[name] or function () return 0 end end
for _, name in ipairs({ "IsInGuild", "GetFriendInfo", "GetIgnoreName", "ShowFriends", "GuildRoster", "IsPartyLeader", "IsRaidLeader", "IsRaidOfficer", "HasLFGRestrictions", "SetWhoToUI", "ToggleFriendsFrame", "UnitIsPartyLeader", "GetPartyMember", "GetGuildRosterMOTD", "CanEditMOTD", "CanGuildInvite", "GetGuildRosterShowOffline", "SetGuildRosterShowOffline" }) do _G[name] = _G[name] or function () end end
UnitIsConnected = UnitIsConnected or function () return 1 end
-- A character without spells, talents, or a pet; tools/spells_test.lua and tools/talents_test.lua have their own.
BOOKTYPE_SPELL, BOOKTYPE_PET = "spell", "pet"
-- No pet is out; tools/char_pet_test.lua has one.
UnitExists = UnitExists or function (unit) return unit == "player" end
for _, name in ipairs({ "HasPetUI", "HasPetSpells", "GetPetActionInfo", "IsSpellKnown", "UnitIsDead", "PetCanBeRenamed", "PetCanBeDismissed", "GetPetHappiness" }) do _G[name] = _G[name] or function () return nil end end
for _, name in ipairs({ "GetNumSpellTabs", "GetNumTalentTabs", "GetUnspentTalentPoints", "GetGroupPreviewTalentPointsSpent", "GetNumTalents" }) do _G[name] = _G[name] or function () return 0 end end
for _, name in ipairs({ "GetNumTalentGroups", "GetActiveTalentGroup" }) do _G[name] = _G[name] or function () return 1 end end
for _, name in ipairs({ "GetCVarBool", "HasPetSpells", "RegisterStateDriver", "SecureHandlerSetFrameRef", "SecureHandlerWrapScript", "GetGlyphSocketInfo", "IsCurrentSpell", "UnitAura", "ToggleTalentFrame", "ToggleSpellBook" }) do _G[name] = _G[name] or function () end end
GetCVar = GetCVar or function () return "0" end
SetCVar = SetCVar or function () end
SpellbookMicroButton = newObject("Button", "SpellbookMicroButton")
CharacterMicroButton = newObject("Button", "CharacterMicroButton")
UnitIsDeadOrGhost = UnitIsDeadOrGhost or function () end
WorldFrame = newObject("Frame", "WorldFrame")
Minimap = newObject("Frame", "Minimap")
GameTooltip = newObject("GameTooltip", "GameTooltip")
local tipLines = {}
function GameTooltip:SetOwner(owner) tipLines = {} self.__owner = owner end
function GameTooltip:IsOwned(f) return self.__owner == f end
function GameTooltip:AddLine(text) table.insert(tipLines, tostring(text)) end
function GameTooltip:AddDoubleLine(a, b) table.insert(tipLines, tostring(a) .. " | " .. tostring(b)) end
local chatLines = {}
DEFAULT_CHAT_FRAME = { AddMessage = function (_, m) print("  [chat] " .. m); table.insert(chatLines, m) end }
local function chatShown(pattern)
	for _, m in ipairs(chatLines) do if m:find(pattern) then return true end end
	return false
end
GameFontHighlightSmall, GameFontNormal, GameFontHighlight = {}, {}, {}
GameFontNormalSmall, GameFontNormalLarge, GameFontHighlightLarge, GameFontDisable, GameFontDisableSmall = {}, {}, {}, {}, {}
function GameFontNormal:GetFont() return "Fonts\\FRIZQT__.TTF", 12 end
SlashCmdList, UISpecialFrames = {}, {}

-- The scan tooltip: spell descriptions come back as gold lines, like the real one.
local spellText = {
	[5145] = { "Arcane Explosion", "Sends a wave of arcane energy." },
	[6432] = { "Smite Stomp", "Knocks down nearby enemies." },
	[9999] = { "Hidden Trigger" }, -- no description: left out
}
local origCreate = CreateFrame
function CreateFrame(kind, name, parent, template)
	local f = origCreate(kind, name, parent, template)
	if kind == "GameTooltip" and name then
		local lines = {}
		for i = 1, 4 do lines[i] = newObject("FontString", name .. "TextLeft" .. i, f) end
		function f:SetHyperlink(link)
			for i = 1, 4 do lines[i]:SetText(""); lines[i].__color = { 1, 1, 1 } end
			self.__n = 0
			local spell = tonumber(link:match("spell:(%d+)"))
			local s = spell and spellText[spell]
			if s then
				lines[1]:SetText(s[1])
				lines[2]:SetText("Instant")
				self.__n = 2
				if s[2] then
					lines[3]:SetText(s[2])
					lines[3].__color = { 1, 0.82, 0 }
					self.__n = 3
				end
			end
		end
		function f:NumLines() return self.__n or 0 end
	end
	return f
end

-----------------------------------------
-- the game's items and spells

local items = { [5191] = { "Cruel Barb", 3 }, [5193] = { "Cape of the Brotherhood", 3 }, [2874] = { "Unsent Letter", 1 },
	[1973] = { "Orb of Deception", 3 }, [13379] = { "Piccolo of the Flaming Fire", 3 }, [2411] = { "Black Stallion Bridle", 1 } }
function GetItemInfo(item)
	local id = type(item) == "number" and item or tonumber(tostring(item):match("item:(%d+)"))
	local d = id and items[id]
	if not d then return nil end
	return d[1], "|cff0070dd|Hitem:" .. id .. ":0:0:0:0:0:0:0:0|h[" .. d[1] .. "]|h|r", d[2], 20, 15, "Weapon", "Swords", 1, "", "Interface\\Icons\\X", 100
end
local worn = {}
function GetInventoryItemID(_, slot) return worn[slot] end
-- 7777 and 8888 have no description in the client: the server writes one.
local spellNames = { [5145] = "Arcane Explosion", [6432] = "Smite Stomp", [9999] = "Hidden Trigger", [6603] = "Attack",
	[7777] = "Berserk", [8888] = "Shadow Prison", [7778] = "Hard Enrage", [7779] = "Blank Mechanic",
	[470] = "Black Stallion", [458] = "Brown Horse", [32244] = "Blue Wind Rider", [10673] = "Bombay Cat", [10674] = "Cornish Rex Cat",
	[27241] = "Gurky", [90615] = "Twilight Witch's Sweeper" }
function GetSpellInfo(id) return spellNames[id], nil, "Interface\\Icons\\S" end
StaticPopupDialogs = {}
local popup
function StaticPopup_Show(which, a1, a2, data) popup = { which = which, data = data } end
function StaticPopup_Hide(which) if popup and popup.which == which then popup = nil end end
ACCEPT, CANCEL = "Accept", "Cancel"
UIErrorsFrame = { messages = {} }
function UIErrorsFrame:AddMessage(text) table.insert(self.messages, text) end
function GetSpellLink(id) return "|Hspell:" .. id .. "|h[" .. tostring(spellNames[id]) .. "]|h" end

-----------------------------------------
-- events and the fake server

local outbox = {}
-- mod-pet-loot's auto-summon pick: the Pets tab asks it under its own prefix.
local petLoot = { outbox = {}, sent = {}, pick = 0, online = true }
-- mod-companion-auras: what the journal asked (the test answers by hand).
local compAuras = { sent = {} }
function SendAddonMessage(prefix, msg, channel)
	assert(channel == "WHISPER", "bad addon message")
	assert(#prefix + 1 + #msg <= 254, "addon message too long")
	if prefix == "PETLOOT" then
		table.insert(petLoot.outbox, msg)
		return
	end
	if prefix == "CompAuras" then
		table.insert(compAuras.sent, msg)
		return
	end
	assert(prefix == "JNL", "bad addon message prefix: " .. tostring(prefix))
	table.insert(outbox, msg)
end

local eventFrames = {}
function methods:RegisterEvent(e) eventFrames[e] = eventFrames[e] or {}; table.insert(eventFrames[e], self) end
function methods:UnregisterEvent() end
local function fire(event, ...)
	for _, f in ipairs(eventFrames[event] or {}) do
		local ok, err = pcall(f.__scripts.OnEvent, f, event, ...)
		if not ok then report(event, err) end
	end
end

local function reply(msg)
	assert(#msg <= 250, "server message too long: " .. #msg)
	fire("CHAT_MSG_ADDON", "JNL", msg, "WHISPER", "Tester")
end

-- Like the server's SendRows: as many rows per message as fit, never splitting one.
local function list(code, req, meta, rows)
	reply(code .. "R:" .. req .. (meta and (":" .. meta) or ""))
	local header = code .. "D:" .. req .. ":"
	local line = ""
	for _, row in ipairs(rows or {}) do
		if line ~= "" and #header + #line + 1 + #row > 240 then
			reply(header .. line)
			line = ""
		end
		line = line == "" and row or (line .. ";" .. row)
	end
	if line ~= "" then reply(header .. line) end
	reply(code .. "E:" .. req)
end

local counts = {}
-- The Wiki: page texts as sent, escaped (none has a %XX at a cut).
local wikiGeneration = 1
local wikiTexts = {
	[1] = "All of it.",
	[3] = "A tavern tale about boxes.%0A%0APlain words with `/journal` and [[Leveling > Challenge Rewards]].%0A%0A**Chances**%0A%7C Mount %7C Chance %7C%0A%7C Riding Turtle %7C 3.5%25 %7C%0A%0A- One%0A  - Deeper [[pet box]]%0A%0ALast [[No Such Page]].",
}
local trophyOrb = false -- Tofu (C8): the fake server's trophy slot for Orb of Deception
local ownedByHorde = false -- the fake server: a Horde character has the Wind Rider
local sent = {}
-- Sync's fake server state (TofuSync.lua), and the game's pop-up frame it mutes
local syncMap = { auto = false, places = 231, achievements = 3, paths = 1 } -- Exploration's own Sync
local syncAuto, syncMissing = true, 0
local takenChallenge -- the fake server gave Tester the challenge Exiled
local refused = {} -- the commands the fake server says no to
local overhaul -- the rows a step answers in place of the fake server's own, by command
AlertFrame = { events = { ACHIEVEMENT_EARNED = true }, RegisterEvent = function (f, e) f.events[e] = true end, UnregisterEvent = function (f, e) f.events[e] = nil end }
local echoOnly = false -- a realm without the module: the whisper to yourself just comes back
local servicesState -- the SVCS rows
local patchGeneration = 1
raidStage = 13 -- the character's own progression stage
local patchRows = { "P,1,3.3.5 - 1.2.1,12/25/26,Bags", "P,2,3.3.5 - 1.2.0,12/24/26,Patch Notes", "P,3,3.3.5 - 1.1.x,Before patch notes,Old" } -- the PNTL rows
local patchNews = {} -- the PNTN rows
local emptyLibrary = false -- the J answer: no books read yet
local function serve(msg)
	if echoOnly then
		fire("CHAT_MSG_ADDON", "JNL", msg, "WHISPER", "Tester")
		return
	end
	local args = {}
	for part in (msg .. ":"):gmatch("([^:]*):") do table.insert(args, part) end
	local cmd, req = args[1], args[2]
	counts[cmd] = (counts[cmd] or 0) + 1
	table.insert(sent, msg)
	print("  -> " .. msg)
	if refused[cmd] then
		reply("ERR:" .. req .. ":refused")
		return
	end
	if cmd == "HELLO" then
		assert(args[4] == "1", "HELLO without the addon's features: " .. msg)
		reply("HELLO:" .. req .. ":2:7679:4242:3")
	elseif cmd == "SVCS" then
		-- Character Services: what the Unstuck step sets (nothing by default: the page is closed)
		list("SVCS", req, servicesState and (#servicesState .. ":1") or "0:0", servicesState or {})
	elseif PETSTATS and (cmd == "CSTA" or cmd == "CSTE") then -- tools/char_pet_test.lua
		PETSTATS(cmd, req, args, list)
	elseif cmd:find("^CST") then
		-- No answer: Equipment and Attributes have tests of their own.
	elseif cmd == "SVCX" then
		list("SVCX", req, "0:1", {})
	elseif cmd == "SRVT" then
		list("SRVT", req, "0:1:" .. wikiGeneration .. ":0", tonumber(args[3]) ~= wikiGeneration and {
			"N,1,0,Collections,INV_Misc_Bag_10", "N,2,1,Codes,-", "N,3,2,Landro's Gift Box,-", "N,4,2,Pet Box,-", "N,5,0,Leveling,-", "N,6,5,Challenge Rewards,INV_Misc_Gift_02", "N,7,5,Stage 14%3A Ulduar,-", "N,8,5,Stage 1%3A Blackwing Lair,-" } or {})
	elseif cmd == "SRVP" then
		local text = wikiTexts[tonumber(args[3])]
		list("SRVP", req, "1:" .. wikiGeneration .. ":" .. args[3], text and { "1," .. text:sub(1, 40), "2," .. text:sub(41, 200), "3," .. text:sub(201) } or {})
	elseif cmd == "SRVG" then
		local text = args[3] == "14" and wikiTexts[7]
		list("SRVG", req, "0:" .. wikiGeneration .. ":" .. (text and 7 or 0) .. ":" .. raidStage, text and { "1," .. text } or {})
	elseif cmd == "SRVS" then
		list("SRVS", req, "2:" .. wikiGeneration, args[3] == "box" and { "4", "3", "1" } or {})
	elseif cmd == "PNTL" then
		list("PNTL", req, #patchRows .. ":" .. patchGeneration, patchRows)
	elseif cmd == "PNTP" then
		list("PNTP", req, "2:" .. patchGeneration, { "B," .. args[3] .. ",Added%3A bags%2C bigger", "B," .. args[3] .. ",Removed%3A rats" })
	elseif cmd == "PNTN" then
		list("PNTN", req, #patchNews .. ":" .. patchGeneration, patchNews)
	elseif cmd == "PNTS" then
		list("PNTS", req, "0:0", {})
	elseif cmd == "DMP" then
		-- the Deadmines, in front of Rhahk'Zor, facing north
		list("DMP", req, "36:-192.4:-448.9:54.4:0.00", {})
	elseif cmd == "D" then
		list("D", req, "3", {
			"I,6,36,0,0,15,25,19,6,Deadmines,Westfall",
			"V,6,0,0,0,5,15,0,Normal",
			"I,18,189,0,0,27,45,31,18,Scarlet Monastery,Tirisfal Glades",
			"W,18,0,18,27,37,Graveyard", "W,18,1,165,30,40,Library",
			"V,18,0,0,0,5,27,0,Normal",
			"I,159,533,1,2,80,83,80,159,Naxxramas,Dragonblight",
			"V,159,0,0,2,10,80,13,10 Player", "V,159,1,1,2,25,80,13,25 Player", "V,159,101,2,0,40,60,6,40 Player",
		})
	elseif cmd == "B" then
		if args[3] == "6" then
			list("B", req, "6:3", { "3,0,646,0,1,Mr. Smite", "6,0,639,0,1,Edwin VanCleef", "100,255,596,1,1,Miner Johnson" })
		elseif args[3] == "18" then
			list("B", req, "18:3", { "0,0,3983,0,1,Interrogator Vishas", "1,0,4543,0,1,Bloodmage Thalnos", "2,1,3974,0,1,Houndmaster Loksey" })
		else
			list("B", req, args[3] .. ":2", { "0,0,15956,0,7,Anub'Rekhan", "8,0,16063,2,7,The Four Horsemen" })
		end
	elseif cmd == "S" then
		list("S", req, args[3] .. ":3", { "V,0,0,0,1,7200,64", "R,0,L,10,1,-",
			"R,0,I,2874,0,Unsent Letter,0,D,639,Edwin VanCleef,The Deadmines,6,64,-,-",
			"R,0,Q,7761,0,Blackhand's Command,1,S,7761,Blackhand's Command,Blackrock Spire,6,64,Edwin VanCleef,the Orb of Command takes you in",
			"V,1,1,13,0,0,0", "V,101,1,6,0,0,0" })
	elseif cmd == "A" then
		list("A", req, args[3] .. ":" .. args[4] .. ":" .. args[5], {
			"U,639,20,3,3500,0,Edwin VanCleef", "E,639,7777,600", "S,639,5145,97,1500", "S,639,9999,0,0",
			"S,639,7777,16,0,Increases attack speed by 150%25. Lasts 5 min.",
			"S,639,8888,73728,0,Affects enemies within 28 yards.", "N,639,8888,Spread out%2C or else.",
			"S,639,7779,0,0,-", "R,-",
			"U,646,19,1,2000,1,Defias Companion", "E,646,7778,300", "S,646,6432,1024,0",
			"R,Gives a Defias Coin to everyone in the group.",
		})
	elseif cmd == "L" then
		list("L", req, args[3] .. ":" .. args[4] .. ":" .. args[5] .. ":3", {
			"5191,1650,16,1,1,3,2,7,13,24,19,6,Cruel Barb,0",
			"5193,2500,16,1,1,3,4,1,16,24,19,6,Cape of the Brotherhood,0",
			"2874,10000,1,1,1,1,12,0,0,1,0,6,Unsent Letter,0",
			"7230,800,0,1,1,3,4,4,5,24,19,6,Smite's Plate,0",
			-- a token for warriors, priests and druids; a sword only mages may use
			"29767,1500,80,1,1,4,15,0,0,70,0,6,Leggings of the Fallen Defender,1041",
			"50001,500,16,1,1,4,2,7,13,70,0,6,Mage Blade,128",
		})
	elseif cmd == "K" then
		list("K", req, args[3] .. ":3", { "30116,1,Q,4,120,Warbringer Legguards", "30117,16,Q,4,120,Legwraps of the Avatar",
			"30118,1024,V,4,120,Nordrassil Wrath-Kilt" })
	elseif cmd == "Q" then
		list("Q", req, args[3] .. ":3", {
			"Q,166,0,22,14,8,2650,1800,C,234,The Defias Brotherhood,Gryan Stoutmantle,Westfall",
			"R,166,-,5193*1/2874*1",
			"W,166,6",
			"Q,373,4,22,22,0,1200,0,I,2874,The Unsent Letter,Unsent Letter,Drops in the dungeon",
			"R,373,-,-",
			"Q,214,3,20,15,0,0,0,C,235,Red Silk Bandanas,Scout Riell,Westfall",
			"R,214,5191*1,-",
		})
	elseif cmd == "QD" then
		list("T", req, args[3], { "O,Kill Edwin VanCleef and bring his head to $N.", "K,639,1,Edwin VanCleef",
			"I,3637,1,Head of VanCleef", "P,155,1,The Defias Brotherhood" })
	elseif cmd == "H" then
		reply("H:" .. req .. ":159:101")
	elseif cmd == "R" then
		-- The server pushes the creature records; the client caches them as if it had asked.
		local n = 0
		for entry in args[3]:gmatch("%d+") do
			creatureRecordsSent[tonumber(entry)] = (creatureRecordsSent[tonumber(entry)] or 0) + 1
			cachedCreatures[tonumber(entry)] = true
			n = n + 1
		end
		reply("R:" .. req .. ":" .. n)
	elseif cmd == "OPENED" then
		-- the addon's answer to OPEN; nothing comes back
	elseif cmd == "N" then
		if args[3] == "R" then
			list("N", req, "1:1", { "197,225" })
		elseif args[3] == "S" then
			list("N", req, "1:1", { "3,C,4974,Aldwin Laughlin,Guard,Stormwind City,Trade District,-1,-1,-,-1,8,0" })
		elseif args[3] == "P" then
			list("N", req, "1:1", { "7,C,1346,Georgio Bolero,Tailoring Trainer,Stormwind City,-,436,640,-,312,2,4" })
		else
			list("N", req, "2:75", {
				"1,C,914,Ander Germaine,Warrior Trainer,Stormwind City,Old Town,790,710,-,140,1,0",
				"2,C,3169,Tarshaw Jaggedscar,Warrior Trainer,Orgrimmar,-,800,320,Kalimdor,-1,8,0",
			})
		end
	elseif cmd == "M" and args[3] == "N" then
		reply("M:" .. req .. ":ok:Ander Germaine <Warrior Trainer> - Stormwind City%2C Old Town (79%2C 71)%2C 140 yards north-east")
	elseif cmd == "M" then
		reply("M:" .. req .. ":ok:Westfall (42%2C 72)%2C 120 yards away")
	elseif cmd == "F" then
		list("F", req, "3", { "I,6", "B,6,6", "L,6,6,0,5191,1650,3" })
	elseif cmd == "C" then
		local rows = {
			M = { "458,284,5656,1,1,0,1,0,horse", "470,308,2411,1,1,0,1,0,wolf", "32244,22720,25475,3,6,0,1,8,windrider",
				"99999,1,1,1,0,0,1,0", -- 99999: a spell the client doesn't have
				"90615,1,90615,4,20,0,0,0" }, -- nothing gives it (unobtainable): hidden unless asked for
			P = { "10673,7385,8485,1,0,0,1,0", "10674,7384,8486,1,0,0,3,0" },
			T = { "1973,0,1973,3,0,0,2,0", "13379,0,13379,3,0,0,2,0" },
			A = { "5976,0,5976,1,0,0,1,0", "45,0,45,1,0,0,1,0" },
			K = { "159,0,159,1,0,0,1,0", "33447,0,33447,1,0,0,2,13" },
			U = { "4984,0,4984,3,0,0,2,0,movement", "38233,0,38233,1,128,0,64,13,cosmetic", "46779,0,46779,1,128,0,64,13,cosmetic" },
			F = { "6292,0,6292,1,0,0,128,0,held", "43627,0,43627,1,0,0,128,13,coin-gold" },
		}
		local got = rows[args[3]] or {} -- a kind without rows here is an empty list
		if args[4] == "2" then -- with where each is listed by source, and the headings
			local homes = { M = { [458] = "1-1", [470] = "64-54218", [32244] = "1-4" }, T = { [1973] = "2-1", [13379] = "2-2" }, U = { [4984] = "2-1", [38233] = "256-17", [46779] = "256-9" }, F = { [6292] = "128-0", [43627] = "128-0" } }
			local names = { M = { "N,1-1,0,City Mounts", "N,1-4,0,Other Vendors", "N,64-54218,0,Landro's Gift Box" }, T = { "N,2-1,0,Raids", "N,2-2,0,Dungeons" }, U = { "N,2-1,0,Raids", "N,256-9,0,Hallow's End", "N,256-17,0,Winter Veil" }, F = { "N,128-0,0,-" } }
			local out = {}
			for _, row in ipairs(names[args[3]] or {}) do table.insert(out, row) end
			for _, row in ipairs(got) do
				local _, commas = row:gsub(",", "")
				table.insert(out, row .. (commas == 7 and ",-" or "") .. "," .. (homes[args[3]] and homes[args[3]][tonumber(row:match("^%d+"))] or "0-0"))
			end
			got = out
		end
		list("C", req, args[3] .. ":" .. #got, got)
	elseif cmd == "NEAR" then -- as a server from before it: the addon asks W then; tools/sources_test.lua has one that knows it
		reply("ERR:" .. req .. ":unknown")
	elseif cmd == "W" and args[3] == "I" and args[4] == "54218" then
		list("W", req, "I:54218:2", { "V,0,900084,80000000,0,0,-,0,1,Meezlo Coinwhistle,GM Island,-,-,0,0,0,0,0", "H,1" })
	elseif cmd == "W" and args[3] == "M" and args[4] == "32244" then
		list("W", req, "M:32244:6", {
			"V,0,13217,0,50000,0,-,0,1,Thanthaldis Snowgleam,Alterac Mountains,-,Stormpike Guard,7,11,0,2,1",
			"D,1,1,0,0,0,0,1,0,Somebody,Westfall,255,-,1,42,1,0,-", "Q,2,7,80,0,1,0,World Event Dungeon - Coren Direbrew,-,-,2,1000000,-,0,0,Brewfest,1",
			"G,3,180662,50,0,0,0,1,Highland Mixed School,Terokkar Forest,255,-,5000,0,0,-,1", "I,4,54218,45,4490,0,-", "H,5",
		})
	elseif cmd == "W" then
		list("W", req, args[3] .. ":" .. args[4] .. ":3", {
			"V,0,384,1000000,0,0,-,0,1,Katie Hunter,Elwynn Forest,-",
			"D,1,30639,150,6,6,0,1,0,Edwin VanCleef,The Deadmines,0,-,639",
			"D,8,15954,100,159,3,0,1,0,Noth the Plaguebringer,Naxxramas,101,40 Player",
			"Q,2,166,22,9,1,1,The Defias Brotherhood,Gryan Stoutmantle,Westfall",
			"Q,2,9166,22,9,1,2,The Defias Brotherhood,Horde Giver,Orgrimmar", -- the Horde's version: one line
			"A,3,1234", "C,4,9999,202,250,Engineering,0,0,0", "T,5,2,20,0,0,1,12,Lord Grayson,Stormwind City",
			"N,6,Ask a GM%2C nicely.", "S,7,222,180,0", "B,8,5,60000000,0,1,Mister Chu,Booty Bay,Landro Longshot",
			"U,9,20,7,10000000,1,0,1,4,Mirabel Ashford,Stormwind City", "+,10,V,3",
		})
	elseif cmd == "QSTI" then
		-- Tofu: where a quest comes from
		if args[3] == "167" then
			reply("QSTIR:" .. req .. ":167:7")
			reply("QSTID:" .. req .. ":G,0,C,234,0,40,108,563,475,1,Gryan Stoutmantle,Sentinel Hill,The tower;G,1,G,55,1,17,380,520,300,0,Wanted Poster,Crossroads,-;Y,0,Finish The Defias Brotherhood first")
			reply("QSTID:" .. req .. ":E,Q,166,0,0,1,The Defias Brotherhood;E,R,72,9000,0,4200,Stormwind;N,q,155,0,0,0,The Defias Brotherhood;O,1,5")
			reply("QSTIE:" .. req)
		elseif args[3] == "865" then
			reply("QSTIR:" .. req .. ":865:2")
			reply("QSTID:" .. req .. ":I,5099;P,1,0,40,421,720,1")
			reply("QSTIE:" .. req)
		elseif args[3] == "13381" then
			reply("QSTIR:" .. req .. ":13381:2")
			reply("QSTID:" .. req .. ":G,0,C,32444,571,210,4522,-1,-1,0,Kibli Killohertz,-,-;U,1,It is turned off in this version of the game")
			reply("QSTIE:" .. req)
		elseif args[3] == "24890" then
			reply("QSTIR:" .. req .. ":24890:1")
			reply("QSTID:" .. req .. ":D,Finish another random dungeon on the same day")
			reply("QSTIE:" .. req)
		else
			reply("QSTIR:" .. req .. ":" .. args[3] .. ":1")
			reply("QSTID:" .. req .. ":G,0,C,1,0,40,108,500,500,1,Somebody,Sentinel Hill,-")
			reply("QSTIE:" .. req)
		end
	elseif cmd == "QAR" and QAR_ROWS then
		list("QAR", req, args[3] .. ":" .. #QAR_ROWS, QAR_ROWS)
	elseif cmd == "QAR" then
		-- Tofu: where a quest is done: two areas and a spot in Westfall, one across the border, and who takes it back
		if args[3] == "167" then
			reply("QARR:" .. req .. ":167:6")
			reply("QARD:" .. req .. ":E,0,C,234,0,40,108,563,475,1,Gryan Stoutmantle,Sentinel Hill,Westfall;A,K639,0,40,1,100_100_300_100_300_300_100_300;A,K639,0,40,1,600_600_700_600_650_700;A,I3637,0,40,1,500_200")
			reply("QARD:" .. req .. ":A,I3637,0,12,1,100_100_200_100_200_200;N,O,Deadmines")
			reply("QARE:" .. req)
		else
			reply("QARR:" .. req .. ":" .. args[3] .. ":0")
			reply("QARE:" .. req)
		end
	elseif cmd == "T" then
		-- 34 coins in the wallet, 5 in the bags; up for bid at 6,500g after 2 bids, 5h left.
		reply("T:" .. req .. ":34:5:65000000:2:18000")
	elseif cmd == "G" then
		-- Westfall is where the tester stands; Hellfire Peninsula is past their era (3). By zone (Z) the
		-- dungeon's and the class's quests are in zones, and the Dungeon Finder's under Miscellaneous.
		local rows = {
			"G,E,12,30,28,28,0,1,10,Elwynn Forest,A", "G,E,40,45,44,3,0,10,20,Westfall,A",
			"G,K,17,97,97,2,0,10,25,The Barrens,H", "G,K,331,92,92,0,0,18,30,Ashenvale,-",
			"G,O,3483,80,80,0,8,58,63,Hellfire Peninsula,-",
		}
		if args[4] == "Z" then
			table.insert(rows, "G,X,300000,26,26,1,0,15,70,Dungeon Finder,-")
			table.insert(rows, "G,X,400000,2,0,0,0,0,0,Unobtainable,-")
		else
			table.insert(rows, "G,D,300000,26,26,1,0,15,70,Dungeon Finder,-")
			table.insert(rows, "G,D,1581,6,6,1,0,16,22,The Deadmines,-")
			table.insert(rows, "G,C,100081,12,12,2,0,10,60,Warrior,-")
		end
		list("G", req, #rows .. ":40", rows)
	elseif cmd == "Z" then
		if args[3] == "300000" then
			list("Z", req, "300000:3:3", {
				"Q,24881,8,15,5,132,100,100,-,0,Random Classic Dungeon (15-15): first of the day,-,-,0,0", "R,24881,-,-", "V,24881,-,0,0,0,15,1001,0,-,0",
				"Q,24890,0,25,16,4,100,100,-,0,Random Classic Dungeon (16-25): another run,-,-,0,0", "R,24890,-,-", "V,24890,-,0,0,0,25,1002,0,-,0",
				"Q,24887,7,64,61,4,100,100,-,0,Random Burning Crusade Dungeon (58-64): first of the day,-,-,0,8", "R,24887,-,-", "V,24887,-,0,0,0,64,1001,0,-,0",
			})
			return
		elseif args[3] == "400000" then
			list("Z", req, "400000:2:2", {
				"Q,13381,6,80,77,0,100,0,C,32444,Watts My Target,Kibli Killohertz,-,0,0", "R,13381,-,-", "V,13381,-,0,0,0,0,0,0,-,0,0,1",
				"Q,8817,6,60,1,0,100,0,C,1,Battlefield Commendation,Somebody,-,0,0", "R,8817,-,-", "V,8817,-,0,0,0,0,0,0,-,0,0,6",
			})
			return
		elseif args[3] == "17" then
			-- What the server sends for view E to an Alliance warrior.
			list("Z", req, "17:7:7", {
				"Q,6361,6,10,10,0,100,0,C,1,A Bundle of Hides,Jahan Hawkwing,-,0,0", "R,6361,-,-", "V,6361,H,32,0,0,0,0,1,-,0",
				"Q,6365,6,10,10,0,100,0,C,1,Meats to Orgrimmar,Zargh,-,0,0", "R,6365,-,-", "V,6365,H,130,0,0,0,0,1,-,0",
				"Q,844,3,12,10,0,100,0,C,1,Plainstrider Menace,Sergra Darkthorn,-,0,0", "R,844,-,-", "V,844,H,0,0,0,0,0,1,Grimtusk,2",
				"Q,4021,6,20,11,8,100,0,C,1,Counterattack!,Regthar Deathgate,-,0,0", "R,4021,-,-", "V,4021,H,0,0,0,0,1,1,-,0",
				"Q,865,0,18,13,0,100,0,C,1,Raptor Horns,Mebok Mizzyrix,-,0,0", "R,865,-,-", "V,865,-,0,0,4,0,0,0,-,0",
				"Q,1718,2,30,30,64,100,0,C,1,The Islander,Torm Ragetotem,-,0,0", "R,1718,-,-", "V,1718,-,0,1,0,0,0,0,-,0",
				"Q,1505,6,10,10,64,100,0,C,1,Veteran Uzzek,Sorek,-,0,0", "R,1505,-,-", "V,1505,H,0,1,0,0,0,1,-,0",
				"Q,850,6,16,11,0,100,0,C,1,Kolkar Leaders,Regthar Deathgate,-,0,0", "R,850,-,-", "V,850,-,0,0,3,0,0,2,-,0",
				"Q,5892,6,60,51,4,0,0,C,1,Irondeep Supplies,Stormpike Quartermaster,-,0,0", "R,5892,-,-", "V,5892,A,0,0,0,0,41,8,-,0",
			})
			return
		end
		list("Z", req, args[3] .. ":3", {
			"Q,166,0,22,14,8,2650,1800,C,234,The Defias Brotherhood,Gryan Stoutmantle,-,0,0",
			"R,166,-,5193*1/2874*1", "V,166,A,0,0,0,0,81,0,-,0,108,0", "H,108,Sentinel Hill", "S,166,166,2,C,The Defias Brotherhood,Gryan Stoutmantle,Westfall,166",
			"N,166,The Defias Brotherhood",
			"Q,167,5,22,14,8,2650,1800,C,234,The Defias Brotherhood,Gryan Stoutmantle,-,1,0",
			"R,167,-,-", "V,167,A,0,0,0,0,81,0,-,0", "S,167,166,2,C,The Defias Brotherhood,Gryan Stoutmantle,Westfall,166",
			"B,167,7777,8,C,Go to Westfall,Guard Thomas,Elwynn Forest,166",
			"Q,7778,0,10,10,133,0,0,C,261,Daily Thing,Guard Thomas,Elwynn Forest,0,0", "R,7778,-,-", "V,7778,-,0,0,0,0,0,0,-,0,108,0",
			"Q,9999,7,60,58,0,0,0,C,16820,Arrival in Outland,Thrallmar Scout,Hellfire Peninsula,0,8",
			"R,9999,-,-", "V,9999,-,0,0,0,0,0,0,-,0",
			"Q,7779,8,12,10,0,0,0,C,261,Gone Thing,Guard Thomas,Elwynn Forest,0,0", "R,7779,-,-", "V,7779,A,1,0,2,0,0,0,-,0",
		})
	elseif cmd == "X" then
		list("X", req, "1", {
			"C,166,40", "Q,166,0,22,14,8,2650,1800,C,234,The Defias Brotherhood,Gryan Stoutmantle,-,0,0", "R,166,-,-", "V,166,A,0,0,0,0,81,0,-,0",
		})
	elseif cmd == "I" then
		if args[3] == "167" then
			list("I", req, "1", {
				"C,167,40", "Q,167,5,22,14,8,2650,1800,C,234,The Defias Brotherhood,Gryan Stoutmantle,-,1,0", "R,167,-,-",
				"S,167,166,2,C,The Defias Brotherhood,Gryan Stoutmantle,Westfall",
			})
		else
			list("I", req, "0", {})
		end
	elseif cmd == "Y" then
		-- Elwynn Forest is where the tester stands; Hellfire Peninsula is past their era (3).
		list("Y", req, "3:9:12", {
			"Z,12,E,3,6,0,Elwynn Forest", "Z,14,K,0,2,0,Durotar", "Z,3483,O,0,1,8,Hellfire Peninsula",
		})
	elseif cmd == "U" then
		if args[3] == "12" then
			list("U", req, "12:3:6", {
				"E,12000,0,1,0,Elwynn Forest,-,-", "E,12001,1,2,0,Goldshire,-,a87", "E,12002,1,0,0,Fargodeep Mine,Explore Fargodeep Mine,a57.62",
				"E,12010,2,2,0,Marshal Dughan,-,-", "E,12011,2,0,0,Hogger,Defeat Hogger,-", "E,12020,3,1,0,The Defias Brotherhood,-,-",
			})
		else
			list("U", req, args[3] .. ":0:1", { "E,14000,0,0,0,Durotar,Explore Durotar" })
		end
	elseif cmd == "V" then
		if args[3] == "12001" then
			-- The text in three pieces (rows), with an escaped comma and line breaks, and a piece that reads as a number.
			reply("VR:" .. req .. ":12001:12:1:Goldshire")
			reply("VD:" .. req .. ":The town at the crossroads%2C with an inn.%0A%0ALion's Pride;1066; 1066.")
			reply("VE:" .. req)
		else
			list("V", req, args[3] .. ":12:0:Elwynn Forest", { "Green hills%2C old forest." })
		end
	elseif cmd == "LIB" then
		-- Tofu: the Archive: a book in two zones, a gravestone, a scroll, a plaque, one in a dungeon. The Loose Leaf: a letter no place gives, and one only the Horde's quests hand out.
		list("LIB", req, "10", { "Z,1519,E,Stormwind City,0", "Z,12,E,Elwynn Forest,0", "Z,200036,D,The Deadmines,0", "B,1001,O,0,2,0,0,The Kaldorei and the Well of Eternity,p1519.12,bn",
			"B,3003,O,0,1,0,0,Old Gravestone,p12,g", "B,5005,O,0,3,0,0,Mine Ledger,p200036,bk", "B,6006,O,0,1,0,0,First History Scroll,p12,s", "B,7007,O,0,1,0,0,Uther the Lightbringer,p1519,ps",
			"L,777,2002,1,0,0,1,D,A Letter,-,0", "L,778,4004,1,2,0,1,Q,Horde Orders,p12,0" })
	elseif cmd == "LIBW" then
		if args[3] == "O" then
			list("LIBW", req, "5", { "P,1519,1,120,0", "P,12,2,-1,0", "S,1519,405,551", "S,12,300,310", "S,12,450,460" })
		else
			list("LIBW", req, args[4] == "778" and "1" or "0", args[4] == "778" and { "Q,167,12,2,0,0,12,Oh Brother. . ." } or {})
		end
	elseif cmd == "LIBS" then
		list("LIBS", req, "2", emptyLibrary and {} or { "1001,1700000000,Tester", "2002,1700000100,Altchar" })
	elseif cmd == "LIBM" then
		reply("LIBMR:" .. req .. ":ok:Elwynn Forest (40%2C 55)")
		reply("LIBME:" .. req)
	elseif cmd == "EXP" then
		-- Tofu: Elwynn half done by one character and all of it between two, Durotar done, the rest untouched; zones 1 to 4742 are J.WORLD_ZONES'.
		local rows = {}
		for id in pairs(Journal.WORLD_ZONES) do
			table.insert(rows, id == 12 and "12,3,2,3,2,1,776,1,0,Tester" or id == 14 and "14,2,2,2,2,2,728,2,0,Altchar" or id .. ",4,0,0,4,0,0,0," .. (id == 3483 and 8 or 0) .. ",-")
		end
		list("EXP", req, #rows .. ":1:12", rows)
	elseif cmd == "EXPZ" then
		if args[3] == "12" then
			list("EXPZ", req, "12:6", { "P,57,0,0,1,Fargodeep Mine", "P,87,1,1,1,Goldshire", "P,60,1,0,0,Forest's Edge", "N,Q,240,421,659,2,3,Marshal Dughan", "N,Q,241,300,600,0,1,Remy", "N,I,295,437,658,0,0,Innkeeper Farley" })
		else
			list("EXPZ", req, args[3] .. ":1", { "P," .. args[3] .. ",0,0,0,Somewhere" })
		end
	elseif cmd == "P" then
		-- Two pages; the second's text comes in two pieces, one of them looking like a number.
		reply("PR:" .. req .. ":" .. args[3] .. ":2:The Kaldorei and the Well of Eternity")
		reply("PD:" .. req .. ":1.Long ago%2C the night elves.$B$BHello $N.;2.It fell in;2. 10000.")
		reply("PE:" .. req)
	elseif cmd == "O" then
		-- Orb of Deception in the bags, Piccolo of the Flaming Fire only in the bank.
		list("O", req, "5", { "1973,1", "13379,0", "4984,2,Hordechar", "38233,5", "6292,1" })
	-- Tofu: bosses defeated, and who has what (field order as src/JournalTofuCounts.cpp sends it).
	elseif cmd == "DNG" then
		list("DNG", req, "3", { "6,72,8,0,72,0", "18,7,0,7,0,1", "159,257,0,1,0,0" })
	elseif cmd == "OWN" then
		list("OWN", req, args[3] .. ":1", args[3] == "M" and (ownedByHorde and { "32244,2" } or {}) or {})
	elseif cmd == "TRPL" then
		-- Tofu (C8): Piccolo of the Flaming Fire is in its trophy slot; the Orb too once put in.
		local rows = { "13379,22,Altchar,1700000000,0" }
		if trophyOrb then table.insert(rows, "1973,11,Tester,1700000100,1") end
		list("TRPL", req, tostring(#rows), rows)
	elseif cmd == "TRPD" then
		trophyOrb = args[3] == "1973" and args[4] == "P" and args[5] == "0" and args[6] == "1"
		list("TRPD", req, "0:" .. (trophyOrb and "ok:" or "err:wrong place"), {})
	elseif cmd == "TRPW" then
		trophyOrb = false
		list("TRPW", req, "0:ok:", {})
	elseif cmd == "PVP" then
		-- Tofu (PvP silo build 1): the record, the six battlegrounds, a zone, marks, Wintergrasp, the Gurubashi chest, and a Call to Arms weekend.
		list("PVP", req, "16:H", {
			"S,1200,75000,40,10000,612,14,31,8,100", "W,1,H," .. (fakePvp and fakePvp.war or "0,4320") .. ",0,13,75,1,0," .. (fakePvp and fakePvp.queued or "0"),
			"B,2,489,10,80,52,105,0,0,Warsong Gulch", "B,3,529,20,80,55,51,0,0,Arathi Basin", "B,1,30,51,80,53,49,0,0,Alterac Valley", "B,7,566,61,80,54,50,1,8,Eye of the Storm", "B,9,607,71,80,1549,1550,1,13,Strand of the Ancients", "B,30,628,71,80,4096,4097,1,13,Isle of Conquest",
			"Q,32,40,80", "A,0,8,10,80,1", "Z,EP,139,1,0,0,Eastern Plaguelands,H,3,1,4", "C,20558,20,2,Warsong Gulch Mark of Honor", "C,43589,0,WG,Wintergrasp Mark of Honor",
			"T,0,2,1512,10,6,72,40,41,Tofu Tactics", "M,0,4,1530,72,40,6,1,Zhaal", "M,0,2,1498,70,39,6,0,Velyra", "G,1,0,6000,0,0,0", fakePvp and fakePvp.cta or "V,20,1,90000,Call to Arms: Arathi Basin!,345600",
		})
	elseif cmd == "PVPK" then -- field order as src/JournalTofuPvp.cpp sends it
		-- the Horde's Zhaal and Grimtusk have rank 6 together; Tester is the only Alliance character, with fakePvp.behind two ranks its titles lack
		local view = args[3]
		local horde, behind = view == "H", fakePvp and fakePvp.behind
		local need = { 50, 200, 500, 1000, 1600, 2500, 3500, 5000, 7500, 11000, 16000, 23000, 32000, 45000 }
		local titles = {
			A = { "Private", "Corporal", "Sergeant", "Master Sergeant", "Sergeant Major", "Knight", "Knight-Lieutenant", "Knight-Captain", "Knight-Champion", "Lieutenant Commander", "Commander", "Marshal", "Field Marshal", "Grand Marshal" },
			H = { "Scout", "Grunt", "Sergeant", "Senior Sergeant", "First Sergeant", "Stone Guard", "Blood Guard", "Legionnaire", "Centurion", "Champion", "Lieutenant General", "General", "Warlord", "High Warlord" },
		}
		local own, other = horde and "H" or "A", horde and "A" or "H"
		local tester = behind and "240,2400" or "12,1200"
		local rows = { "K,1," .. (view == "A" and (behind and "2,240,2400" or "0,12,1200") or view == "H" and "6,2890,41250" or behind and "6,3130,43650" or "6,2902,42450") .. "," .. tester .. ",75000,14,410,31,980,0,1,1,6,2890," .. (behind and "2,240," or "0,12,") .. own }
		for i = 1, 14 do
			table.insert(rows, "R," .. i .. "," .. need[i] .. "," .. (horde and 14 + i or i) .. "," .. titles[own][i] .. ",0," .. titles[other][i] .. ",0" .. (i == 7 and (horde and ",412479,3,Bucketshell,412478,3,Sir Snips" or ",412478,3,Sir Snips,412479,3,Bucketshell") or ",0,0,-,0,0,-"))
		end
		table.insert(rows, "U,1,Three buffs")
		if view ~= "H" then table.insert(rows, "P,1,22,1," .. tester .. "," .. (behind and 2 or 0) .. ",1,Tester,A,1,0") end
		if view ~= "A" then table.insert(rows, "P,2,80,4,2014,22350,5,0,Zhaal,H,2,0") table.insert(rows, "P,3,20,6,876,18900,3,0,Grimtusk,H,6,0") end
		list("PVPK", req, #rows .. ":" .. view, rows)
	elseif cmd == "PVPS" then
		reply("PVPSR:" .. req .. ":" .. (args[3] == "1" and 2 or 0) .. ":6:" .. (args[4] == "0" and "0" or "1") .. ":" .. (args[3] == "1" and 1 or 0) .. ":0:0")
		reply("PVPSE:" .. req)
	elseif cmd == "PVPA" then
		-- the Horde has some of everything, the Alliance nothing but one objective; the last field: earned, not only copied
		local rows = {}
		for _, x in ipairs({ "WS,166,1700000000,Zhaal,0", "WS,201,0,-,0", "ANYBG,714,0,-,0", "NINETEEN,60018,0,Zhaal,0", "WG,1717,0,-,13", "HONOR,245,0,-,0", "RANK,443,1700000000,Grimtusk,0", "RANK,452,0,Zhaal,0", "COMBAT,398,0,Grimtusk,0", "DUEL,1157,0,-,0",
			"LEADERS,614,0,-,0", "CITIES,388,0,Grimtusk,0", "BOUNTIES,60028,0,-,0", "GANKERS,60024,0,Zhaal,0", "ASSASSINS,60026,0,-,0", "ELITES,60027,0,-,0", "ARENA,397,1700000000,Zhaal,8", "ARENA2,399,0,-,8", "WORLD,60320,0,-,0", "GURU,389,0,-,0" }) do
			local box, id, date, by, stage = x:match("^(%w+),(%d+),(%d+),([^,]+),(%d+)$")
			local has = args[3] == "H" and by ~= "-"
			table.insert(rows, "X," .. box .. "," .. id .. "," .. (has and "1," .. date .. "," .. by or "0,0,-") .. "," .. stage .. "," .. (has and 1 or 0))
		end
		table.insert(rows, args[3] == "H" and "O,EP,182097,1,1766200000,Zhaal,Eastwall Tower Banner" or "O,EP,182097,0,0,-,Eastwall Tower Banner")
		table.insert(rows, args[3] == "A" and "O,EP,181899,1,1766300000,Tester,Northpass Tower Banner" or "O,EP,181899,0,0,-,Northpass Tower Banner")
		table.insert(rows, "O,GURU,179697,0,0,-,Arena Treasure Chest")
		list("PVPA", req, #rows .. ":" .. args[3] .. ":1", rows)
	elseif cmd == "PVPM" then
		list("PVPM", req, "2:" .. (args[3] or "H"), { "M,20558,20,64", "M,43589,0,3" })
	elseif cmd == "PVPB" then -- each faction's enemies; field order as src/JournalTofuPvpProgress.cpp sends it
		list("PVPB", req, (args[3] == "H" and "7" or "4") .. ":1:" .. args[3], args[3] == "H" and {
			"N,M,Clanker Gankers", "N,A,The Dark Brotherhood", "N,E,Method",
			"H,M,501,21,1,1,0,1,1,4,2,1700000000,31,Ashenvale,Zhaal,Brannoc,Officer,-",
			"H,M,503,23,1,1,0,1,0,0,0,0,29,-,-,Zorvane,Initiate,-",
			"H,A,502,19,4,4,1,0,0,0,1,0,27,-,-,Sylvaris,Initiate,-",
			"H,E,504,80,2,1,0,0,0,0,0,0,232,-,-,Aldren,Guild Master,-",
		} or {
			"N,M,Clanker Gankers", "N,A,The Dark Brotherhood", "N,E,Method",
			"H,M,601,22,3,2,0,1,0,0,3,0,28,Duskwood,-,Grokka,Member,-",
		})
	elseif cmd == "PVPC" then
		list("PVPC", req, "7", { "P,rank,0,14,6,14", "P,bg,0,50,1,50", "P,arena,0,20,0,20", "P,world,1,30,1,30", "P,bounty,0,10,2,10", "P,combat,0,12,3,12", "P,bosses,1,5,2,5" })
	elseif cmd == "PVPU" then
		reply("PVPUR:" .. req .. ":1:1:1:1:1:1:" .. (args[3] == "bosses" and args[4] or "1"))
		reply("PVPUE:" .. req)
	elseif cmd == "PVPL" then -- field order as src/JournalTofuPvpBosses.cpp sends it
		list("PVPL", req, "5:" .. args[3], args[3] == "H" and { "L,29611,0,0,-,0,-,0,Stormwind City,King Varian Wrynn", "M,29611,83,5578000,16420,22618,2000", "L,2784,1,1700000000,Grimtusk,3,Morga,0,Ironforge,King Magni Bronzebeard", "M,2784,83,5578000,16420,22618,2000", "S,2784,19135", "S,2784,20686", "S,2784,20685", "L,7999,1,1690000000,Grimtusk,0,-,0,Darnassus,Tyrande Whisperwind", "L,17468,0,0,-,0,-,8,The Exodar,Prophet Velen", "L,7937,0,0,-,0,-,0,Ironforge,High Tinker Mekkatorque" }
			or { "L,4949,0,0,-,0,-,0,Orgrimmar,Thrall", "L,3057,1,1700000000,Zhaal,1,Zhaal,0,Thunder Bluff,Cairne Bloodhoof", "L,10181,0,0,-,0,-,0,Undercity,Lady Sylvanas Windrunner", "L,16802,0,0,-,0,-,8,Silvermoon City,Lor'themar Theron", "L,10540,0,0,-,0,-,0,Orgrimmar,Vol'jin" })
	elseif cmd == "BTYM" then
		reply("BTYMR:" .. req .. ":ok:Ironforge (40%2C 55)")
		reply("BTYME:" .. req)
	elseif cmd == "PVPT" then -- field order as src/JournalTofuPvpArena.cpp sends it
		-- Tofu Tactics is Zhaal's and Grimtusk's, Lone Stand Tester's; the games in Nagrand were the two's together, so they count once
		list("PVPT", req, "23", { "D,559,Nagrand Arena", "D,562,Blade's Edge Arena", "D,572,Ruins of Lordaeron", "D,617,Dalaran Sewers", "D,618,The Ring of Valor",
			"C,1,A,1,1,Tester", "C,2,H,4,0,Zhaal", "C,3,H,6,0,Grimtusk",
			"T,11,2,1512,10,6,72,40,41,Tofu Tactics", "E,11,4286578688,12,4294901760,3,4294967295", "T,12,2,1290,0,0,8,3,88,Lone Stand",
			"M,11,2,4,1530,72,40,6,1,Zhaal,2,0", "M,11,3,6,1498,70,39,6,0,Grimtusk,6,0", "M,11,77,2,1505,20,9,0,0,Velyra,10,1", "M,12,1,1,1290,8,3,0,1,Tester,1,0",
			"K,2,2,1604,1550", "K,1,2,1300,1295", "K,3,3,1450,1433", "B,2,2,22,1766200000",
			"G,2,559,2,20,12,1766200000,0,0,0,0", "G,3,559,2,12,7,1766200000,12,7,12,7", "G,1,572,2,8,3,1766200000,0,0,0,0", "G,2,572,3,5,2,1766200000,0,0,0,0" })
	-- Accomplishments (field order as src/JournalTofuAchievements.cpp, JournalTofuStatistics.cpp, and JournalTofuChallenges.cpp send it).
	elseif cmd == "ACCT" then
		list("ACCT", req, "3", { "C,1,Tester,1,1,0,34,0,3,1", "C,2,Zhaal,2,2,0,80,1,18,0", "C,3,Brannoc,3,2,0,20,0,0,0" })
	elseif cmd == "ACCTW" then
		list("ACCTW", req, "1", { "W,2,1766016000" })
	elseif cmd == "ACHI" and not (overhaul and overhaul.ACHI) then -- an older server: no answer
	elseif overhaul and overhaul[cmd] then
		list(cmd, req, (cmd == "ACHW" or cmd == "ACHC") and (args[3] .. ":1") or tostring(#overhaul[cmd]), overhaul[cmd])
	elseif cmd == "ACH" then
		list("ACH", req, "10", { "60000-60005,140,-,0", "6-7,128,-,0", "610,0,A,0", "611,0,H,0", "700,132,-,0", "701,134,-,0", "900,128,-,9", "1020,128,-,0", "60,1,-,0", "328,1,-,0", "1125,1,-,0", "908,0,A,0", "909,0,H,0", "166,128,-,0", "1786,128,-,0" })
	elseif cmd == "ACHG" then -- the category tree; the test's own: folding is by CategoryPage.lua's rule
		list("ACHG", req, "9", { "C,92,0,1,Achievement_General,General,-", "C,95,0,1,Achievement_BG_winWSG,Player vs. Player,-", "C,81,0,0,Achievement_Level_80,Feats of Strength,-", "C,15246,81,0,Ability_Mount_Drake_Twilight,Rare Mounts,-", "C,15249,81,0,INV_Crown_02,Realm Firsts,Everyone%2C not one.", "C,15253,15249,0,Trade_BlackSmithing,Professions,-", "P,15246,700,700", "P,15246,60000,60003", "P,15253,701,701", "P,15253,60004,60005" })
	elseif cmd == "ACHT" then
		list("ACHT", req, "2", { "610,611", "908,909" })
	elseif cmd == "ACHP" then
		list("ACHP", req, "4", { "7,N,20,1,12,12,1,80,2,80,2,12,80,80", "1020,N,2,3,1,1,1,1,2,1,1,1,1,2", "611,N,50,1,0,0,0,50,2,50,2,0,50,50", "900,N,80,1,3,3,1,5,2,5,2,3,5,5", "908,N,4,4,0,0,0,0,0,0,0,0,0,0", "909,N,4,4,0,0,0,2,2,2,2,0,2,2", "166,N,5,1,3,3,1,5,2,5,2,3,5,5" })
	elseif cmd == "ACHC" then
		if args[3] == "1020" then list("ACHC", req, "1020:3", { "81,15,1,1,0,1", "82,12,0,0,1,1", "83,0,0,0,0,0" })
		elseif args[3] == "909" then list("ACHC", req, "909:2", { "1906,12,0,0,1,1", "1907,0,0,0,0,0" })
		else list("ACHC", req, args[3] .. ":1", { "71,12,12,12,80,80" }) end
	elseif cmd == "ACHL" then
		list("ACHL", req, args[3] .. ":2:2", { "Q,501,9,A,Grateful", "Q,502,0,-,Lost Boots" })
	elseif cmd == "ACHN" then
		list("ACHN", req, "2", { "6,7", "166,201" })
	elseif cmd == "ACHA" then
		list("ACHA", req, "5", { "6,1,1766102400,2,1766016000,1", "611,0,0,2,1766016000,0", "900,0,0,2,1766016000,0", "700,0,0,2,1766016000,0", "60001,3,1766016000,0,0,1", "166,0,0,2,1766016000,0" })
	elseif cmd == "SYNCS" and args[3] == "map" then
		list("SYNCS", req, (syncMap.auto and "1" or "0") .. ":" .. syncMap.achievements .. ":2:" .. syncMap.places .. ":" .. syncMap.paths, {})
	elseif cmd == "SYNCU" and args[3] == "map" then
		syncMap.auto = args[4] == "1"
		list("SYNCU", req, args[4], {})
	elseif cmd == "SYNCY" and args[3] == "map" then
		local go = args[4] == "now" or syncMap.auto
		list("SYNCY", req, (go and syncMap.achievements or 0) .. ":" .. (go and 2 or 0) .. ":0:" .. (go and syncMap.places or 0) .. ":" .. (go and syncMap.paths or 0), {})
		if go then syncMap.places, syncMap.achievements, syncMap.paths = 0, 0, 0 end
	elseif cmd == "SYNCS" then
		list("SYNCS", req, (syncAuto and "1" or "0") .. ":" .. syncMissing .. ":3", {})
	elseif cmd == "SYNCU" then
		syncAuto = args[4] == "1"
		list("SYNCU", req, args[4], {})
	elseif cmd == "SYNCY" then
		assert(args[3] == "ach" and (args[4] == "now" or args[4] == "auto"), "Sync's request: " .. msg)
		assert(not AlertFrame.events.ACHIEVEMENT_EARNED, "the pop-ups aren't muted while the copies arrive")
		local copied = (args[4] == "now" or syncAuto) and syncMissing or 0
		syncMissing = syncMissing - copied
		list("SYNCY", req, copied .. ":3:0", {})
	elseif cmd == "ACHF" then
		list("ACHF", req, "2", { "610,95,10,For the Alliance", "611,95,10,For the Horde%2C Brothers" })
	elseif cmd == "ACHW" and args[3] == "1020" then
		list("ACHW", req, "1020:3", { "81,57,I,20132,0,0,Arathor Battle Tabard,Vendor,-", "82,57,I,31776,0,0,Consortium Tabard,Vendor,-", "83,57,I,19160,0,0,Contest Winner's Tabard,No source,-" })
	elseif cmd == "ACHW" and args[3] == "909" then
		list("ACHW", req, "909:2", { "1906,27,Q,11339,0,0,Call to Arms: Arathi Basin,-,-,1906,0,0,0,0,0,2,0,0", "1907,27,Q,11340,0,0,Call to Arms: Alterac Valley,-,-" })
	elseif cmd == "ACHW" and args[3] == "900" then
		list("ACHW", req, "900:1", { "91,11,Z,3483,80,0,Hellfire Peninsula,-,-" })
	elseif cmd == "ACHW" then
		list("ACHW", req, args[3] .. ":2", { "71,0,U,639,1,1,Edwin,Westfall (30%2C 70),-", "72,8,A,6,0,0,Level 10,-,-" })
	elseif cmd == "TTL" then
		list("TTL", req, "5:120", {
			"1,1,1,H,6,50,A,Private %25s,Level 10,0,1,0,PH,0,0,1766016000,0,1766016000,1,15,2", "15,15,0,H,0,50,H,Scout %25s,-,0,0,2,PH,0,0,0,1766102400,0", "125,90,0,A,6,0,-,Loremaster %25s,Level 10,9,0,2,Q,0,0,0,1766188800,0,1",
			"42,28,0,X,0,0,-,Gladiator %25s,-,0,0,0,X,0,0,0,0,0", "87,62,0,A,701,0,-,%25s the Dreamwalker,Realm First! Miner,0,0,0,F2,1024,0,0,0,0,1",
		})
	elseif cmd == "STAT" then
		list("STAT", req, "3", { "60,N,1200,300,1500", "328,G,20000,10000,30000", "1125,M,0,501,501" })
	elseif cmd == "CHL" then
		list("CHL", req, "18:1:60005:0:Rhonin:" .. (takenChallenge and "0" or "1"), {
			"C,0,80,7,0,60000,-1,Hardcore,%25s the Unfallen", "R,0,If you die%2C this character is ", "R,0,dead for good.", "B,0,1,W,Challenge is completed at ", "B,0,1,W,level 80.", "B,0,2,R,Death is permanent.", "I,0,54218,5", "K,0,Lil Phylactery",
			"C,2,80,5,0,60001,-1,Self-Made,-", "C,14,80,1,0,60006,-1,Exiled,%25s the Unwelcome", "R,14,You are banished from GM Island. No portal will take you there.", "C,10,0,0,50000000,0,-1,Progression,-", "R,10,The world opens up raid tier by raid tier.",
			"T,0,Classic start,Molten Core", "T,1,Molten Core cleared,Onyxia", "T,2,Onyxia cleared,Blackwing Lair",
			"S,1,Tester,0,1,34," .. (takenChallenge and 1 + 2 ^ 14 or 1) .. ",0,0,0,-1", "S,2,Zhaal,1,2,80,1024,1,0,0,1", "S,3,Brannoc,0,2,20,4,0,0,0,-1",
		})
	elseif cmd == "CHLT" then
		if args[3] == "14" then takenChallenge = true end
		reply("CHLTR:" .. req .. ":" .. (args[3] == "14" and "ok:-" or "no:Characters past level 1 can't take a challenge."))
		reply("CHLTE:" .. req)
	elseif cmd == "CHLB" then
		list("CHLB", req, "2", { "L,Hardcore", "L,Progression: Molten Core (stage 0)" })
	elseif cmd == "PVPQ" then
		reply("PVPQR:" .. req .. ":" .. (args[4] == "R" and "team" or "ok"))
		reply("PVPQE:" .. req)
	elseif cmd == "PVPW" then
		reply("PVPWR:" .. req .. ":" .. (fakePvp and fakePvp.join or "early"))
		reply("PVPWE:" .. req)
	elseif cmd == "PVPG" then -- field order as src/JournalTofuPvpFigures.cpp sends it
		list("PVPG", req, "34", { "S,319,3,30,4", "S,320,1,10,2", "S,381,2,20,3", "S,1501,5,50,6", "S,839,10,39,10", "S,840,4,22,4", "S,382,20,80,20", "S,52,6,39,6", "S,105,3,22,3", "S,1115,12,61,12", "S,395,1,9,1", "S,586,2,8,2", "S,55,0,0,0", "S,51,0,0,0", "S,1114,0,0,0", "S,1057,7,16,7", "S,1107,0,4,0", "S,1108,0,0,0", "J,102,4,33,4", "J,402,5,27,5", "J,202,6,21,6", "J,302,9,34,9",  "D,6,60,8", "J,2,700,7000,900", "J,6,1,2,3", "J,8,40,400,50", "J,9,7,70,9", "P,all,650,3340,120", "P,players,610,2940,70", "P,today,14,21,2", "P,yesterday,31,44,0", "P,honor-today,410,555,60", "P,honor-yesterday,980,1300,0", "H,8400,750000" })
	elseif cmd == "PVPV" and args[4] then
		reply("PVPVR:" .. req .. ":" .. (args[4] == "12784" and "ok:Orgrimmar (40%2C 68):1637:400:680" or args[4] == "900044" and "ok:GM Island:0:0:0" or args[4] == "19861" and "ok:Tanaris (52%2C 27):440:520:270" or "none:-:0:0:0"))
		reply("PVPVE:" .. req)
	elseif cmd == "PVPV" then -- field order as src/JournalTofuPvpSpend.cpp sends it
		list("PVPV", req, "3", args[3] == "O" and { "V,29534,0,1,13,Dalaran,Baroness Llana,Arena Organizer", "V,32329,0,1,13,Dalaran,Kanika Goldwell,Arena Organizer", "V,19861,0,0,0,Tanaris,Bip Nigstrom,Arena Organizer" } or args[3] == "H" and { "V,900044,20,0,0,GM Island,Perrin Gravecamp,Twink Buffs", "V,12784,5,0,0,Orgrimmar,Raider Bork,War Mount Quartermaster", "V,34043,51,1,13,Orgrimmar,Doris Volanthius,Veteran Armor Quartermaster" } or { "V,33915,129,0,0,Dalaran,Nargle Lashcord,Veteran Arena Vendor" })
	elseif cmd == "PVPY" then
		reply("PVPYR:" .. req .. ":1:2")
		reply("PVPYE:" .. req)
	-- Gear, Bounty, and Professions (field order as src/JournalTofuGear.cpp, JournalTofuBounty.cpp, and JournalTofuProfessions.cpp send it).
	elseif cmd == "GEAR" then
		list("GEAR", req, "5:1", { "C,1,R,1,0,1,0,8,8,1,Tier 1,Battlegear of Might", "C,2,R,1,2,64,0,8,3,1,Tier 1,The Earthfury", "C,3,R,1,1,2,0,8,0,1,Tier 1,Lawbringer Armor", "C,4,R,2,0,1,3,8,2,1,Tier 2,Battlegear of Wrath", "C,5,R,3,0,128,9,8,0,1,Tier 5,Tirisfal Regalia" })
	elseif cmd == "GEARC" then
		list("GEARC", req, args[3] .. ":1", { "V,0,66,4,-", "P,0,1,16866,1,0,2,1,-" })
	-- The Stable (field order as src/JournalTofuCollectStable.cpp sends it); its own test is tools/stable_test.lua.
	elseif cmd == "STB" then
		list("STB", req, "0:0:0:0:0:-", {})
	elseif cmd == "STBF" then -- the Pet page; its own test is tools/char_pet_test.lua
		list(cmd, req, "0", {})
	elseif cmd == "STBL" then
		list("STBL", req, nil, { "L,2000001,2,0,0,1,308,Tiger%3A white", "L,1000002,1,8,0,1,639,Wolf%3A black", "O,2000001,9,H,Zhaal,Noodle" })
	elseif cmd == "STBW" then
		list("STBW", req, args[3], { "C,0,308,20,21,0,0,Test Tiger,Westfall,0" })
	elseif cmd == "BTY" then
		list("BTY", req, "3:2:1:0:0:2:1:1:4:1:1", { "G,1,R,O,40,0,2,1,0,Westfall,Eastern Kingdoms,1", "G,2,C,O,12,0,2,1,1,Elwynn Forest,Eastern Kingdoms,1", "G,3,W,O,16,0,4,1,0,Azshara,Kalimdor,1" })
	elseif cmd == "BTYG" then
		list("BTYG", req, args[3], { "1,519,4,15,15,0,1,3,1766200000,0,1,1,0,Slark,-,Altchar,1766100000,-,0", "1,1424,4,15,15,9,0,0,0,0,1,1,0,Master Digger,-,-,0,-,0" })
	elseif cmd:match("^INS[CWAL]$") then -- a world boss's fight and loot; their own test is tools/world_bosses_test.lua
		list(cmd, req, "0", {})
	elseif cmd == "BTYB" and args[4] == "R" then
		list("BTYB", req, nil, { "1,519,4,15,15,0,1,3,1766200000,0,1,1,0,Slark,-,Altchar,1766100000,-,0,0,0", "1,1424,4,15,15,9,0,0,0,0,1,1,0,Master Digger,-,-,0,-,0,9,0" })
	elseif cmd == "BTYB" then
		list("BTYB", req, nil, { "3,6109,3,60,60,0,1,0,0,0,1,1,0,Azuregos,-,Hordechar,1766100000,-,0", "3,6110,3,60,60,0,1,0,0,0,1,1,0,Twice Slain,-,Hordechar,1766100000,-,0" })
	elseif cmd == "CRFC" then -- CONVERSIONS: tools/professions_test.lua's own
		list("CRFC", req, "2", CONVERSIONS or { "C,10938,3,10939,1", "C,10939,1,10938,3" })
	elseif cmd == "PROF" then
		list("PROF", req, "40:13", { "C,1,Tester,8,A,80", "C,2,Zhaal,7,H,80", "C,3,Selwyn,4,A,20", "S,182,1,0,0,Herbalism", "S,393,1,0,0,Skinning", "S,356,2,0,0,Fishing",
			"S,171,1,120,150,Alchemy", "V,171,C,1,3,0,0,0,0", "V,171,E,2,3,1,1,0,1", "V,171,A,1,3,0,0,0,1", "V,171,H,1,3,1,1,0,0", "S,197,1,0,0,Tailoring", "V,197,E,0,0,0,0,0,0", "S,333,1,0,0,Enchanting", "V,333,E,1,1,0,0,0,0", "S,185,2,0,0,Cooking", "V,185,E,0,1,0,0,0,0", "V,185,A,0,1,0,0,0,0", "V,185,H,0,1,0,0,0,0",
			"S,40,3,0,0,Poisons", "V,40,E,1,2,0,0,0,0", "X,171,28672,2", "X,171,28677,-", "X,171,28675,1", "U,2", "L,171,1,120,150", "L,171,2,300,300", "L,182,2,410,450", "L,333,2,400,450" })
	elseif cmd == "PROFL" then
		list("PROFL", req, args[3], ({
			["171"] = { "C,1,Tester,8,A,120,150", "C,2,Zhaal,7,H,300,300", "P,Trainers", "P,Westfall", "R,2330,118,1,1,55,95,5,0,0,2447*1,-,1/2,-,i/0/1/0,0,0,-", "R,2337,858,1,55,85,125,0,0,34,118*1,-,2,1/2,i/0/1/0,0,663,c12", "R,28590,22861,1,335,350,370,2,8,2,22786*3,-,-,2,i/0/3/0,1,0,-", "R,60866,41508,1,450,480,490,18,0,1,-,H,2,-,i/15/5/0,2,0,-", "R,60867,44413,1,450,480,490,0,0,1,-,A,-,-,i/15/5/0,2,0,-" },
			["197"] = (function ()
				local out = { "C,2,Zhaal,7,H,300,300", "H,32-0,0,-", "H,2-1,0,Raids", "H,2-6,0,World%20Drops" }
				for i = 1, 13 do
					table.insert(out, "R," .. (900 + i) .. "," .. (9000 + i) .. ",1,1,55,95," .. (i == 1 and 4 or 0) .. ",0,34,2447*1,-," .. (i == 1 and "1" or "-") .. ",-,i/4/1/" .. (i <= 5 and 5 or i <= 9 and 10 or 16) .. ",0,0,-," .. (i <= 5 and "32-0" or i <= 9 and "2-1" or "2-6") .. "," .. (i <= 9 and 4 or 2) .. ",0")
				end
				return out
			end)(),
			["185"] = { "R,2538,2679,1,1,45,85,0,0,32,2672*1,-,-,1,i/0/5/0,0,4,-" },
			["333"] = { "C,2,Zhaal,7,H,400,450", "R,7418,0,1,1,70,110,32,0,32,10940*1,-,1,-,e/9,0,0,c6" },
			["40"] = { "C,3,Selwyn,4,A,20,0", "O,6947,20,0,1,1,Instant Poison,25,2928*1/3371*1", "O,2892,20,0,1,1,Deadly Poison,100,-", "O,43233,80,13,1,-,Deadly Poison IX,5000,-" },
			["0"] = { "M,2336,171,2460,1,2,-", "M,53857,755,40001,2,1,-" },
		})[args[3]] or {})
	-- What a test that cuts this file answers itself: these stand last, so that its own answer, put in further up, comes first.
	elseif cmd == "ACHR" then
		list("ACHR", req, "2", { "F,701,1620,32400,W", "P,60594" })
	elseif cmd == "BTYC" then -- the test of Critters is tools/critters_test.lua
		list("BTYC", req, "4", { "C,721,1,1,5,1,1766200000,Rabbit,Tester,1766200000,Tester,1766200000,-", "P,721,2,O,12,0,9,Elwynn Forest,Eastern Kingdoms,-", "C,883,1,1,0,0,0,Deer,-,0,-,0,-", "P,883,2,O,12,0,9,Elwynn Forest,Eastern Kingdoms,-" })
	elseif cmd == "BTYW" then
		list("BTYW", req, args[3] .. ":1:-", { "0,0,781,179,Stormwind City,Stormwind Keep" })
	elseif cmd == "LIBL" then
		list("LIBL", req, "2", { "777,2002,0,0,-,0", "778,4004,0,0,-,0" })
	elseif cmd == "STATJ" then -- a point captured, bounty targets, the arena rank, and mounts
		list("STATJ", req, "4", { "O182097,0,0,12,12,Eastwall Tower Banner", "K0,0,0,5,5", "R2,0,0,22,22", "C1,1,2,1,2" })
	elseif cmd == "EXPT" then -- TRAVEL: tools/map_viewer_test.lua's own
		local rows = TRAVEL or { "I,6,D,0,-11209,1685,40,0,The Deadmines", "I,159,R,0,-7511,-1036,51,0,Molten Core", "T,B,N,1,0,1,-1006,-3842,17,0,-14278,583,33,The Maiden's Fancy,Ratchet%2C The Barrens,Booty Bay%2C Stranglethorn Vale", "T,T,A,1,0,0,-8346,514,1519,0,-4840,-1330,1537,Deeprun Tram,-,-" }
		list("EXPT", req, tostring(#rows), rows)
	elseif cmd == "CMPL" and not COMPENDIUM then -- COMPENDIUM: tools/compendium_test.lua's own
		list("CMPL", req, "2:77", { "F,2770,2,Zhaal,1700000000", "H,2840,1,B" })
	elseif cmd == "CMPI" and not COMPENDIUM then
		list("CMPI", req, "4:77", { "I,2770,1,1,0,1,0,0,0,0,5,13,1,Copper Ore", "I,2840,1,1,0,1,0,0,2770,0,5,13,1,Copper Bar", "W,S,186,2840,1,2770*1", "I,765,3,1,0,1,0,0,0,0,1,2,1,Silverleaf" })
	elseif cmd == "CMPH" and not COMPENDIUM then
		list("CMPH", req, "1", { "H,765,Zhaal" })
	elseif cmd == "VND" then
		local goods = {
			T = { "V,0,35494,15,1,Dalaran,Arcanist Miluria,Emblem of Triumph Quartermaster", "V,1,18525,8,0,Shattrath City,G'eras,-", "G,47729,47241,4,4,0,11,245,80,0,0,0,15,47241*35,0,0,0,0,0,0,0,Bloodshed Band", "G,23572,29434,3,7,0,0,70,0,0,0,0,8,29434*10,0,0,0,0,0,1,0,Primal Nether" },
			F = { "V,0,17904,8,0,Zangarmarsh,Fedryen Swiftspear,Cenarion Expedition Quartermaster", "G,33999,942,4,15,5,0,70,70,0,0,0,8,-,0,0,20000000,942,7,0,0,Cenarion War Hippogryph" },
			E = { "V,0,15353,0,1,Ironforge,Katrina Shimmerstar,Hallow's End Treats", "G,20557,12,1,0,0,0,1,1,0,0,1,0,-,0,0,1000,0,0,0,0,Hallow's End Pumpkin Treat" },
		}
		list("VND", req, tostring(#goods[args[3]]), goods[args[3]])
	elseif cmd == "EMBL" then
		list("EMBL", req, "2", { "43308,1767100000", "47241,1767000000" })
	elseif cmd == "EMB" then
		list("EMB", req, "3", { "I,47241,650,255,3,9,9,15,255,-,Trial of the Crusader", "I,29434,574,1,3,3,3,13,255,Heroic,Utgarde Keep", "Q,47241,24789,2,D,0,Daily Heroic Random (Nth)" })
	elseif cmd == "REP" then
		list("REP", req, "7", { "E,942,8", "C,0,1,A,1,1,1,Tester", "C,1,2,H,4,2,0,Zhaal", "C,2,3,H,6,6,0,Grimtusk", "S,0,72*3100/942*500", "S,1,76*42100/942*4500", "S,2,76*12200" })
	elseif cmd == "REPI" then
		list("REPI", req, "3:5", { "V,17904,8,0,3521,790,638,0,Zangarmarsh,Fedryen Swiftspear,Cenarion Expedition Quartermaster", "K,1,250,7,12,8,Heroic,The Steamvault", "Q,9802,250,R,8,0,4,0,Plants of Zangarmarsh" })
	elseif cmd == "WEV" then -- Winter Veil runs, Hallow's End comes next
		list("WEV", req, "2:" .. time(), { "2,1,0,0,0," .. time() - 86400 .. "," .. time() + 86400 * 5, "12,0,0,0,0," .. time() + 86400 * 290 .. "," .. time() + 86400 * 304 })
	elseif cmd == "WEVI" then
		list("WEVI", req, "3", { "B,5,13602,2,36,36,0,0,0,36,430,390,Alterac Mountains,The Abominable Greench", "L,5,0,17662,10000,1,1,Stolen Treats", "Q,7043,1,0,D,0,0,0,1,60,You're a Mean One..." })
	-- the numbers, times, places, and trash drops of an instance (src/JournalTofuInstance.cpp); tools/instance_page_test.lua has its own
	elseif cmd == "INSN" then
		list("INSN", req, "1", { "C,639,20,20,3500,0,700,56,74,2000,1,0,0,Edwin VanCleef" })
	elseif cmd == "INSG" then
		list("INSG", req, "1:0:5:5:0", {})
	elseif cmd == "INSF" then
		list("INSF", req, "1", { "T,639,5145,10000,12000,15000,20000" })
	elseif cmd == "INSP" and QUEST_GIVERS then
		list(cmd, req, "0", QUEST_GIVERS)
	elseif cmd == "INSP" or cmd == "INST" then
		list(cmd, req, "0", {})
	elseif cmd == "PPL" then
		list("PPL", req, "0", {})
	elseif cmd == "SVCB" then
		list("SVCB", req, "0", {})
	elseif cmd == "LFDL" then
		list("LFDL", req, FINDER or "3:60:2520:2:1:2500000:0:0", FINDER_ROWS or {})
	elseif cmd == "GRPB" or cmd == "GRPS" then
		list(cmd, req, "0", {})
	else
		print("  !! unknown command " .. cmd)
		if alone then report("the fake server", "no answer for " .. cmd) end
	end
end

local function tick(seconds)
	for _ = 1, math.ceil(seconds / 0.05) do
		now = now + 0.05
		for _, f in ipairs(allFrames) do
			if f.__shown and f.__scripts.OnUpdate then
				local ok, err = pcall(f.__scripts.OnUpdate, f, 0.05)
				if not ok then report("OnUpdate", err) end
			end
		end
		while #outbox > 0 do serve(table.remove(outbox, 1)) end
		while #petLoot.outbox > 0 do
			local msg = table.remove(petLoot.outbox, 1)
			table.insert(petLoot.sent, msg)
			if petLoot.online then
				local spell = msg:match("^S:(%d+)$")
				if spell then petLoot.pick = tonumber(spell) end
				fire("CHAT_MSG_ADDON", "PETLOOT", "A:" .. petLoot.pick, "WHISPER", "Tester")
			end
		end
	end
end

local function step(name, fn)
	print("== " .. name)
	local ok, err = xpcall(fn, debug.traceback)
	if not ok then errors = errors + 1; print("ERROR: " .. err) end
	tick(0.5)
end

-- The labels of the sub-tabs beside the one shown ask the server on their own (J.ProvideProgress), which would mix with the requests most steps check: on only in the steps that test them.
local backgroundProgress = false

function AchievementAlertFrame_OnClick() error("the stock achievement window opened") end   -- FrameXML has it before any addon loads
for line in io.lines(dir .. "/Journal.toc") do
	if line:match("%.lua$") then
		local chunk, err = loadfile(dir .. "/" .. line)
		if not chunk then report("load " .. line, err) else
			local ok, e = pcall(chunk, "Journal", {})
			if not ok then report("run " .. line, e) end
		end
		if line == "Frame.lua" then
			local provide = Journal.ProvideProgress
			Journal.ProvideProgress = function (key, fn) provide(key, function (fresh) if backgroundProgress then fn(fresh) end end) end
			local reportProgress = Journal.ReportProgress
			Journal.ReportProgress = function (key, view, done, total, tip, sides)
				if type(sides) == "function" and not backgroundProgress then sides = nil end
				return reportProgress(key, view, done, total, tip, sides)
			end
		end
	end
end

local J = Journal
local function find(pred)
	for _, f in ipairs(allFrames) do if pred(f) then return f end end
end
-- The text of a sub-tab on screen, its color codes left out: "Mounts (1/3, 33%)".
local function subLabel(name)
	local f = find(function (x) return x.__kind == "Button" and x.__parent == Journal.subBar and x:IsVisible() and (x.__text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):find("^" .. name) end)
	return f and f.__text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") or "not shown"
end

-- The search box on screen: every one says "Search".
local function isSearch(f) return f.__kind == "EditBox" and type(rawget(f, "hint")) == "table" and f.hint.__text == "Search" and f:IsVisible() end
local function findAll(pred)
	local out = {}
	for _, f in ipairs(allFrames) do if pred(f) then table.insert(out, f) end end
	return out
end
local function textShown(pattern)
	return find(function (f) return f.__kind == "FontString" and f.__text:find(pattern) and f:IsVisible() end)
end
local function buttonShown(text)
	return find(function (f) return f.__kind == "Button" and f.__text == text and f:IsVisible() end)
		or find(function (f) return f.__kind == "Button" and rawget(f, "__fs") and f.__fs.__text == text and f:IsVisible() end)
end

-- A row of a page's sidebar, by its id.
local function railRow(id)
	return find(function (f) return f.__kind == "Button" and type(rawget(f, "category")) == "table" and f.category.id == id and f:IsVisible() end)
end
local function clickRail(id)
	local b = assert(railRow(id), "no sidebar row " .. tostring(id))
	b.__scripts.OnClick(b)
	tick(0.5)
	return b
end

step("login, hello, key binding", function ()
	fire("ADDON_LOADED", "Journal")
	fire("PLAYER_LOGIN")
	tick(4)
	assert(J.serverReady, "no HELLO answer")
	assert(J.state == 3, "era state not read")
	assert(J.Has(J.HELLO_PROGRESSION), "progression flag not read")
	assert(bindings["SHIFT-J"] == "JOURNAL_TOGGLE", "Shift-J was not bound")
	assert(disabledAddon == "DungeonJournal", "the old DungeonJournal addon was not turned off")
end)

step("open the journal: classic dungeons", function ()
	J.Toggle()
	tick(1)
	assert(JournalFrame:IsShown(), "window not shown")
	assert(counts.D == 1, "instance list not asked once")
	assert(textShown("^Deadmines$") and textShown("^Scarlet Monastery$"), "classic dungeon tiles missing")
	clickRail("e1/D")
	assert(textShown("^Deadmines$") and not textShown("^Naxxramas$"), "a raid shows among the dungeons")
	assert(find(function (f) return f.__kind == "Texture" and f.__texture == "Interface\\LFGFrame\\UI-LFG-BACKGROUND-DEADMINES"
		and f:IsVisible() end), "Deadmines tile has no Dungeon Finder art")
end)

-- The Source button of Mounts and Pets, and all its hover says.
-- Mounts lists one category at a time, and a search looks through all: a space is in every name.
local function everyMount(on)
	local box = find(isSearch)
	box:SetText(on == false and "" or " ")
	tick(0.5)
end
local function sourceHover()
	local button = assert(find(function (f) return f.__kind == "Button" and f.__text == "Source" and f:IsVisible() end), "no Source button")
	local said, real = {}, GameTooltip
	GameTooltip = setmetatable({ SetText = function (_, t) said = { t } end, AddLine = function (_, t) table.insert(said, t) end }, { __index = real })
	button.__scripts.OnEnter(button)
	GameTooltip = real
	said = table.concat(said, "\n")
	return button, said, function (text) return said:find(text) end
end

step("raids tab: 40 player Naxxramas under classic, locked by era", function ()
	clickRail("e1/R")
	assert(textShown("^Naxxramas$") and not textShown("^Deadmines$"), "Naxxramas missing from classic raids")
	assert(not textShown("Opens at progression stage"), "a lock on the account's view")
	J.SetMasterView("C")
	tick(0.2)
	assert(textShown("Opens at progression stage 6"), "era lock not shown")
	clickRail("e3")
	assert(textShown("^Naxxramas$"), "Naxxramas missing under Wrath, whose row lists all under it")
	assert(textShown("Opens at progression stage 13"), "Wrath era lock not shown")
	-- the other orders, acronyms, and the Filter
	local page = find(isSearch)
	assert(page == J.searchBox, "the list's search box")
	local choose = buttonShown("Organize")
	choose.__scripts.OnClick(choose)
	for _, item in ipairs(lastMenu) do if item.text == "By zone" then item.func() end end
	tick(0.2)
	assert(textShown("^Deadmines$") and textShown("^Scarlet Monastery$"), "By zone, a continent's row")
	clickRail("ek/Westfall")
	assert(textShown("^Deadmines$") and not textShown("^Scarlet Monastery$"), "By zone, a zone")
	page:SetText("sm")
	page.__scripts.OnTextChanged(page)
	tick(0.5)
	assert(textShown("^Scarlet Monastery$") and not textShown("^Deadmines$"), "an acronym")
	page:SetText("")
	page.__scripts.OnTextChanged(page)
	tick(0.5)
	J.SetFilterShown("dungeons", "locked", false)
	tick(0.2)
	assert(not railRow("nor"), "a row with locked instances alone stays though the Filter hides them")
	J.SetMasterView("E")
	tick(0.2)
	assert(railRow("nor"), "the account's view hides locked instances")
	J.ResetFilters("dungeons")
	JournalCharDB.dungeonList.organize, JournalCharDB.dungeonList.at.expansion = nil, "e1"
	J.RefreshPage()
end)

step("open Deadmines: bosses, rares, overview, lockout and requirements", function ()
	J.OpenInstance(6)
	tick(1)
	assert(J.view.page == "instance" and J.view.tier == 0, "didn't move to the instance under its tier")
	assert(textShown("^Edwin VanCleef$") and textShown("^Mr. Smite$"), "boss rows missing")
	assert(textShown("^Rares$") and textShown("^Miner Johnson$"), "rares section missing")
	assert(textShown("^Scaling$"), "instance overview missing")
	assert(textShown("saved, 1/2 defeated"), "lockout not shown: bit 6 is VanCleef")
	assert(textShown("Carry Unsent Letter"), "requirement missing")
	assert(textShown("Drops from Edwin VanCleef"), "requirement's source missing")
	assert(textShown("Optional shortcut: complete .*AvailableQuestIcon.* Blackhand's Command"), "optional shortcut missing")
	assert(textShown("Starts from the item Blackhand's Command, which drops from Edwin VanCleef"), "shortcut quest's item missing")
	assert(textShown("^Progress$"), "progress missing")
end)

step("the way to the entrance, requirement pointers", function ()
	assert(find(function (f) return rawget(f, "go") and rawget(f, "name") and f:IsVisible() and f.name.__text == "Location" end), "no way to the entrance")
	local boss = buttonShown("Show boss")
	assert(boss, "the requirement's boss can't be opened")
end)

step("the Map tab: pins, a picked boss, another page, the player's place, and the client's own maps", function ()
	local maps = J.INSTANCE_MAPS
	local count = 0
	for map, m in pairs(maps) do
		count = count + 1
		local pages = m.floors and #m.floors or m.pages
		for _, list in ipairs({ m.bosses, m.rares, m.ways, m.ends or {} }) do
			for id, p in pairs(list) do assert(p[1] >= 1 and p[1] <= pages and p[2] > -10 and p[2] < 1012 and p[3] > -10 and p[3] < 678, "a pin off its page: " .. map .. ", " .. id) end
		end
		if m.pages then assert(next(m.ways) and #m.levels > 0, "no way in or no level on map " .. map) end
	end
	assert(count == 74, "instances with a map: " .. count)
	-- the numbered pins on the shown page, by their text
	local function pinShown(text)
		return find(function (f) return f.__kind == "Button" and rawget(f, "tip") and rawget(f, "ring") and f:IsVisible() and (f.text.__text or "") == text end)
	end
	local function picture()
		return find(function (f) return f.__kind == "Texture" and f:IsVisible() and type(f.__texture) == "string" and f.__texture:find("Art\\Instances\\%d") end)
	end
	J.Show({ boss = false, tab = "map" })
	tick(1)
	assert(picture() and picture().__texture:find("36_1$"), "the Deadmines' picture isn't shown")
	local vancleef = pinShown("2")
	assert(pinShown("1") and vancleef and pinShown("E"), "pins of the bosses or the entrance missing")
	vancleef.__scripts.OnEnter(vancleef)
	local hover = table.concat(tipLines, " ")
	assert(hover:find("Killed in the current lockout"), "the pin's hover: " .. hover)
	vancleef.__scripts.OnClick(vancleef)
	tick(1)
	assert(J.view.boss == 6, "a click on a pin didn't pick the boss")
	assert(pinShown("2").ring:IsShown() and not pinShown("1").ring:IsShown(), "the picked boss has no ring")
	-- the list keeps the map open
	local smite = find(function (f) return f.__kind == "Button" and rawget(f, "badge") and f:IsVisible() and f.boss and f.boss.key == 3 end)
	smite.__scripts.OnClick(smite)
	tick(1)
	assert(pinShown("1").ring:IsShown(), "the list left the map")
	-- the way to another page and back, in the Scarlet Monastery: a wing a page
	J.OpenInstance(18)
	tick(1)
	J.Show({ boss = false, tab = "map" })
	tick(1)
	local first = picture().__texture
	local nextPage = find(function (f) return f.__kind == "Button" and f:IsVisible() and (f.__text == ">" or (rawget(f, "__fs") and f.__fs.__text == ">")) end)
	nextPage.__scripts.OnClick(nextPage)
	assert(picture().__texture ~= first, "the next page isn't shown")
	J.Show({ boss = 2 })
	tick(1)
	assert(picture().__texture:find("189_" .. maps[189].bosses[2][1] .. "$"), "a picked boss didn't turn to its page")
	-- a place in the world goes to where the tool put the boss that stands there: Rhahk'Zor's room
	local page, x, y = J.PlaceOnInstanceMap(maps[36], -192.4, -448.9, 54.4, 0)
	local pin = maps[36].bosses[0]
	assert(page == pin[1] and math.abs(x - pin[2]) < 12 and math.abs(y - pin[3]) < 12, "the player's place: " .. tostring(x) .. ", " .. tostring(y) .. " for " .. pin[2] .. ", " .. pin[3])
	assert(J.PlaceOnInstanceMap(maps[36], 9000, 9000, 0, 0) == nil, "a place on no level")
	-- the arrow, from the server's answer, only inside
	local function arrowShown() return find(function (f) return f.__kind == "Texture" and f:IsVisible() and f.__texture == "Interface\\AddOns\\Journal\\Art\\Instances\\arrow" end) end
	J.OpenInstance(6)
	J.Show({ boss = false, tab = "map" })
	tick(3)
	assert(not arrowShown(), "an arrow outside of the instance")
	inInstance = true
	tick(3)
	assert(arrowShown(), "no arrow inside the instance")
	inInstance = false
	tick(3)
	assert(not arrowShown(), "the arrow stays after leaving")
	-- Naxxramas: the client's map, whose fourth boss list entry is in the Military Quarter
	J.OpenInstance(159)
	tick(1)
	J.Show({ boss = 8, tab = "map" })
	tick(1)
	assert(find(function (f) return f.__kind == "Texture" and f:IsVisible() and f.__texture == "Interface\\WorldMap\\Naxxramas\\Naxxramas3_12" end), "the client's floor isn't shown")
	J.OpenInstance(6)
	J.Show({ tab = "overview" })
	tick(1)
end)

step("the Map tab: a quest giver a link asks for has a red ring, and its page shows", function ()
	-- in the Scarlet Monastery, on a page that is not the first
	local map = J.INSTANCE_MAPS[189]
	local inst
	J.LoadInstances(function (byId) inst = byId[18] end)
	local x, y, z, page
	local pin = map.bosses[4] -- on a later page: the place in the world that it stands on, from its level's formula and height
	for _, l in ipairs(map.levels) do
		for dz = 0, 30 do
			local h = l.low + dz
			local a, b, det = pin[2] - l.ox, pin[3] - l.oy + l.vz * h, l.ux * l.vy - l.uy * l.vx
			local wx, wy = (a * l.vy - l.uy * b) / det, (l.ux * b - a * l.vx) / det
			if not page and l.page == pin[1] and J.PlaceOnFlatMap(189, wx, wy, h) == pin[1] then x, y, z, page = wx, wy, h, pin[1] end
		end
	end
	assert(page and page > 1, "no place on a later page")
	QUEST_GIVERS = { "Q,C,4321,373,-", "P,q,C,4321,3," .. x .. "," .. y .. "," .. z .. ",1000,0,100,0,Asked Giver" }
	local function ringed() return find(function (f) return f.__kind == "Button" and rawget(f, "ring") and f:IsVisible() and rawget(f, "point") and f.point.npc == "C4321" and f.ring:IsShown() end) end
	J.Fire("CACHE_RESET") -- the points of this instance were asked for before
	J.npcAsked = true
	J.OpenInstance(18, { tab = "map", boss = false, npc = "18:C4321" })
	tick(1)
	assert(J.view.npc == "18:C4321", "the quest giver asked for is lost")
	assert(ringed(), "the quest giver asked for has no ring, or the map isn't on its page")
	J.Show({ boss = 2 })
	tick(1)
	assert(J.view.npc == nil, "a picked boss keeps the quest giver")
	QUEST_GIVERS = nil
	J.OpenInstance(6)
	J.Show({ tab = "overview" })
	tick(1)
end)

step("boss: overview, abilities", function ()
	J.Show({ boss = 6, tab = "overview" })
	tick(1)
	assert(textShown("^3,500$"), "boss health missing")
	assert(textShown("Defeated this lockout"), "kill not shown")
	-- The 3.3.5 client draws a model inside a scroll frame in the wrong place.
	local model = find(function (f) return f.__kind == "DressUpModel" and f:IsVisible() end)
	assert(model, "boss model not shown")
	local p = model:GetParent()
	while p do
		assert(p.__kind ~= "ScrollFrame", "boss model sits inside a scroll frame")
		p = p:GetParent()
	end
	J.Show({ tab = "abilities" })
	tick(0.5)
	assert(textShown("^Arcane Explosion$"), "ability missing")
	assert(textShown("Interruptible") and textShown("Magic"), "ability tags missing")
	assert(not textShown("^Hidden Trigger$"), "a spell without description was listed")
	assert(textShown("^Add: Defias Companion") and textShown("Knockback"), "add missing")
	assert(textShown("1.5 sec"), "cast time missing")
	assert(textShown("^Berserk$") and textShown("Increases attack speed by 150%%"), "server description not shown")
	assert(textShown("Enrage timer: 10 min"), "enrage timer not on its ability")
	assert(textShown("^Hard Enrage$") and textShown("Cast 5 min into the fight"), "enrage row for an unlisted spell missing")
	assert(textShown("^Shadow Prison$") and textShown("Spread out, or else."), "note missing")
	assert(textShown("Important") and textShown("Tank"), "role flags missing")
	assert(not textShown("^Blank Mechanic$"), "a spell with an empty server text was listed")
	local row = find(function (f) return f.__kind == "Button" and rawget(f, "spell") == 7777 and f:IsVisible() end)
	row.__scripts.OnEnter(row)
	local found = false
	for _, l in ipairs(tipLines) do if l:find("attack speed") then found = true end end
	assert(found, "server description not in the tooltip")
	J.Show({ tab = "overview" })
	tick(0.5)
	assert(textShown("Enrage timer: 10 min"), "enrage timer not on the overview")
	assert(textShown("^Rewards$") and textShown("Gives a Defias Coin"), "boss reward missing")
end)

step("loot: warrior filter, slots, links", function ()
	J.Show({ tab = "loot" })
	tick(0.5)
	assert(textShown("^Smite's Plate$") and textShown("^6 items$"), "not everything shown at first")
	J.lootFilter.class = "WARRIOR"
	J.RefreshPage()
	tick(0.5)
	assert(textShown("^Cruel Barb$"), "weapon missing")
	assert(textShown("^Smite's Plate$") == nil, "plate below level 40 shown to a warrior (wants mail)")
	assert(textShown("^Cape of the Brotherhood$"), "cloak missing")
	assert(textShown("^17%%$") and textShown("^Quest items$") and not textShown("^100%%$"), "drop chance missing, or quest items not folded")
	assert(textShown("4 of 6 items"), "filtered count missing")
	assert(textShown("^Leggings of the Fallen Defender$") and textShown("^Token$"), "warrior token missing")
	assert(not textShown("^Mage Blade$"), "a mage-only sword shown to a warrior")
	local token = find(function (f) return f.__kind == "Button" and rawget(f, "data") and f.data.item == 29767 and f:IsVisible() end)
	token.__scripts.OnEnter(token)
	tick(0.5)
	local lines = table.concat(tipLines, "\n")
	assert(counts.K == 1, "token results not asked")
	assert(lines:find("Turns into:") and lines:find("Warbringer Legguards"), "token results missing: " .. lines)
	assert(not lines:find("Legwraps of the Avatar"), "another class's token result shown")
	J.lootFilter.class = nil
	J.ctx.inst = J.Instance(6)
	J.RefreshPage()
	tick(0.5)
	assert(textShown("^Smite's Plate$") and textShown("^Mage Blade$"), "All classes didn't show everything")
	local row = find(function (f) return f.__kind == "Button" and rawget(f, "data") and f.data.item == 5191 and f:IsVisible() end)
	modified.CHATLINK = true
	row.__scripts.OnClick(row)
	modified.CHATLINK = nil
	assert(inserted and inserted:find("Cruel Barb"), "Shift-click didn't link")
	row.__scripts.OnEnter(row)
	-- Shift-compare waits until the worn gear is cached: the 3.3.5 client crashes otherwise.
	local compares = 0
	GameTooltip_ShowCompareItem = function () compares = compares + 1 end
	worn[16] = 12345
	modified.SHIFT = true
	tick(0.2)
	assert(compares == 0, "compared against worn gear the client hasn't cached")
	items[12345] = { "Worn Blade", 2 }
	tick(0.2)
	assert(compares == 1, "no compare once the worn gear was cached")
	modified.SHIFT = nil
	worn[16] = nil
	GameTooltip_ShowCompareItem = function () end
	J.lootFilter.slot = "back"
	J.RefreshPage()
	tick(0.5)
	assert(textShown("^Cape of the Brotherhood$") and not textShown("^Cruel Barb$"), "slot filter")
	J.lootFilter.slot = nil
end)

step("every boss's loot", function ()
	J.Show({ boss = false, tab = "loot" })
	tick(0.5)
	assert(find(function (f) return rawget(f, "section") and f:IsVisible() and f.text.__text == "Edwin VanCleef" end), "no section for the boss")
end)

step("quests: status, rewards, a click opens the quest", function ()
	J.Show({ tab = "quests" })
	tick(0.5)
	assert(textShown("The Defias Brotherhood"), "quest missing")
	assert(textShown("Needs level 22"), "low-level state missing")
	assert(textShown("Starts from Unsent Letter"), "item starter missing")
	assert(textShown("2,650 XP"), "XP missing")
	local row = find(function (f) return f.__kind == "Button" and rawget(f, "quest") and f.quest.id == 166 and f:IsVisible() end)
	-- a click opens the quest on the Quests page, and nothing here
	local open, opened = Journal.OpenQuest, nil
	Journal.OpenQuest = function (id) opened = id end
	row.__scripts.OnClick(row)
	Journal.OpenQuest = open
	tick(0.5)
	assert(opened == 166 and not textShown("bring his head to Tester") and not buttonShown("Show source on map"), "a click on a quest doesn't open it on Quests")
	JournalCharDB.hideDoneQuests = true
	J.RefreshPage()
	tick(0.5)
	assert(not textShown("Red Silk Bandanas"), "done quest not hidden")
end)

step("search: instances, bosses, loot", function ()
	J.OpenSection("dungeons", true)
	J.searchBox:SetFocus()
	J.searchBox:SetText("vanc")
	J.searchBox.__scripts.OnTextChanged(J.searchBox)
	tick(1)
	assert(sent[#sent]:match("^F:%d+:vanc$"), "search not sent: " .. sent[#sent])
	local item = find(function (f) return f.__kind == "Button" and rawget(f, "item") == 5191 and f:IsVisible() end)
	assert(item, "loot result missing")
	item.__scripts.OnClick(item)
	tick(0.5)
	assert(J.view.tab == "loot" and J.view.boss == 6, "result didn't open the boss's loot")
end)

step("Naxxramas: 40 player tab under classic", function ()
	J.OpenInstance(159, { variant = 101 })
	tick(0.5)
	assert(J.view.tier == 0 and J.view.variant == 101, "40 player tab not picked")
	assert(textShown("Opens at progression stage 6"), "40 player lock missing")
	assert(textShown("^1%-40M$") and not buttonShown("1-40M"), "one mode is a line without a menu")
end)

step("/journal inside an instance jumps to it", function ()
	JournalFrame:Hide()
	J.Show({ page = "home" })
	inInstance = true
	SlashCmdList.JOURNAL("")
	tick(1)
	assert(J.view.page == "instance" and J.view.instance == 159 and J.view.variant == 101, "didn't open on the current instance")
	inInstance = false
end)

step("cache: no second instance list with the same stamp", function ()
	local before = counts.D
	JournalFrame:Hide()
	fire("PLAYER_LOGIN")
	tick(4)
	J.Toggle()
	tick(1)
	assert(counts.D == before, "instance list asked again with an unchanged stamp")
end)

step("realm without the module: the echo isn't an answer", function ()
	local noServer = false
	J.On("NO_SERVER", function () noServer = true end)
	J.serverReady = false
	echoOnly = true
	J.SayHello()
	tick(7)
	assert(not J.serverReady, "the echoed HELLO passed for the server's answer")
	assert(noServer, "NO_SERVER didn't fire")
	echoOnly = false
	J.SayHello()
	tick(1)
	assert(J.serverReady, "HELLO after the module came back")
end)

step("mounts tab: catalog, collected first, owned count", function ()
	JournalFrame:Hide()
	SlashCmdList.JOURNALMOUNTS()
	tick(1)
	assert(J.view.section == "mounts", "/mounts didn't open the Mounts tab")
	assert(counts.C == 1 and sent[#sent - 0]:match("^[COWT]"), "catalog not asked")
	everyMount()
	local first = find(function (f) return f.__kind == "Button" and type(rawget(f, "entry")) == "table" and f.entry.id == 470 and f:IsVisible() end)
	first.__scripts.OnClick(first)
	tick(0.5)
	assert(textShown("Collected: |cffffffff1 / 3|r"), "collected count wrong (the unknown spell must not count)")
	assert(textShown("^Black Stallion$") and textShown("^Brown Horse$") and textShown("^Blue Wind Rider$"), "mount rows missing")
	assert(textShown("Opens at progression stage 8"), "era lock on the wind rider missing")
	assert(select(3, sourceHover())("Vendors\nKatie Hunter"), "sources of the first (collected) mount not shown")
end)

step("mount sources: cost, boss link, quest, achievement, trainer, note, more", function ()
	assert(not textShown("Where to get it") and not textShown("40 Player"), "the list isn't in the hover alone")
	local button, said, says = sourceHover()
	assert(says("Drops\nEdwin VanCleef %- 1.5%%\nThe Deadmines\nand 1 more"), "boss source missing")
	assert(says("from a trainer"), "where a crafted one's recipe comes from is missing")
	assert(says("Quests\n[^\n]*The Defias Brotherhood"), "quest source missing")
	local _, questLines = said:gsub("The Defias Brotherhood", "")
	assert(questLines == 1, "a quest's versions are listed apart: " .. questLines)
	assert(says("from Gryan Stoutmantle") and not says("Horde Giver"), "not the character's faction's version")
	assert(says("\nfrom Gryan Stoutmantle, Westfall, level 22 %- "), "a quest both factions have is marked with one")
	assert(says("Achievements\nLeeroy!"), "achievement source missing")
	assert(says("Trainers\n"), "trainer source missing")
	assert(says("Ask a GM, nicely."), "note missing")
	assert(says("and 3 more vendors"), "more row missing")
	assert(says("Coin Shop: 180"), "coin shop source missing")
	assert(says("you have 34 %(%+5 in your bags%)"), "coins in hand not filled in from T: " .. tostring(sent[#sent]))
	assert(says("Black Market: Mister Chu") and says("Up for bid now: 6500"), "Black Market source or its auction missing")
	assert(says("Guild Vendors\nMirabel Ashford") and says("guild level 20, Exalted with your guild"),
		"guild vendor source missing")
	assert(says("1.5%%") and not says("about 1 in"), "a drop chance is a percentage alone")
	assert(counts.T and counts.T >= 1, "live coin shop / auction info not asked")
	-- A click goes to the likeliest source: the vendor, which always has it.
	-- This server is from before NEAR, so the vendor has no place to show (tools/sources_test.lua has one that knows it).
	assert(not says("flag") and says("Click to open the achievement."), "the hover doesn't say what a click does: " .. said)
	J.LoadSources("mounts", { id = 470 }, function (list)
		for _, s in ipairs(list) do if s.kind == "D" then select(3, J.LikeliestSource({ s }, "M", 470))() break end end
	end)
	tick(1)
	assert(J.view.section == "dungeons" and J.view.instance == 6 and J.view.boss == 6 and J.view.tab == "loot"
		and J.view.variant == 0, "boss source didn't open the dungeon journal on its loot and difficulty")
end)

step("mounts: summon, filters, search", function ()
	J.OpenSection("mounts")
	tick(0.5)
	local summon = buttonShown("Mount")
	assert(summon, "no Mount button for a collected mount")
	-- Above the model (a sibling at the pane's level + 1), or the model's drag handler gets the click.
	assert(summon:GetFrameLevel() > summon:GetParent():GetFrameLevel() + 1, "Summon button not above the model")
	summon.__scripts.OnClick(summon)
	assert(called == "MOUNT:1", "CallCompanion not called")
	local model = find(function (f) return f.__kind == "DressUpModel" and f:IsVisible() and f.__creature == 308 end)
	assert(model and model:GetModel() ~= "", "collected mount has no model")
	assert(not (model.lockLayer and model.lockLayer:IsVisible()), "a collected mount shows the padlock")
	-- One you haven't collected: still previewed, dimmed and locked, once the client has the creature.
	local horse = find(function (f) return f.__kind == "Button" and type(rawget(f, "entry")) == "table" and f.entry.id == 458 and f:IsVisible() end)
	horse.__scripts.OnClick(horse)
	tick(0.2)
	assert(model.__creature == 284 and model:IsVisible(), "an uncollected mount isn't previewed")
	assert(model.lockLayer and model.lockLayer:IsVisible(), "no padlock on an uncollected mount")
	assert(model.lockLayer:GetFrameLevel() > model:GetFrameLevel(), "padlock under the model")
	assert(not buttonShown("Summon"), "Summon offered for an uncollected mount")
	picked = nil
	horse.__scripts.OnDragStart(horse)
	assert(picked == nil, "dragging an uncollected mount picked something up")
	-- SetCreature never queries a creature the client lacks: the addon asks the server for it.
	tick(1)
	assert(creatureRecordsSent[284] == 1, "the uncached creature's record wasn't asked for")
	assert(not creatureRecordsSent[308], "asked for a creature the client already had")
	assert(model:GetModel() ~= "" and model.__ambient == 0.3, "the uncollected mount didn't load dimmed")
	local stallion = find(function (f) return f.__kind == "Button" and type(rawget(f, "entry")) == "table" and f.entry.id == 470 and f:IsVisible() end)
	stallion.__scripts.OnClick(stallion)
	tick(0.2)
	assert(model.__creature == 308 and not model.lockLayer:IsVisible() and model.__ambient == 0.7, "back on a collected one: still locked")
	-- The view: every mount starts from its fit, whatever was done to the one before.
	assert(JournalDB.modelViews == nil, "views are saved again")
	local fit = model.__scale
	-- A mount smaller than its frame is brought closer at its own size, so the first steps out only move it away.
	for _ = 1, 8 do model.__scripts.OnMouseWheel(model, -1) end
	assert(model.__scale < fit, "the wheel didn't zoom out")
	horse.__scripts.OnClick(horse)
	tick(0.2)
	assert(model.__creature == 284 and model.__scaleAtLoad == 1 and model.__scale == fit, "the next mount didn't load from neutral")
	stallion.__scripts.OnClick(stallion)
	tick(0.2)
	assert(model.__creature == 308 and model.__scaleAtLoad == 1 and model.__scale == fit, "it kept the last zoom")
	model.__scripts.OnMouseWheel(model, -1)
	model.__scripts.OnMouseDown(model, "MiddleButton")
	assert(model.__scale == fit, "a middle click didn't reset it")
	-- Closed window, an event refreshes the page: nothing loads, and the next show does.
	model.__scripts.OnHide(model)
	model.__shown = false
	model.__creature = nil
	J.ShowCreature(model, 308)
	assert(model.__creature == nil and not model.shownEntry, "a hidden model loaded")
	model.__shown = true
	J.ShowCreature(model, 308)
	assert(model.__creature == 308 and model.__scaleAtLoad == 1 and model.__scale == fit, "showing it again lost the fit")
	-- Dragged to an action bar: the companion, as the stock Mounts tab hands it over.
	stallion.__scripts.OnDragStart(stallion)
	assert(picked == "MOUNT:1", "dragging a collected mount didn't pick it up: " .. tostring(picked))
	-- The selected one's big icon in the detail pane drags the same way.
	local iconDrag = find(function (f)
		return f.__kind == "Button" and f:GetParent() == model:GetParent() and f.__scripts.OnDragStart and f:IsVisible()
	end)
	assert(iconDrag, "the detail pane's icon can't be dragged")
	picked = nil
	iconDrag.__scripts.OnDragStart(iconDrag)
	assert(picked == "MOUNT:1", "dragging the detail icon didn't pick the mount up: " .. tostring(picked))
	J.SetFilterShown("mounts", "collected", false)
	assert(not textShown("^Black Stallion$") and textShown("^Brown Horse$"), "collected filter")
	J.SetFilterShown("mounts", "collected", true)
	J.SetFilterShown("mounts", "ground", false)
	assert(textShown("^Blue Wind Rider$") and not textShown("^Brown Horse$"), "flying filter")
	J.SetFilterShown("mounts", "ground", true)
	-- What nothing gives is listed until it is unticked, and counts in neither.
	assert(textShown("^Twilight Witch's Sweeper$") and textShown("Collected: |cffffffff1 / 3|r"), "an unobtainable mount isn't listed, or counts")
	J.SetFilterShown("mounts", "unobtainable", false)
	assert(not textShown("^Twilight Witch's Sweeper$") and textShown("Collected: |cffffffff1 / 3|r"), "Unobtainable unticked")
	J.SetFilterShown("mounts", "unobtainable", true)
	assert(next(JournalCharDB.filters.mounts) == nil, "a choice back at its default is still saved")
end)

step("mounts: sort by newest and oldest, open on a new one", function ()
	-- The Black Stallion was there at login (dated 0); the Brown Horse is learned now.
	local at = JournalDB.acquired and JournalDB.acquired.Evermore and JournalDB.acquired.Evermore.mounts
	assert(at and at.at[470] == 0, "a mount had at login isn't dated as before the count")
	tick(5)
	table.insert(companions.MOUNT, { 284, "Brown Horse", 458, "Interface\\Icons\\M", false })
	fire("COMPANION_LEARNED")
	tick(1)
	assert((at.at[458] or 0) > 0, "a mount learned while playing isn't dated")
	local catalog
	J.LoadCatalog("mounts", function (c) catalog = c end)
	local function first() return (J.FilteredEntries("mounts", catalog, ""))[1].id end
	assert(first() == 470, "by name: Black Stallion first")
	J.SetCollectionSort("mounts", "newest")
	assert(first() == 458, "newest first: the Brown Horse should lead")
	J.SetCollectionSort("mounts", "oldest")
	assert(first() == 470, "oldest first: the Black Stallion should lead")
	local list = J.FilteredEntries("mounts", catalog, "")
	assert(not list[#list].mine, "an uncollected one sorted above a collected one")
	J.SetCollectionSort("mounts", nil)
	-- The column heads over the list: the newest first, then the oldest, and the names both ways.
	local function heading(name) return assert(find(function (f) return rawget(f, "column") and f.column.name == name and f:IsVisible() end), "no column " .. name) end
	local function clicked(name)
		heading(name).__scripts.OnClick(heading(name))
		assert(heading(name).arrow:IsShown(), "no arrow on " .. name)
		return J.CollectionSort("mounts")
	end
	assert(clicked("Collected") == "newest" and clicked("Collected") == "oldest" and clicked("Name") == nil and clicked("Name") == "za", "the column heads")
	assert(first() ~= 470, "by name backwards")
	J.SetCollectionSort("mounts", nil)
	-- LearnedAlert's toast: the journal opens on it, scrolled to it, past a filter that hid it.
	local scroll = find(function (x) return x.__kind == "ScrollFrame" and (x.__name or ""):find("List") and x:IsVisible() end)
	JournalFrame:Hide()
	J.SetFilterShown("mounts", "collected", false)
	scroll.__offset = 3
	assert(Journal.ShowCollection("MOUNT", 458), "ShowCollection refused")
	tick(0.5)
	assert(JournalFrame:IsShown() and J.view.section == "mounts", "the toast didn't open the Mounts tab")
	assert(J.FilterShown("mounts", "collected"), "the collected filter still hides the new mount")
	assert(JournalCharDB.collectionSelected.mounts == 458, "the new mount isn't selected")
	assert(textShown("^Brown Horse$") and FauxScrollFrame_GetOffset(scroll) == 0, "the list wasn't scrolled to it")
	assert(not Journal.ShowCollection("nothing", 1), "an unknown kind was accepted")
	table.remove(companions.MOUNT)
	fire("COMPANION_LEARNED")
	tick(1)
end)

step("pets and toys tabs", function ()
	J.OpenSection("pets")
	tick(1)
	assert(textShown("^Bombay Cat$") and textShown("^Cornish Rex Cat$"), "pet rows missing")
	assert(textShown("Collected: |cffffffff1 / 2|r"), "pet count wrong")
	-- Auto-summon: the box shows once mod-pet-loot answers, and ticking it picks the pet.
	local function autoBox()
		return find(function (f) return f.__kind == "CheckButton" and rawget(f, "label") and f.label.__text == "Auto-summon" and f:IsVisible() end)
	end
	local box = autoBox()
	assert(box, "no Auto-summon box for a collected pet")
	assert(not box:GetChecked(), "Auto-summon ticked before anything was picked")
	box:SetChecked(true)
	box.__scripts.OnClick(box)
	tick(0.2)
	assert(petLoot.sent[#petLoot.sent] == "S:10673", "ticking Auto-summon didn't pick the pet: " .. tostring(petLoot.sent[#petLoot.sent]))
	assert(autoBox():GetChecked() and textShown("Auto%-summoned"), "the picked pet isn't shown as auto-summoned")
	box:SetChecked(false)
	box.__scripts.OnClick(box)
	tick(0.2)
	assert(petLoot.sent[#petLoot.sent] == "S:0", "unticking Auto-summon didn't turn it off")
	assert(not autoBox():GetChecked() and not textShown("Auto%-summoned"), "Auto-summon still on after unticking")
	-- A realm without mod-pet-loot (or with auto-summon off) never answers: no box.
	J.autoSummon = nil
	J.Fire("AUTO_SUMMON")
	tick(0.2)
	assert(not autoBox(), "Auto-summon box shown with no answer from the realm")
	fire("CHAT_MSG_ADDON", "PETLOOT", "A:0", "WHISPER", "Tester")
	tick(0.2)
	-- The client renumbered the list since it was read: the summon finds the pet's index afresh.
	table.insert(companions.CRITTER, 1, { 7380, "Cornish Rex Cat", 10674, "Interface\\Icons\\P", false })
	called = nil
	local petSummon = buttonShown("Summon")
	assert(petSummon, "no Summon button for a collected pet")
	petSummon.__scripts.OnClick(petSummon)
	assert(called == "CRITTER:2", "CallCompanion not called with the pet's current index: " .. tostring(called))
	local cat = find(function (f) return f.__kind == "Button" and type(rawget(f, "entry")) == "table" and f.entry.id == 10673 and f:IsVisible() end)
	picked = nil
	cat.__scripts.OnDragStart(cat)
	assert(picked == "CRITTER:2", "dragging a pet didn't pick it up by its current index: " .. tostring(picked))
	table.remove(companions.CRITTER, 1)
	tick(1)
	-- A pet the character has that the catalog leaves out (nothing on the realm gives it) is
	-- listed all the same, unobtainable, with no question to the server about its sources.
	table.insert(companions.CRITTER, { 16069, "Gurky", 27241, "Interface\\Icons\\P", false })
	J.Fire("COMPANIONS")
	tick(1)
	assert(textShown("^Gurky$"), "an owned pet the catalog lacks isn't listed")
	assert(textShown("Collected: |cffffffff2 / 3|r"), "pet count wrong with an owned pet the catalog lacks")
	local gurky = find(function (f) return f.__kind == "Button" and type(rawget(f, "entry")) == "table" and f.entry.id == 27241 and f:IsVisible() end)
	local before = counts.W or 0
	gurky.__scripts.OnClick(gurky)
	tick(0.5)
	assert((counts.W or 0) == before, "sources asked for a pet the catalog lacks")
	assert(select(3, sourceHover())("Nothing on this realm gives it"), "no 'nothing gives it' for a pet the catalog lacks")
	assert(buttonShown("Summon"), "no Summon button for an owned pet the catalog lacks")
	-- It's new, so it's in the recent strip; a click there sends the pet that is out away and calls it.
	local tile = find(function (f) return f.__kind == "Button" and type(rawget(f, "recent")) == "table" and f.recent.id == 27241 and f:IsVisible() end)
	assert(tile, "a new pet isn't in Recent pets")
	companions.CRITTER[1][5] = true
	tile.__scripts.OnClick(tile, "LeftButton")
	assert(called == "dismiss:CRITTER", "the pet that is out wasn't dismissed first: " .. tostring(called))
	tick(0.1)
	assert(called == "CRITTER:2", "the recent pet wasn't called: " .. tostring(called))
	-- A right-click on a row does the same.
	called = nil
	gurky.__scripts.OnClick(gurky, "RightButton")
	tick(0.1)
	assert(called == "CRITTER:2", "a right-click didn't summon: " .. tostring(called))
	companions.CRITTER[2][5] = false
	table.remove(companions.CRITTER)
	J.Fire("COMPANIONS")
	tick(1)
	assert(not textShown("^Gurky$"), "a pet the character no longer has is still listed")

	-- mod-companion-auras: the Pets tab asked for the list; the realm answers with auras and names.
	local asked = false
	for _, m in ipairs(compAuras.sent) do if m == "SYNC" then asked = true end end
	assert(asked, "the Pets tab didn't ask mod-companion-auras for its list")
	local autoBefore = J.autoSummon
	spellNames[90001] = "Companion: Feline"
	fire("CHAT_MSG_ADDON", "CompAuras", "SYNC", "WHISPER", "Tester")   -- our own request echoed: ignored
	fire("CHAT_MSG_ADDON", "CompAuras", "A|7385,90001,1;7384,90001,0", "WHISPER", "Tester")
	fire("CHAT_MSG_ADDON", "CompAuras", "N|7385|Whiskers", "WHISPER", "Tester")
	fire("CHAT_MSG_ADDON", "CompAuras", "E|", "WHISPER", "Tester")
	tick(0.5)
	local named = find(function (f) return f.__kind == "Button" and type(rawget(f, "entry")) == "table" and f.entry.id == 10673 and f:IsVisible() end)
	named.__scripts.OnClick(named)
	tick(0.5)
	assert(textShown("^Whiskers$"), "the pet's own name isn't shown")
	assert(textShown("Bombay Cat"), "the pet's normal name isn't shown with its own name")
	assert(textShown("Companion: Feline") and textShown("Rare"), "the pet's aura isn't shown")
	assert(buttonShown("Rename") and buttonShown("Reset name"), "no Rename / Reset name for a collected pet")
	local renameButton = buttonShown("Rename")
	renameButton.__scripts.OnClick(renameButton)
	assert(popup and popup.which == "JOURNAL_RENAME_COMPANION" and popup.data.id == 10673, "Rename didn't open the name box")
	local resetButton = buttonShown("Reset name")
	resetButton.__scripts.OnClick(resetButton)
	assert(compAuras.sent[#compAuras.sent] == "NAME|7385", "Reset name didn't ask for the normal name back")
	fire("CHAT_MSG_ADDON", "CompAuras", "R|7385", "WHISPER", "Tester")
	tick(0.5)
	assert(not textShown("^Whiskers$") and not buttonShown("Reset name"), "the name wasn't reset")
	fire("CHAT_MSG_ADDON", "CompAuras", "F|7385", "WHISPER", "Tester")
	assert(UIErrorsFrame.messages[#UIErrorsFrame.messages] == "That name isn't allowed.", "a refused name wasn't said")
	assert(J.autoSummon == autoBefore, "mod-companion-auras' answers changed the Auto-summon box")
	J.OpenSection("toys")
	tick(1)
	assert(counts.O and counts.O >= 1, "owned toys not asked")
	assert(textShown("^Orb of Deception$") and textShown("^Piccolo of the Flaming Fire$"), "toy rows missing")
	-- Tofu (C8): a toy counts only in its trophy slot: Piccolo is there, the Orb only in the bags.
	assert(counts.TRPL and counts.TRPL >= 1, "trophy slots not asked")
	assert(textShown("Collected: |cffffffff1 / 2|r"), "toy count wrong (only a toy in its trophy slot is collected)")
	local orb = find(function (f) return f.__kind == "Button" and type(rawget(f, "entry")) == "table" and f.entry.id == 1973 and f:IsVisible() end)
	orb.__scripts.OnClick(orb)
	tick(0.2)
	assert(textShown("in your bags: drag it to its trophy slot"), "a toy in the bags isn't said to need its slot")
	orb.__scripts.OnDragStart(orb)
	assert(picked == "bag:0:1", "dragging a toy didn't pick it up from its bag slot")
	local trophySlot = find(function (f) return f.__kind == "Button" and f.__scripts.OnReceiveDrag and rawget(f, "entry") == nil and f:IsVisible() end)
	assert(trophySlot, "no trophy slot on the toy's page")
	trophySlot.__scripts.OnReceiveDrag(trophySlot)
	tick(0.5)
	local dropped = false
	for _, m in ipairs(sent) do if m:match("^TRPD:%d+:1973:P:0:1$") then dropped = true end end
	assert(counts.TRPD == 1 and dropped, "the drop didn't put the Orb in from backpack slot 1")
	assert(trophyOrb, "the fake server didn't get the Orb from backpack slot 1")
	tick(1)
	assert(textShown("Collected: |cffffffff2 / 2|r"), "the toy count didn't go up once the Orb was in its slot")
	assert(textShown("In its trophy slot"), "the slot doesn't say the Orb is in it")
	trophySlot.__scripts.OnClick(trophySlot)
	tick(1)
	assert(counts.TRPW == 1 and not trophyOrb, "clicking the full slot didn't take the Orb out")
	assert(textShown("Collected: |cffffffff1 / 2|r"), "the toy count didn't go down once the Orb was taken out")
	assert(not J.NoticeShown() and buttonShown("Equip"), "no Equip button for a trinket toy in the bags")
	local use = buttonShown("Equip")
	assert(use:GetParent() == UIParent, "the secure Use button must not sit inside the journal")
	fire("PLAYER_REGEN_DISABLED")
	assert(not buttonShown("Equip"), "Use button not hidden going into combat")
	assert(use:GetNumPoints() == 0, "the hidden Use button still anchored to the journal in combat")
	fire("PLAYER_REGEN_ENABLED")
	assert(buttonShown("Equip"), "Use button not back after combat")
	local piccolo = find(function (f) return f.__kind == "Button" and type(rawget(f, "entry")) == "table" and f.entry.id == 13379 and f:IsVisible() end)
	piccolo.__scripts.OnClick(piccolo)
	tick(0.2)
	assert(not buttonShown("Use") and not buttonShown("Equip"), "a Use button for a toy in the bank")
	assert(textShown("in its trophy slot, put in by Altchar"), "a toy in its trophy slot doesn't name who put it in")
	-- Tofu (C8): Wardrobe, a sub-tab of Collections with the same slots.
	J.OpenSection("appearance")
	tick(1)
	assert(J.view.section == "appearance", "the Wardrobe tab didn't open")
	assert(textShown("Collected: |cffffffff0 / 2|r"), "tabards and shirts count wrong")
	-- Worn on the player's own character, with its icon beside the name.
	do
		local info, wore = GetItemInfo, {}
		function GetInventoryItemLink() end
		function GetItemInfo(item)
			return "A Shirt", "item:" .. item, 1, 1, 1, "Armor", "Miscellaneous", 1, "INVTYPE_BODY", "Interface\\Icons\\X", 100
		end
		methods.SetUnit = function (self) self.__creature = nil end
		methods.Undress = function () table.insert(wore, "undressed") end
		methods.TryOn = function (_, link) table.insert(wore, link) end
		J.Fire("ITEM_INFO")
		tick(0.5)
		local model = find(function (f) return f.__kind == "DressUpModel" and f:IsVisible() and f.playerKey end)
		assert(model and wore[1] == "undressed" and wore[#wore] == model.playerKey, "a shirt isn't put on the player's character")
		local n = #wore
		J.Fire("ITEM_INFO")
		tick(0.5)
		assert(#wore == n, "the character is dressed again for the same shirt")
		GetItemInfo, methods.SetUnit, methods.Undress, methods.TryOn = info, nil, nil, nil
	end
end)

step("Treasures: a fish in the bags, and a row of sub-tabs too long for the window", function ()
	J.OpenSection("fish", true)
	tick(4)
	Journal.ShowCollection("fish", 6292)
	tick(0.5)
	assert(textShown("in your bags: drag it to its trophy slot"), "a fish in the bags doesn't say so")
	-- A row of sub-tabs too long for the window goes on in a second one, and no tab loses its completion.
	local width, perLetter = methods.GetWidth, 5
	methods.GetWidth = function (self)
		if self.__kind == "Button" and rawget(self, "__parent") == J.subBar then return perLetter * #(self:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") + 24 end
		return width(self)
	end
	Journal.SetTabProgress("mounts", 1, 9, "")
	assert(subLabel("Mounts") == "Mounts (11%)", "a row that fits lost its percentages: " .. subLabel("Mounts"))
	local height = J.subBar:GetHeight()
	perLetter = 12
	Journal.SetTabProgress("mounts", 1, 9, "")
	assert(subLabel("Mounts") == "Mounts (11%)" and subLabel("Treasures"):find("^Treasures %(0/2"), "a row too long lost them: " .. subLabel("Mounts") .. ", " .. subLabel("Treasures"))
	assert(J.subBar:GetHeight() > height, "no second row: " .. J.subBar:GetHeight())
	methods.GetWidth = width
end)

step("the Stable tab: a character that is no hunter sees the account's looks", function ()
	J.OpenSection("stable", true)
	tick(2)
	local white = assert(find(function (f) return f.__kind == "Button" and rawget(f, "side") and type(rawget(f, "row")) == "table" and f.row.look and f.row.name == "Tiger: white" and f:IsVisible() end), "the white tigers")
	white.__scripts.OnClick(white)
	tick(1)
	assert(textShown("^White$") and textShown("Noodle, Zhaal's") and textShown("^Test Tiger$") and textShown("^Westfall$"), "the looks and who has one")
	local function view(name) local b = find(function (f) return f.__kind == "Button" and type(rawget(f, "text")) == "table" and f.text.__text == name and f:IsVisible() end) b.__scripts.OnClick(b) end
	view("Stables")
	tick(2)
	assert(Journal.IsTabShown("charpet") and textShown("^There are no hunters here"), "the Stables without a hunter, on the Pet page: " .. tostring(J.view.section))

	view("Pet")
	tick(2)
	assert(textShown("^No Pet Active$") and popup and popup.which == "JOURNAL_NO_PET", "the Pet page without a pet")
	StaticPopup_Hide("JOURNAL_NO_PET")
	J.OpenSection("stable", true)
	tick(1)
end)

step("every Collections page: the count line, the newest five, the column heads, and Organize", function ()
	for key, title in pairs({ mounts = "Recent mounts", pets = "Recent pets", toys = "Recent toys", consumables = "Recent consumables", appearance = "Recent clothing", curiosities = "Recent curiosities", fish = "Recent treasures", gear = false, stable = "Recent pets" }) do
		J.OpenSection(key, true)
		tick(2)
		if title then assert(textShown("^" .. title .. "$"), key .. " has no " .. title) else assert(not textShown("^Recent "), key .. " has the newest five") end
		assert(textShown("|cffffffff[%d,]+ / [%d,]+|r$"), key .. " has no count line")
		assert(buttonShown("Organize"), key .. " has no Organize")
		local had = find(function (f) return rawget(f, "column") and f.column.key == "had" and f:IsVisible() end)
		assert(had, key .. " has no column for when")
		had.__scripts.OnClick(had)
		tick(0.5)
		assert(J.CollectionSort(key) == "newest" and had.arrow:IsShown(), key .. ": the column doesn't sort by newest")
		J.SetCollectionSort(key, nil)
	end
end)

step("the Collections sidebar: by source, a category's list and count, a link into another, Back, the other orders, the type filter, and what a source says", function ()
	J.OpenSection("mounts", true)
	tick(1)
	local function listed()
		return #findAll(function (f) return f.__kind == "Button" and type(rawget(f, "entry")) == "table" and rawget(f, "marks") and f:IsVisible() end)
	end
	everyMount()
	local all = listed()
	everyMount(false)
	assert(all > 1 and not railRow("all") and listed() < all, "a row lists everything")
	-- A group only opens: Vendor holds two, Container one, which takes the group's name.
	assert(railRow("S:g1").category.total == 2 and railRow("S:64-54218").category.name == "Container" and not railRow("S:g64"), "by source")
	if not railRow("S:1-1") then railRow("S:g1").__scripts.OnClick(railRow("S:g1")) end -- open when the page starts in it
	tick(0.2)
	local city = railRow("S:1-1")
	assert(city.category.name == "City Mounts", "a heading's name")
	city.__scripts.OnClick(city)
	tick(0.5)
	assert(listed() == 1 and textShown("^Brown Horse$") and textShown("^Vendor: City Mounts$") and not textShown("^Blue Wind Rider$"), "City Mounts lists " .. listed())
	assert(textShown("Collected: |cffffffff0 / 1|r"), "the category's count")
	local tree = JournalCharDB.collectionTree.mounts
	Journal.ShowCollection("mounts", 32244)
	tick(0.5)
	assert(textShown("^Blue Wind Rider$") and tree.S == "S:1-4", "a link didn't open its mount's category: " .. tostring(tree.S))
	Journal.Back()
	tick(0.5)
	assert(textShown("^Brown Horse$") and tree.S == "S:1-1", "Back didn't return to City Mounts: " .. tostring(tree.S))
	for order, id in pairs({ R = "R:g3", E = "E:g0" }) do
		tree.order = order
		J.Fire("COLLECTION_OWNED", "mounts")
		tick(0.2)
		assert((railRow(id) or railRow(order .. ":3-1")) and not railRow("S:g1") and listed() >= 1 and listed() < all, "in the order " .. order)
	end
	tree.order, tree.S = nil, nil
	everyMount()
	J.SetFilterShown("mounts", "type-horse", false)
	tick(0.2)
	assert(listed() == all - 1 and not textShown("^Brown Horse$"), "the type filter")
	J.SetFilterShown("mounts", "type-horse", true)
	tick(0.2)
	everyMount(false)
	-- Every new thing a source says.
	Journal.ShowCollection("mounts", 32244)
	tick(1)
	tick(4)
	local _, said, says = sourceHover()
	assert(says("Exalted with Stormpike Guard") and says("PvP rank 11") and says("only before progression stage 2"), "a vendor's terms")
	assert(says("under 0.01%%") and says("only on the hard version"), "a slight chance on the hard version")
	assert(says("Dungeon Finder: Coren Direbrew\n") and says("once a day, |cff66ccffDuring Brewfest"), "a holiday boss")
	assert(says(" Fishing: Highland Mixed School") and says(" Auction House\n"), "a school of fish, and the auction house")
	assert(says("0.45%%\n|cffc0c0c0To get that:|r Vendor: Meezlo Coinwhistle %- GM Island"), "where a box comes from")
end)

-- Tofu: a quest's line and a chain's header on the Quests page, and the last request that isn't the pane's own.
local function questLine(id)
	return find(function (f) return f.__kind == "Button" and type(rawget(f, "quest")) == "table" and f.quest.id == id and f:IsVisible() end)
end
local function questHeader(key)
	return find(function (f) return f.__kind == "Button" and rawget(f, "key") == key and rawget(f, "pips") and f:IsVisible() end)
end
local function asked()
	for i = #sent, 1, -1 do
		if not sent[i]:match("^QD:") and not sent[i]:match("^QST") and not sent[i]:match("^QAR") and not sent[i]:match("^W:") then return sent[i] end
	end
end
local function wasSent(pattern)
	for i = #sent, 1, -1 do if sent[i]:match(pattern) then return true end end
	return false
end

step("quests tab: headings, where you are, chains, era, search, filters", function ()
	JournalCharDB.questSectionsOpen = true -- sections start closed
	SlashCmdList.JOURNALQUESTS()
	tick(1)
	assert(J.view.section == "quests", "/quests didn't open the Quests tab")
	assert(counts.G == 1, "headings not asked")
	assert(asked():match("^Z:%d+:40:E:Z$"), "the heading you're in (Westfall) not opened: " .. asked())
	assert(textShown("^Eastern Kingdoms$") and textShown("^Outland$") and textShown("^Miscellaneous$") and not textShown("^Classes$"), "group rows missing")
	assert(textShown("^Westfall"), "zone row missing")
	assert(subLabel("Quests"):find("34/367", 1, true), "overall count wrong: " .. subLabel("Quests"))
	assert(railRow("ZE").category.done == 31 and railRow("ZE").category.total == 72 and railRow(40).note:GetText() == "10-20" and railRow(3483) == nil, "the sidebar's continent, levels, or closed branches")
	-- Tofu: a chain is one group under a header, closed until clicked; its breadcrumb (from
	-- another zone) counts in it and shows first; a repeatable done before is tagged.
	assert(textShown("^The Defias Brotherhood") and questHeader(166).done == 0 and questHeader(166).total == 3, "chain group header missing")
	assert(not questLine(167), "a closed chain group shows its steps")
	assert(questLine(7778).check:IsShown() and textShown("Daily|r"), "repeatable done before not checked")
	assert(textShown("^Sentinel Hill$"), "loose quests not under their subzone")
	assert(find(function (f) return f.__kind == "Button" and rawget(f, "pips") and f:IsVisible() and f.pips[3] and f.pips[3]:IsShown() end), "a chain has no square per quest")
	local header = questHeader(166)
	header.__scripts.OnClick(header)
	assert(questLine(167), "chain step missing")
	assert(questLine(7777).crumb and textShown("Breadcrumb") and questLine(7777).icon:GetTexture():match("NotReady"), "breadcrumb missing from its chain group")
	assert(JournalCharDB.questGroups[166] == true, "open group not remembered")
	assert(questLine(9999).icon:GetTexture():match("LOCK"), "era-locked quest not marked: " .. tostring(questLine(9999).icon:GetTexture()))
	local row = questLine(167)
	row.__scripts.OnClick(row)
	tick(0.5)
	assert(textShown("^Unavailable$") and textShown("Finish The Defias Brotherhood first"), "the pane doesn't say why")
	assert(wasSent("^QD:%d+:167$") and wasSent("^QSTI:%d+:167$"), "the quest's detail or sources not asked")
	-- the pane: both givers, what to do, and the turn-in; no flag and nothing to pick
	assert(textShown("^Sources$") and textShown("^Gryan Stoutmantle$") and textShown("^Sentinel Hill, The tower$") and textShown("^Wanted Poster$"), "sources missing")
	assert(not buttonShown("Set waypoint") and not buttonShown("Open in Exploration"), "the old buttons are still there")
	local function paneRow(what, detail) return find(function (f) return f.__kind == "Button" and rawget(f, "title") and rawget(f, "detail") and f:IsVisible() and (f.title:GetText() or ""):find(what, 1, true) and (not detail or f.detail:GetText() == detail) end) end
	assert(textShown("^Details$") and textShown("^Goes away for good once you turn in .*The Defias Brotherhood") and textShown("^Goes away at 6 with .*Stormwind") and textShown("^One of 5 quests that take turns%. On offer today%.$"), "what ends it isn't shown")
	assert(textShown("^Turn%-in$") and paneRow("Slay Edwin VanCleef") and paneRow("Head of VanCleef") and textShown("^Inside Deadmines$"), "what to do isn't listed")
	paneRow("Slay Edwin VanCleef").__scripts.OnEnter(paneRow("Slay Edwin VanCleef"))
	paneRow("Slay Edwin VanCleef").__scripts.OnLeave(paneRow("Slay Edwin VanCleef"))
	assert(not buttonShown("Source") and not buttonShown("Turn in"), "the Source and Turn in buttons are still there")
	-- a source and the turn-in by their lines open Exploration on the spot, and Back returns
	local function opens(button, name, page)
		button.__scripts.OnClick(button)
		tick(0.5)
		assert(J.view.section == "explore" and JournalCharDB.tofuExplore.page == page and textShown("^" .. name .. "$"), name .. " isn't marked on Exploration")
		Journal.Back()
		tick(0.5)
		assert(J.view.section == "quests" and textShown("^Turn%-in$"), "Back doesn't return to the quest")
	end
	opens(paneRow("Gryan Stoutmantle"), "Gryan Stoutmantle", 40)
	opens(paneRow("Wanted Poster"), "Wanted Poster", 17)
	-- Expand gives the map the whole pane, Shrink gives it back; another quest starts small
	local function press(name) local b = assert(buttonShown(name), "no button " .. name) b.__scripts.OnClick(b) tick(0.5) end
	press("Expand")
	assert(not textShown("^Sources$") and not textShown("^Progress$") and textShown("^Objectives$") and buttonShown("|cffb0b0b0Elwynn Forest|r"), "the large map leaves more than the objectives")
	local large = assert(find(function (f) return rawget(f, "SetStill") and rawget(f, "size") == nil and f:IsVisible() and not rawget(f, "still") end), "the large map")
	assert(select(4, large:GetPoint()) == 0 and large.width >= large:GetParent():GetWidth() - 6, "the large map isn't as wide as the pane: " .. large.width .. " of " .. large:GetParent():GetWidth())
	press("Shrink")
	assert(textShown("^Sources$") and textShown("^Progress$") and buttonShown("Expand"), "Shrink doesn't bring the quest back")
	press("Expand")
	questLine(7778).__scripts.OnClick(questLine(7778))
	tick(0.5)
	questLine(167).__scripts.OnClick(questLine(167))
	tick(0.5)
	assert(textShown("^Sources$") and textShown("^Progress$"), "another quest keeps the large map")
	-- work inside an instance: its line opens the instance's map, and Back returns
	paneRow("Other places to go").__scripts.OnClick(paneRow("Other places to go"))
	tick(1)
	assert(J.view.page == "instance" and J.view.instance == 6 and JournalCharDB.instanceStage ~= "model", "the dungeon's map isn't opened")
	Journal.Back()
	tick(0.5)
	assert(J.view.section == "quests" and textShown("^Sources$"), "Back doesn't return from the dungeon")
	assert(not wasSent("^QSTM") and not wasSent("^QARM"), "a flag was asked for")
	J.OpenSection("explore")
	tick(0.5)
	clickRail("world")
	SlashCmdList.JOURNALQUESTS()
	tick(0.5)
	-- a heading in the tree
	clickRail(12)
	assert(asked():match("^Z:%d+:12:E:Z$"), "clicking Elwynn didn't ask for its quests")
	assert(JournalCharDB.questTab.heading == 12, "selection not remembered")
	-- collapse a group
	clickRail("ZE")
	assert(not railRow(40) and railRow("ZE"), "collapsed group still lists its zones")
	J.Fire("SECTION_SERVER")
	tick(0.5)
	assert(not railRow(40), "a refresh opened the group the player closed")
	clickRail("ZE")
	clickRail("ZO")
	assert(railRow(3483) and railRow(3483).tofuLocked and not railRow(40), "one continent at a time, a later stage's zone with a padlock")
	clickRail("ZE")
	-- Expand all and Collapse all
	local fold = find(function (f) return f.__kind == "Button" and rawget(f, "caret") and f.Update and f:IsVisible() and (f.__text or ""):find("Expand all") end)
	fold.__scripts.OnClick(fold)
	assert(fold:GetText():find("Collapse all") and questLine(167), "Expand all")
	fold.__scripts.OnClick(fold)
	assert(fold:GetText():find("Expand all") and not questLine(167) and not questLine(7778), "Collapse all, sections included")
	fold.__scripts.OnClick(fold)
	-- the title bar's Filter
	J.SetFilterShown("quests", "later", false)
	assert(questHeader(166) == nil or not questLine(167), "Not ready yet") assert(questLine(7778), "Not ready yet hides too much")
	J.ResetFilters("quests")
	J.SetFilterShown("quests", "daily", false)
	assert(not questLine(7778) and textShown("^The Defias Brotherhood"), "Daily and weekly")
	J.ResetFilters("quests")
	J.SetFilterShown("quests", "locked", false)
	assert(not questLine(9999), "Locked by a later stage")
	J.ResetFilters("quests")
	-- search
	local box = find(isSearch)
	box:SetText("defias")
	box.__scripts.OnTextChanged(box)
	tick(1)
	assert(asked():match("^X:%d+:defias:E:Z$"), "quest search not asked: " .. asked())
	assert(textShown("^Search: defias$") and textShown("Westfall"), "search result without its heading")
	J.OpenSection("dungeons", true)
	tick(0.5)
end)

step("quests tab: views, Organize, restrictions, tags, and marks", function ()
	local function rowOf(id)
		return find(function (f) return f.__kind == "Button" and type(rawget(f, "quest")) == "table" and f.quest.id == id and f:IsVisible() end)
	end
	local function pick(id)
		if not railRow(id) then clickRail(id == 17 and "ZK" or id >= 300000 and "ZX" or "ZE") end
		clickRail(id)
	end
	local function marks(row) return #J.QuestLook.marksOf(row.quest) end
	local function status(id) return (J.QuestLook.statusOf(rowOf(id).quest, "E")) end
	local function tags(row) return table.concat(J.QuestLook.tagsOf(row.quest), "|") end
	local function who(id) return J.QuestLook.whoOf(rowOf(id).quest) end
	SlashCmdList.JOURNALQUESTS()
	tick(6)
	pick(40)
	assert(textShown("^Westfall %(10%-20, Alliance%)$"), "the title has no levels and territory")
	pick(17)
	assert(asked():match("^Z:%d+:17:E:Z$"), "the Barrens not asked for the account: " .. asked())
	assert(textShown("^The Barrens %(10%-25, Horde%)$"), "the Barrens' title")
	assert(marks(rowOf(6361)) == 2 and who(6361) == "Tauren only", "race icons: " .. marks(rowOf(6361)))
	assert(marks(rowOf(6365)) == 3 and who(6365) == "Orc or Troll only", "two races")
	assert(status(6365) == "Needs an Orc or Troll", "who a quest needs: " .. status(6365))
	assert(status(844) == "Done", "done by another character")
	assert(status(4021) == "Needs a Horde character" and tags(rowOf(4021)) == "Group", "group quest of the other faction")
	assert(status(865) == "Leaves at stage 4" and rowOf(865).icon:GetTexture():match("QuestTimedAvailable"), "a quest that leaves isn't marked")
	assert(rowOf(1718).icon:GetTexture():match("ActiveQuestIcon"), "ready to turn in")
	assert(who(1718) == "Warrior only", "class icon")
	assert(who(1505) == "Horde, Warrior only" and marks(rowOf(1505)) >= 1, "faction and class icons")
	assert(status(850) == "Missed here", "missed by this character only")
	assert(status(5892) == "Not offered today" and tags(rowOf(5892)) == "PvP|Repeatable", "rotation or PvP tag: " .. tags(rowOf(5892)))
	local open = rowOf(844)
	open.__scripts.OnClick(open)
	tick(0.5)
	assert(textShown("Done by:|r Grimtusk and 1 more") and textShown("Horde only"), "the card doesn't say who it is for and who did it")
	-- a quest an item starts: the item and what drops it, a flag on that
	local letter = rowOf(865)
	letter.__scripts.OnClick(letter)
	tick(0.5)
	assert(wasSent("^W:%d+:I:5099$") and textShown("The item that starts it") and wasSent("^NEAR:%d+:I:5099$"), "what drops the item isn't asked for")
	local drops = assert(find(function (f) return f.__kind == "Button" and type(rawget(f, "title")) == "table" and tostring(f.title.__text):find("^Drops") and f:IsVisible() end), "what drops the item isn't grouped")
	drops.__scripts.OnClick(drops)
	assert(textShown("Edwin VanCleef"), "what drops the item isn't listed")
	-- what nobody can do: under Miscellaneous, by reason, in no total
	pick(400000)
	assert(textShown("^Turned off in this version$") and textShown("^Its event is over$") and status(13381) == "Unobtainable", "the unobtainable quests")
	assert(textShown("count in no total"), "they don't say they aren't counted")
	local watts = rowOf(13381)
	watts.__scripts.OnClick(watts)
	tick(0.5)
	assert(textShown("It is turned off in this version of the game"), "why it is unobtainable")
	J.SetFilterShown("quests", "unobtainable", false)
	assert(not railRow(400000), "the filter keeps the heading")
	J.ResetFilters("quests")
	-- the Dungeon Finder's
	pick(300000)
	assert(status(24881) == "Missed" and rowOf(24881).icon:GetTexture():match("NotReady"), "an outgrown range isn't missed")
	assert(tags(rowOf(24890)) == "Dungeon Finder|Repeatable", "Dungeon Finder tags: " .. tags(rowOf(24890)))
	local again = rowOf(24890)
	again.__scripts.OnClick(again)
	tick(0.5)
	assert(textShown("^Finish another random dungeon on the same day$"), "how to get a Dungeon Finder quest")
	-- the character's own view asks again, and the other tabs' choice is the same
	J.SetMasterView("C", "quests")
	tick(0.5)
	assert(asked():match("^Z:%d+:300000:C:Z$"), "the character's view not asked: " .. asked())
	J.SetMasterView("H", "quests")
	tick(0.5)
	assert(asked():match(":H:Z$"), "the Horde's view not asked")
	J.SetMasterView("E", "quests")
	tick(0.5)
	-- by source
	JournalCharDB.questTab.order = "S"
	J.Fire("SECTION_SERVER")
	tick(0.5)
	assert(textShown("^World$") and textShown("^Dungeons$") and textShown("^Classes$") and railRow(1581) and not railRow(17), "by source: groups missing")
	assert(asked():match("^Z:%d+:300000:E:S$"), "by source not asked: " .. asked())
	assert(not textShown("^Kalimdor$"), "a closed world lists its continents")
	clickRail("SWorld")
	assert(textShown("^Kalimdor$") and not railRow(1581), "an opened world lists no continents, or two branches are open")
	clickRail("SWorld")
	assert(not textShown("^Kalimdor$") and textShown("^Dungeons$"), "a closed world still lists its continents")
	JournalCharDB.questTab.order = "Z"
	JournalCharDB.questTab.heading = 40
	J.Fire("SECTION_SERVER")
	tick(0.5)
	J.OpenSection("dungeons", true)
	tick(0.5)
end)

step("Journal.InstanceLevels for other addons", function ()
	assert(Journal.API == 4, "Journal.API not bumped")
	local called = 0
	Journal.OnInstanceLevels(function () called = called + 1 end)
	J.Fire("INSTANCES_LOADED")
	assert(called == 1, "OnInstanceLevels not called")
	local found
	J.LoadInstances(function (byId, list)
		for _, inst in ipairs(list or {}) do
			if (inst.lfgId or 0) > 0 then found = inst break end
		end
	end)
	assert(found, "no instance with a Dungeon Finder id")
	local versions = Journal.InstanceLevels(found.lfgId)
	assert(versions and versions[1] and versions[1].minLevel == J.TierLevels(found), "levels not given")
	assert(Journal.InstanceLevels(424242) == nil, "an unknown id gave levels")
end)

step("quests: Journal.OpenQuest, chain starts", function ()
	local results = {}
	assert(Journal.OpenQuest(424242, function (ok) table.insert(results, ok) end) == true, "OpenQuest didn't ask the realm")
	tick(0.5)
	assert(asked():match("^I:%d+:424242:E:Z$"), "quest lookup not asked: " .. asked())
	assert(results[1] == false, "an unlisted quest didn't answer false")
	assert(J.view.section == "dungeons", "an unlisted quest opened the Quests tab")
	-- picked on Elwynn, with a filter that hides the quest: it still opens on it
	JournalCharDB.questTab.heading = 12
	J.SetFilterShown("quests", "later", false)
	assert(Journal.OpenQuest(167, function (ok) table.insert(results, ok) end), "OpenQuest refused a listed quest")
	tick(1)
	assert(J.view.section == "quests", "OpenQuest didn't open the Quests tab")
	assert(JournalCharDB.questTab.heading == 40, "the quest's heading not picked")
	assert(results[2] == true, "OpenQuest didn't report the quest shown")
	assert(textShown("^Unavailable$"), "the quest hidden by the filter")
	assert(textShown("Part 2 of"), "step of the chain missing")
	-- Tofu: the quest's chain group was opened for it; its first quest is in the group, so the
	-- header names the chain and no "Chain starts with" line is needed.
	assert(textShown("^The Defias Brotherhood"), "chain group header missing")
	assert(wasSent("^QD:%d+:167$"), "the quest wasn't opened")
	J.ResetFilters("quests")
	J.OpenSection("dungeons", true)
	tick(0.5)
end)

step("quests: a turn-in inside a dungeon has the dungeon's picture, which opens its map on that NPC", function ()
	QAR_ROWS = { "E,0,C,234,36,1581,0,-1,-1,0,Gryan Stoutmantle,The Deadmines,The Deadmines" }
	J.Fire("CACHE_RESET")
	tick(70) -- places are kept for a minute
	J.Fire("START_OVER") -- the pane has the quest's places from before
	J.Open()
	tick(1)
	Journal.OpenQuest(167)
	tick(2)
	local picture = find(function (f) return f.__kind == "Button" and rawget(f, "npc") == "C234" and rawget(f, "inst") and f:IsVisible() end)
	assert(picture, "no dungeon picture for a turn-in in there")
	local id = picture.inst.id
	picture.__scripts.OnClick(picture)
	tick(1)
	assert(J.view.section == "dungeons" and J.view.instance == id and J.view.npc == id .. ":C234", "the picture didn't open the dungeon's map on the NPC")
	QAR_ROWS = nil
	J.Fire("CACHE_RESET")
	J.OpenSection("dungeons", true)
	tick(0.5)
end)

step("directory tab: class trainer, professions, search, map flag, Town Guide", function ()
	SlashCmdList.JOURNALDIRECTORY()
	tick(1)
	assert(J.view.section == "directory", "/directory didn't open the Directory tab")
	assert(sent[#sent]:match("^N:%d+:C:1$"), "your class trainer not asked first: " .. sent[#sent])
	assert(sent[#sent - 1]:match("^N:%d+:R$"), "your profession skills not asked: " .. sent[#sent - 1])
	assert(textShown("^Warrior trainer$"), "class trainer entry missing")
	assert(textShown("^Ander Germaine"), "nearest trainer not listed")
	assert(textShown("140 yd north%-east"), "distance and direction missing")
	assert(textShown("^Kalimdor$"), "a trainer on another continent without its continent")
	assert(textShown("showing 2 of 75"), "a cut list doesn't say so")
	assert(not textShown("^Pet trainer$"), "hunter-only entry shown to a warrior")
	local row = find(function (f) return f.__kind == "Button" and type(rawget(f, "place")) == "table" and f.place.place == 1 and f:IsVisible() end)
	row.__scripts.OnClick(row)
	tick(0.5)
	assert(sent[#sent]:match("^M:%d+:N:1:914$"), "map flag not asked: " .. sent[#sent])
	assert(chatShown("Flagged on your map"), "map flag answer not printed")
	-- professions are under a group, with your rank
	assert(not textShown("^Tailoring$"), "Profession trainers not collapsed at first")
	clickRail("professions")
	assert(railRow("p197"), "profession entries not shown")
	assert(textShown("Expert"), "your own profession rank missing")
	clickRail("p197")
	tick(0.5)
	assert(sent[#sent]:match("^N:%d+:P:197$"), "profession not asked: " .. sent[#sent])
	assert(textShown("up to Artisan"), "trainer rank missing")
	assert(JournalCharDB.directory.selected == "p197", "selection not remembered")
	-- the More group starts collapsed
	assert(not textShown("^Barber$"), "More group not collapsed")
	clickRail("more")
	assert(textShown("^Barber$"), "More group didn't open")
	-- search
	local box = find(isSearch)
	box:SetText("aldwin")
	tick(1)
	assert(sent[#sent]:match("^N:%d+:S:aldwin$"), "search not asked: " .. sent[#sent])
	assert(textShown("^Search: aldwin$") and textShown("^Aldwin Laughlin"), "search result missing")
	-- picking a category while searching clears the box and asks once
	local before = counts.N
	clickRail("c7")
	tick(1)
	assert(box:GetText() == "", "picking a category didn't clear the search")
	assert(counts.N == before + 1, "a category picked while searching was asked " .. (counts.N - before) .. " times")
	assert(sent[#sent]:match("^N:%d+:C:7$"), "bank not asked: " .. sent[#sent])
	-- a long search with a non-ASCII letter on the cut is cut before that letter
	box:SetText(string.rep("a", 63) .. "\195\164")
	tick(1)
	assert(sent[#sent]:match("^N:%d+:S:" .. string.rep("a", 63) .. "$"), "search cut inside a character: " .. sent[#sent])
	box:SetText("")
	tick(1)
	-- the Town Guide spell: the server says OPEN, which toggles the tab
	reply("OPEN:7:directory")
	tick(0.2)
	assert(sent[#sent] == "OPENED:7", "OPEN not answered: " .. sent[#sent])
	assert(not JournalFrame:IsShown(), "OPEN didn't close the tab that was shown")
	reply("OPEN:8:directory")
	tick(0.5)
	assert(JournalFrame:IsShown() and J.view.section == "directory", "OPEN didn't open the tab")
	-- .find <words>
	J.OpenSection("dungeons", true)
	tick(0.5)
	before = counts.N
	reply("OPEN:9:directory:aldwin laughlin")
	tick(1)
	assert(J.view.section == "directory", ".find didn't open the tab")
	assert(sent[#sent]:match("^N:%d+:S:aldwin laughlin$"), ".find words not searched: " .. sent[#sent])
	assert(box:GetText() == "aldwin laughlin", ".find words not in the search box")
	-- the skills and the search; not the remembered category first
	assert(counts.N == before + 2, ".find opening the tab asked " .. (counts.N - before) .. " times")
	box:SetText("")
	J.OpenSection("dungeons", true)
	tick(0.5)
end)

step("directory turned off by the server: tab hidden, no way in, back when it is on", function ()
	local function listed()
		for _, top in ipairs(J.TopTabs()) do
			if top.key == "info" then for _, key in ipairs(top.subs) do if key == "directory" then return true end end end
		end
		return false
	end
	assert(listed(), "Directory missing while it is on")
	J.OpenSection("directory")
	tick(0.5)
	local flags = J.flags
	J.flags = flags - J.HELLO_DIRECTORY
	J.Fire("READY")
	tick(0.5)
	assert(not listed(), "Directory still listed while it is off")
	assert(J.view.section == "server", "the hidden Directory didn't give way to the first page of its tab: " .. tostring(J.view.section))
	assert(not textShown("^Directory$"), "Directory tab still drawn")
	assert(J.OpenSection("directory") == false, "the hidden Directory opened")
	SlashCmdList.JOURNALDIRECTORY()
	tick(0.5)
	assert(J.view.section == "server", "/directory opened the hidden Directory")
	J.flags = flags
	J.Fire("READY")
	tick(0.5)
	local top = J.TopTabs()
	assert(listed() and top[#top].subs[#top[#top].subs] == "directory", "Directory not back in its place")
	J.OpenSection("dungeons", true)
	tick(0.5)
end)

step("character services: Unstuck is gray only on cooldown or while it is off", function ()
	local function unstuck() return find(function (f) return f.__kind == "Button" and f:IsVisible() and tostring(f:GetText()):match("^Unstuck") end) end
	local function open(rows)
		servicesState = rows
		J.OpenSection("dungeons", true)
		tick(0.5)
		J.OpenSection("services")
		tick(1.5)
		assert(unstuck(), "no Unstuck button")
	end
	open({ "account,TEST", "unstuck,1", "unstuckLeft,0", "unstuckPct,10", "unstuckTo,Goldshire", "unstuckNo,-" })
	assert(unstuck():IsEnabled(), "Unstuck gray while ready")
	open({ "account,TEST", "unstuck,1", "unstuckLeft,0", "unstuckPct,10", "unstuckTo,Goldshire", "unstuckNo,You cannot use Unstuck on a flight path." })
	assert(unstuck():IsEnabled(), "Unstuck gray while refused")
	open({ "account,TEST", "unstuck,1", "unstuckLeft,3000", "unstuckPct,10", "unstuckTo,Goldshire", "unstuckNo,-" })
	assert(not unstuck():IsEnabled(), "Unstuck lit on cooldown")
	assert(unstuck():GetText():match("^Unstuck: %d+m"), "no countdown: " .. unstuck():GetText())
	open({ "account,TEST", "unstuck,0" })
	assert(not unstuck():IsEnabled(), "Unstuck lit while it is off")
	-- the experience rate card: Reset and Pause, and why each is off
	local function xpCard(rate, no, paused, pauseNo)
		open({ "account,TEST", "unstuck,1", "unstuckLeft,0", "unstuckNo,-", "xp," .. rate, "xpMax,20", "xpNo," .. no, "xpPaused," .. paused, "xpPauseNo," .. pauseNo, "xpPauseCost,0" })
		local reset, pause = buttonShown("Reset"), buttonShown(paused == 1 and "Resume" or "Pause")
		assert(reset and pause, "Reset or Pause missing")
		return reset, pause
	end
	local function hover(b) tipLines = {} GameTooltip.__text = "" b.__scripts.OnEnter(b) return table.concat(tipLines, " / ") end
	local reset, pause = xpCard(5, "-", 0, "-")
	assert(reset:IsEnabled() and pause:IsEnabled(), "the rate card is gray on a free character")
	pause.__scripts.OnClick(pause)
	assert(popup and popup.which == "JOURNAL_CONFIRM", "Pause doesn't ask first")
	popup.data.run()
	tick(0.5)
	assert(find(function (f) return f == pause end) and (function () for _, m in ipairs(sent) do if m:find("^SVCX:%d+:xppause:1") then return true end end end)(), "Pause not sent")
	reset, pause = xpCard(5, "Your experience is paused.", 1, "-")
	assert(not reset:IsEnabled() and pause:IsEnabled(), "a paused character can't resume, or can reset")
	assert(hover(reset):find("paused"), "Reset doesn't say why it is off")
	reset, pause = xpCard(5, "-", 0, "Challenge characters cannot pause experience.")
	assert(reset:IsEnabled() and not pause:IsEnabled(), "Wayfarer and the like must lock Pause only")
	assert(hover(pause):find("cannot pause"), "Pause doesn't say why it is off")
	reset, pause = xpCard(1, "Turned off by The Long Road challenge.", 0, "Challenge characters cannot pause experience.")
	assert(not reset:IsEnabled() and not pause:IsEnabled(), "The Long Road must lock both")
	open({ "account,TEST", "unstuck,1", "unstuckNo,-", "xp,-1", "xpMax,20" })
	assert(hover(buttonShown("Pause")):find("Not offered"), "Pause doesn't say it is not offered")
	servicesState = nil
	J.OpenSection("dungeons", true)
	tick(0.5)
end)

step("character services: the settings card", function ()
	local function open(rows) servicesState = rows J.OpenSection("dungeons", true) tick(0.5) J.OpenSection("services") tick(1.5) end
	local function lastSent(p) for i = #sent, 1, -1 do if sent[i]:find(p) then return true end end end
	local function boxes(text) local out = {} for _, f in ipairs(allFrames) do if f.__kind == "CheckButton" and f:IsVisible() and type(rawget(f, "label")) == "table" and f.label.__text == text then table.insert(out, f) end end return out end
	local function hover(b) tipLines = {} GameTooltip.__text = "" b.__scripts.OnEnter(b) return table.concat(tipLines, " / ") end
	open({ "account,T", "unstuck,1", "unstuckLeft,0", "unstuckNo,-", "aoe,1", "realm,0", "xp,5", "xpMax,20", "xpNo,-", "xpPaused,0", "xpPauseNo,-", "xpPauseCost,0",
		"trackHerbs,1", "trackHerbsNo,-", "trackOre,1", "trackOreNo,You need Mining.", "trackFish,0", "trackFishNo,-", "glowHerbs,1", "glowHerbsNo,-", "glowOre,1", "glowOreNo,-", "glowQuest,1", "glowQuestNo,-" })
	assert(textShown("Character Commands") and textShown("Character Settings"), "titles")
	assert(textShown("1 of 2 On"), "count") assert(textShown("All On"), "all on")
	assert(buttonShown("Turn Off") and buttonShown("Turn On") and buttonShown("All On") and buttonShown("All Off"), "buttons")
	local h, o, f, q = boxes("Herbs"), boxes("Ore"), boxes("Fish"), boxes("Quest")
	assert(#h == 2 and #o == 2 and #f == 1 and #q == 1, "boxes " .. #h .. #o .. #f .. #q)
	assert(h[1]:GetChecked() and not o[1]:GetChecked() and not o[1]:IsEnabled() and o[2]:GetChecked() and not f[1]:GetChecked() and f[1]:IsEnabled(), "states")
	assert(hover(o[1]):find("You need Mining"), "why")
	f[1]:SetChecked(true) f[1].__scripts.OnClick(f[1]) tick(0.5) assert(lastSent("^SVCX:%d+:track:fish:1"), "fish")
	q[1]:SetChecked(false) q[1].__scripts.OnClick(q[1]) tick(0.5) assert(lastSent("^SVCX:%d+:glow:quest:0"), "quest")
	local b = buttonShown("All On") b.__scripts.OnClick(b) tick(0.5) assert(lastSent("^SVCX:%d+:track:all:1"), "all")
	b = buttonShown("All Off") b.__scripts.OnClick(b) tick(0.5) assert(lastSent("^SVCX:%d+:glow:all:0"), "all off")
	open({ "account,T", "unstuck,1", "unstuckNo,-", "xp,5", "xpMax,20" })
	assert(not boxes("Herbs")[1]:IsEnabled() and textShown("Not available"), "old server")
	servicesState = nil J.OpenSection("dungeons", true) tick(0.5)
end)

step("wiki: categories, a page's markup, links, search, and a reload", function ()
	local function button(text) return find(function (f) return f.__kind == "Button" and f:IsVisible() and (type(rawget(f, "label")) == "table" and f.label.__text == text or type(rawget(f, "text")) == "table" and f.text.__text == text) end) end
	local function click(text) local b = assert(button(text), "no button " .. text) b.__scripts.OnClick(b) tick(1) end
	J.OpenSection("server", true)
	tick(1)
	assert(button("Collections") and button("Leveling") and textShown("All of it.", true), "the first category isn't shown")
	assert(button("Codes") and not button("Challenge Rewards"), "only the picked category is open")
	click("Codes")
	click("Landro's Gift Box")
	assert(textShown("A tavern tale about boxes.", true) and textShown("Collections  >  Codes", true), "the page and its place")
	assert(textShown("Plain words with |cff69ccf0/journal|r and |cffffd200Challenge Rewards|r.", true), "inline markup")
	assert(textShown("^Chances$") and textShown("^Riding Turtle$") and textShown("^3.5%%$"), "the heading and the table")
	assert(textShown("Deeper |cffffd200pet box|r", true), "the deeper bullet")
	assert(button("|cffffd200>|r  Pet Box") and not button("|cffffd200>|r  No Such Page"), "See Also")
	click("|cffffd200>|r  Challenge Rewards")
	assert(textShown("^Leveling$"), "a link to another category")
	local box = find(isSearch)
	box:SetText("box")
	tick(1)
	assert(button("Pet Box") and button("Landro's Gift Box") and not button("Leveling"), "the search results")
	click("Pet Box")
	box:SetText("zzz")
	tick(1)
	assert(textShown("Nothing found.", true), "an empty search")
	box:SetText("")
	tick(1)
	assert(button("Leveling"), "the categories after a search")
	-- Opened again: the same generation keeps the tree and the texts; a new one asks again and stays on the page.
	local pages = counts.SRVP
	J.OpenSection("patches", true)
	J.OpenSection("server", true)
	tick(1)
	assert(button("Pet Box") and counts.SRVP == pages, "the tree wasn't kept")
	wikiGeneration = 2
	J.OpenSection("patches", true)
	J.OpenSection("server", true)
	tick(1)
	assert(button("Pet Box") and counts.SRVP == pages + 1, "a reload wasn't noticed")
end)

step("a new progression stage: the pop-up, its Wiki page, and what tooltips say", function ()
	assert(J.raidStage == 13, "the stage wasn't asked for")
	wikiTexts[7] = "Kel'Thuzad is defeated.%0A%0A**What changes**%0A- Hunters shoot faster"
	local lines, item, spell = {}, nil, nil
	local tip = { HookScript = function (self, event, fn) self[event] = fn end, AddLine = function (_, text) table.insert(lines, text) end, Show = function () end, NumLines = function () return 2 end, GetName = function () return "StageTip" end,
		GetItem = function () return "x", item end, GetSpell = function () return "x", nil, spell end }
	local fighting, inCombat, realTip = true, InCombatLockdown, GameTooltip
	GameTooltip, ITEM_SPELL_TRIGGER_ONEQUIP = tip, "Equip:"
	StageTipTextLeft2 = { GetText = function () return "Equip: Increases ranged attack speed by 15%." end }
	GetItemFamily = function (link) return link == "quiver" and 1 or link == "pouch" and 2 or link == "arrow" and 1 or 0 end
	InCombatLockdown = function () return fighting end
	-- A fresh copy of the file, on that tooltip.
	local on = J.On
	J.On = function () end
	assert(loadfile(dir .. "/TofuStage.lua"))("Journal", {})
	J.On, GameTooltip = on, realTip
	local function says(link, id)
		local info = GetItemInfo
		GetItemInfo = function (name) return name, name, 1, 1, 1, "", "", 1, name == "arrow" and "INVTYPE_AMMO" or "INVTYPE_BAG" end
		lines, item, spell = {}, link, id
		if link then tip:OnTooltipSetItem() else tip:OnTooltipSetSpell() end
		GetItemInfo = info
		return table.concat(lines, "\n")
	end
	assert(says("quiver"):find("Until patch 3.1:", 1, true) and says("quiver"):find("a bow or crossbow", 1, true) and says("pouch"):find("a gun", 1, true) and says("arrow") == "" and says("bag") == "", says("quiver"))
	assert(says(nil, 75):find("not yet yours", 1, true) and says(nil, 76) == "")
	raidStage = 14
	reply("STAGE:0:14")
	tick(1)
	assert(J.raidStage == 14 and not (JournalStageFrame and JournalStageFrame:IsShown()), "the pop-up opened in combat")
	assert(says("quiver"):find("no longer gives haste", 1, true) and says(nil, 75) == "")
	fighting = false
	fire("PLAYER_REGEN_ENABLED")
	tick(1)
	assert(JournalStageFrame and JournalStageFrame:IsShown() and textShown("Congratulations!", true) and textShown("Progression stage 14 of 18", true) and textShown("Kel'Thuzad is defeated.", true) and textShown("Hunters shoot faster", true), "the pop-up")
	local see = find(function (f) return f.__kind == "Button" and f.__text == "See in the Wiki" end)
	J.OpenSection("patches", true)
	see.__scripts.OnClick(see)
	tick(1)
	assert(not JournalStageFrame:IsShown() and J.view.section == "server" and textShown("^Stage 14: Ulduar$"), "See in the Wiki")
	InCombatLockdown, GetItemFamily = inCombat, nil
end)

step("patch notes: the tab, and the pop-up once per client", function ()
	assert(sent[1]:match("^HELLO") and counts.PNTN == 1, "the pop-up wasn't asked for once at login: " .. tostring(counts.PNTN))
	assert(not JournalPatchNotesFrame, "a pop-up with nothing new")
	J.OpenSection("patches", true)
	tick(1)
	assert(textShown("^Bags$") and textShown("^3.3.5 %- 1.1.x  %-  Before patch notes$"), "the patch list")
	assert(textShown("|cff40ff40Added:|r bags, bigger", true) and textShown("|cffff6060Removed:|r rats", true), "the newest patch's notes")
	local asks = counts.PNTP
	local row = find(function (f) return f.__kind == "Button" and rawget(f, "version") and f.version.__text == "3.3.5 - 1.2.0  -  12/24/26" and f:IsVisible() end)
	row.__scripts.OnClick(row)
	tick(1)
	assert(counts.PNTP == asks + 1 and sent[#sent]:match("^PNTP:%d+:2$"), "the picked patch wasn't asked for")
	-- The file was reloaded in between: the list is asked for again.
	local lists = counts.PNTL
	patchGeneration = 2
	row = find(function (f) return f.__kind == "Button" and rawget(f, "version") and f.version.__text:match("1.1.x") and f:IsVisible() end)
	row.__scripts.OnClick(row)
	tick(1)
	assert(counts.PNTL == lists + 1, "a reload wasn't noticed")
	-- The pop-up: a fresh copy of the file, as at the next login, with a launcher id and in combat.
	TOFU_CLIENT_ID = "0123456789abcdef0123"
	patchNews = { "P,1,3.3.5 - 1.2.1,12/25/26,Bags", "B,1,Added%3A bags", "P,2,3.3.5 - 1.2.0,12/24/26,Patch Notes", "B,2,Added%3A this window" }
	local fighting, was = true, InCombatLockdown
	function InCombatLockdown() return fighting end
	local register = Journal.TofuTab
	Journal.TofuTab = function () end
	assert(loadfile(dir .. "/TofuPatches.lua"))("Journal", {})
	Journal.TofuTab = register
	J.Fire("READY")
	tick(3)
	assert(sent[#sent]:match("^PNTN:%d+:0123456789abcdef0123$"), "the launcher's id wasn't sent: " .. sent[#sent])
	assert(not JournalPatchNotesFrame, "the pop-up opened in combat")
	fighting = false
	fire("PLAYER_REGEN_ENABLED")
	tick(1)
	assert(JournalPatchNotesFrame and JournalPatchNotesFrame:IsShown() and textShown("|cff40ff40Added:|r this window", true), "the pop-up with both patches")
	assert(sent[#sent]:match("^PNTS:%d+:1:0123456789abcdef0123$"), "the client's newest patch wasn't kept: " .. sent[#sent])
	local all = find(function (f) return f.__kind == "Button" and f.__text == "All Patch Notes" end)
	all.__scripts.OnClick(all)
	tick(1)
	assert(not JournalPatchNotesFrame:IsShown() and J.view.section == "patches", "All Patch Notes")
	InCombatLockdown, TOFU_CLIENT_ID, patchNews = was, nil, {}
end)

-- Tofu: World's Exploration map: the cells, the hover card, a zone's page with its lore, and the banner that opens it.
local function explore() return JournalFrame and J.content and find(function (f) return rawget(f, "Explore") end).Explore end
step("exploration: the world, a zone, lore, the discovery banner", function ()
	JournalCharDB.tofuExplore = nil
	SlashCmdList.JOURNALLORE()
	tick(2)
	assert(J.view.section == "explore", "/lore didn't open Exploration")
	local x = explore()
	assert(railRow("world").category.total > 100 and railRow("ek") and railRow("kal"), "the sidebar")
	-- the lookup finds each zone at the spot its name goes to, and nothing at sea
	for id, z in pairs(J.WORLD_ZONES) do
		if z.cell then
			local c = x.maps[z.continent].continent
			assert(J.WorldCell(c.look, z.at[1], z.at[2]) == id, z.name .. " isn't where its name is")
		end
		for place, q in pairs(z.places) do assert(q[1] > -400 and q[2] > -400 and q[3] > 0 and q[6] <= 1 and q[8] <= 1, z.name .. "'s place " .. place) end
	end
	assert(J.WorldCell(x.maps.ek.continent.look, 5, 5) == nil, "land at sea")
	-- hover: the card tells the state and the tabs' numbers; a closed land says so; a click opens the zone
	local at = J.WORLD_ZONES[12].at
	x.maps.ek.over(at[1], at[2])
	assert(x.card():IsShown() and textShown("^In progress$") and textShown("^Level 1%-10, Alliance$") and textShown("^2 / 3$") and textShown("^Critters$") and textShown("find them all"), "Elwynn's card")
	assert(x.maps.ek.glow:IsShown(), "the cell under the mouse isn't lit")
	local gil
	for _, n in ipairs(x.maps.ek.continent.closed) do if n.name == "Gilneas" then gil = n end end
	x.maps.ek.over(gil.at[1], gil.at[2])
	assert(textShown("^Gilneas$") and textShown("^Inaccessible$"), "Gilneas' card")
	x.maps.ek.over(nil)
	assert(not x.card():IsShown(), "the card stayed")
	J.SetFilterShown("explore", "closed", false)
	x.maps.ek.over(gil.at[1], gil.at[2])
	assert(not x.card():IsShown(), "Inaccessible unticked still shows Gilneas")
	J.ResetFilters("explore")
	clickRail("ek")
	assert(x.maps.ek:IsVisible() and not x.maps.kal:IsVisible() and buttonShown("Back to Azeroth"), "a continent alone")
	x.maps.ek.click(at[1], at[2])
	tick(1)
	assert(x.state.page == 12 and textShown("^Goldshire$") and textShown("^Places$") and textShown("^People$"), "Elwynn's page")
	assert(textShown("^Green hills, old forest%.$"), "the zone's overview isn't shown")
	assert(textShown("^2 / 3$"), "the places found")
	local shownPins = #findAll(function (f) return rawget(f, "pin") and f:IsVisible() end)
	assert(shownPins == 3, shownPins .. " pins")
	J.SetFilterShown("explore", "inns", false)
	assert(#findAll(function (f) return rawget(f, "pin") and f:IsVisible() end) == 2, "Inns unticked")
	J.ResetFilters("explore")
	-- the buttons on the map are the Filter menu's choices
	local quests = find(function (f) return rawget(f, "pinKind") == "Q" and f:IsVisible() end)
	quests.__scripts.OnClick(quests)
	assert(not J.FilterShown("explore", "givers") and #findAll(function (f) return type(rawget(f, "pin")) == "table" and f.pin.kind == "Q" and f:IsVisible() end) == 0, "the quest button didn't hide the quest givers")
	quests.__scripts.OnClick(quests)
	assert(J.FilterShown("explore", "givers") and #findAll(function (f) return rawget(f, "pin") and f:IsVisible() end) == 3, "the quest button didn't bring them back")
	-- an unfound place says how it is found and never asks for its text
	local function pickPlace(area) local b = find(function (f) return type(rawget(f, "line")) == "table" and f.line.area == area and f:IsVisible() end) b.__scripts.OnClick(b) tick(0.5) end
	local before = counts.V or 0
	pickPlace(57)
	assert((counts.V or 0) == before and textShown("Explore Fargodeep Mine to read about it"), "an unfound place's hint")
	pickPlace(87)
	assert(textShown("^The town at the crossroads, with an inn%.\n\nLion's Pride1066 1066%.$"), "pieces not joined and unescaped, or read as numbers")
	assert(JournalCharDB.loreRead[12001], "reading it didn't mark it read")
	pickPlace(60)
	assert(textShown("^Nothing is written about this place%.$"), "a place without an entry")
	-- the rows open the other tabs on the zone
	local function row(text) return find(function (f) return type(rawget(f, "line")) == "table" and f.line.click and f.line.name == text and f:IsVisible() end) end
	row("Critters").__scripts.OnClick(row("Critters"))
	tick(1)
	assert(J.view.section == "critters" and textShown("^Rabbit$"), "Critters didn't open on Elwynn")
	J.OpenSection("explore", true)
	tick(1)
	row("Books read").__scripts.OnClick(row("Books read"))
	tick(1)
	assert(J.view.section == "library" and textShown("^Elwynn Forest$"), "the Library didn't open on Elwynn's shelf")
	-- a discovery while playing: the banner, which opens the entry
	J.OpenSection("dungeons", true)
	tick(0.5)
	reply("LN:0:12010:12:2:Marshal Dughan")
	tick(0.2)
	assert(JournalLoreBanner:IsShown() and textShown("^Marshal Dughan$"), "discovery banner not shown")
	assert(rawget(JournalLoreBanner, "__backdrop"), "banner lost the stock dialog box")
	JournalLoreBanner.__scripts.OnClick(JournalLoreBanner, "LeftButton")
	tick(1)
	assert(J.view.section == "explore" and x.state.page == 12 and x.title.__text == "Marshal Dughan", "the banner didn't open its entry")
	assert((counts.V or 0) > before, "the banner's entry wasn't asked for")
	-- banners queue, and go away by themselves
	reply("LN:0:12011:12:2:Hogger")
	reply("LN:0:14000:14:0:Durotar")
	tick(0.2)
	assert(textShown("^Hogger$"), "first queued banner not shown")
	tick(6)
	assert(JournalLoreBanner.title.__text == "Durotar" and JournalLoreBanner:IsShown(), "second queued banner not shown")
	tick(6)
	assert(not JournalLoreBanner:IsShown(), "banner didn't go away")
	SlashCmdList.JOURNALLORE("banner")
	reply("LN:0:12002:12:1:Fargodeep Mine")
	tick(0.2)
	assert(not JournalLoreBanner:IsShown(), "/lore banner didn't turn it off")
	SlashCmdList.JOURNALLORE("banner")
	-- every zone's page draws
	for id in pairs(J.WORLD_ZONES) do x.open(id) end
	tick(3)
	x.open("world")
	J.OpenSection("dungeons", true)
	tick(0.5)
end)

step("library: the Archive, reading, the banner", function ()
	JournalCharDB.tofuLibrary = nil
	SlashCmdList.JOURNALLORE("library")
	tick(1)
	assert(J.view.section == "library", "/lore library didn't open the Library")
	local function thing(id) return find(function (f) local e = rawget(f, "entry") return type(e) == "table" and type(e.book) == "table" and e.book.id == id and f:IsVisible() end) end
	local function pick(id) local b = assert(thing(id), "not there: " .. id) b.__scripts.OnClick(b) tick(0.5) end
	assert(not railRow("all") and not railRow("letters") and railRow("E").category.total == 4 and railRow("E").category.done == 1, "a book in two zones counts once for its continent")
	clickRail(12)
	assert(thing(1001) and thing(1001).title:IsShown() and thing(3003) and not thing(3003).text:IsShown() and not thing(7007), "a read book has its title, an unread one is dark")
	thing(3003).__scripts.OnEnter(thing(3003))
	-- an unread one shows where it is and never opens
	local pages = counts.P or 0
	pick(3003)
	assert((counts.P or 0) == pages and textShown("^Not read yet%.$") and textShown("^Location$") and textShown("^Stormwind City$"), "an unread book's panel")
	local read = buttonShown("Read")
	assert(not read.__enabled or read.why:IsShown(), "an unread book can be opened")
	pick(1001)
	assert(textShown("^Read by Tester on ") and not buttonShown("Read").why:IsShown(), "a read book's panel")
	buttonShown("Read").__scripts.OnClick(buttonShown("Read"))
	tick(0.5)
	assert(textShown("Page 1|r\n\nLong ago, the night elves%.\n\nHello Tester%.\n\n|cff%x+Page 2|r\n\nIt fell in 10000%.$"), "pages not joined in order, placeholders not filled in, or read as numbers")
	assert(JournalCharDB.loreRead.b1001, "reading a book didn't mark it read")
	buttonShown("Back to the shelf").__scripts.OnClick()
	assert(not buttonShown("Back to the shelf") and thing(1001), "back to the shelf")
	-- the filter and the search
	J.SetFilterShown("library", "read", false)
	assert(not thing(1001) and thing(3003), "Read unticked")
	J.ResetFilters("library")
	local box = find(isSearch)
	box:SetText("ledger")
	tick(0.5)
	assert(thing(5005) and not thing(1001), "the search")
	box:SetText("")
	tick(0.5)
	-- a book read while playing: its banner opens it, on the view it is on
	J.OpenSection("dungeons", true)
	tick(0.5)
	reply("BN:0:2002:A Letter")
	tick(0.2)
	assert(textShown("^Added to your library$") and textShown("^A Letter$"), "book banner not shown")
	JournalLoreBanner.__scripts.OnClick(JournalLoreBanner, "LeftButton")
	tick(1)
	assert(J.view.section == "library" and buttonShown("Back to the shelf") and railRow("anywhere"), "the banner's paper not opened in the Loose Leaf")
	J.StartOver()
	J.OpenSection("dungeons", true)
	tick(0.5)
end)

step("another addon's tab", function ()
	local built, shownCount = 0, 0
	Journal.RegisterTab({ key = "beasts", name = "Beasts", order = 60,
		build = function (panel) built = built + 1; panel.label = panel:CreateFontString(); panel.label:SetText("Field Guide here") end,
		onShow = function () shownCount = shownCount + 1 end })
	assert(Journal.OpenTab("beasts"), "OpenTab failed")
	tick(0.5)
	assert(built == 1 and shownCount == 1, "build/onShow not called once")
	J.OpenSection("beasts", true)
	assert(shownCount == 2, "clicking the shown tab again didn't run its onShow")
	assert(textShown("Field Guide here"), "registered panel not shown")
	assert(JournalFrame.title:GetText() == "Server", "window title not the top tab's") -- Tofu: the title is the top tab's name (an unmapped tab sits under Server)
	assert(Journal.SetTopProgress("info", "Horde 50% · Alliance 0%", false), "SetTopProgress refused")
	assert(JournalFrame.title:GetText() == "Server (Horde 50% · Alliance 0%)", "top progress not in the title")
	Journal.SetTopProgress("info", nil, false)
	assert(Journal.SetTabProgress("beasts", 3, 4, "Counts beasts."), "SetTabProgress refused")
	assert(subLabel("Beasts") == "Beasts (3/4, 75%)", "the shown sub-tab doesn't show done/total and the percentage")
	-- counts by faction, and the green of a finished tab: its name, and its own art with a glow over the slices that show
	local tab = find(function (x) return x.__kind == "Button" and x.__parent == Journal.subBar and x:IsVisible() and (x.__text or ""):find("^Beasts") end)
	local tints, name = {}, tab:GetName()
	for _, slice in ipairs({ "Left", "Middle", "Right", "LeftDisabled", "MiddleDisabled", "RightDisabled" }) do
		local art = tab:CreateTexture()
		art.SetVertexColor = function (_, red) tints[slice] = red end
		_G[name .. slice] = art
		J.SetShown(art, slice:find("Disabled") ~= nil) -- the shown sub-tab's
	end
	local function glows(slice) return tab.glow and tab.glow[slice] and tab.glow[slice]:IsShown() and true or false end
	local sides = { H = { done = 4, total = 4 }, A = { done = 1, total = 4 } }
	Journal.ReportProgress("beasts", "E", 4, 4, "Counts beasts.", sides)
	assert(tab.__text == "Beasts (|cffff5a4a4/4, 100%|r | |cff6aa8ff1/4, 25%|r)" and not tints.Left and not glows("MiddleDisabled"), "one faction done isn't green: " .. tab.__text)
	Journal.ReportProgress("beasts", "H", 4, 4, "Counts beasts.")
	assert(tab.__text == "|cff40ff40Beasts|r (|cffff5a4a4/4, 100%|r)", "a finished faction view: " .. tab.__text)
	sides.A.done = 4
	Journal.ReportProgress("beasts", "E", 4, 4, "Counts beasts.", sides)
	assert(tab.__text:find("^|cff40ff40Beasts|r") and tints.Left < 1 and tints.MiddleDisabled < 1 and glows("MiddleDisabled") and not glows("Middle"), "both factions done is green")
	Journal.ReportProgress("beasts", "C", 1, 4, "Counts beasts.", sides)
	assert(tab.__text == "Beasts (|cffffffff1/4, 25%|r)" and tints.Left == 1 and not glows("MiddleDisabled"), "the character view is white: " .. tab.__text)
	for slice in pairs(tints) do _G[name .. slice] = nil end
	Journal.SetTabProgress("beasts", nil)
	J.OpenSection("dungeons", true)
	tick(0.5)
	assert(not textShown("Field Guide here"), "registered panel still shown")
	assert(J.view.page == "home", "Dungeons tab didn't go home")
end)

-- Tofu: PvP, a step for each page, so that one failure doesn't hide the others.
local function pvpDrawn(page) assert(not textShown("couldn't be"), page .. ": " .. tostring((textShown("couldn't be") or {}).__text)) end
local function pvpOpen(key, view)
	J.SetMasterView(view)
	J.OpenSection(key, true)
	tick(2)
	pvpDrawn(key .. " on " .. view)
	-- the page's texts over its cards and pictures: their frame is the one attached last
	local content = find(function (f) return type(rawget(f, "pg")) == "table" and rawget(f.pg, "content") and f.pg.content:IsVisible() end).pg.content
	for _, f in ipairs(allFrames) do assert(rawget(f, "__parent") ~= content.__parent or f.__kind == "Texture" or f.__kind == "FontString" or f.__attached <= content.__attached, key .. ": a card lies over the text") end
	assert(not textShown("^Loading"), key .. " still loading")
end
local function askedSince(from, pattern)
	local count = 0
	for i = from + 1, #sent do if sent[i]:find(pattern) then count = count + 1 end end
	return count
end
-- A text on screen with its icons and color codes left out, as "60% (12 / 20)".
local function plainShown(text)
	return find(function (f)
		if f.__kind ~= "FontString" and f.__kind ~= "Button" then return false end
		local t = tostring(f.__text or ""):gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
		return t:find(text, 1, true) and f:IsVisible()
	end)
end

step("PvP without its figures: what the server refuses is said, and the rest is there", function ()
	date = date or os.date
	refused.PVPG = true
	J.SetMasterView("E")
	J.OpenSection("pvpbg", true)
	tick(2)
	local said, card = textShown("^The results couldn't be loaded%.") ~= nil, textShown("^Warsong Gulch$") ~= nil
	J.OpenSection("pvparena", true)
	tick(2)
	local dashes = #findAll(function (f) return f:IsVisible() and tostring(f.__text or ""):find("|t |c%x+%-|r$") end)
	refused.PVPG = nil -- before anything here can fail
	J.Pvp.Stale()
	assert(said and card, "Battlegrounds without its results")
	pvpDrawn("Arena without figures")
	assert(plainShown("Tofu Tactics") and dashes == 9, "a dash for each of Arena's nine figures: " .. dashes)
end)

step("PvP at level 19: Random Battleground says why it is off", function ()
	local level, savedCount, savedInfo = UnitLevel, GetNumBattlegroundTypes, GetBattlegroundInfo
	UnitLevel = function () return 19 end
	GetNumBattlegroundTypes = function () return 1 end
	GetBattlegroundInfo = function () return "Random Battleground", true, false, true, 32 end
	J.Pvp.Stale()
	J.OpenSection("pvpbg", true)
	tick(2)
	local said = textShown("Opens at level 80 %(you are 19%)%.") ~= nil
	UnitLevel, GetNumBattlegroundTypes, GetBattlegroundInfo = level, savedCount, savedInfo -- before anything here can fail
	J.Pvp.Stale()
	assert(said, "no level line on the Random Battleground card")
end)

step("PvP: the title, the sub-tab labels, and Sync in each view", function ()
	date = date or os.date -- the game has date(); this stand-in doesn't
	assert(J.Pvp.Own() == "A", "the test player isn't Alliance")
	J.SetMasterView("E")
	assert(J.OpenTop("pvp"), "PvP top tab didn't open")
	J.Pvp.RefreshCompletion()
	pvpOpen("pvp", "E")
	local title = JournalFrame.title:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	assert(title:find("^PvP %(%d+%.%d%% | %d+%.%d%%%)$"), "the title: " .. title)
	assert(subLabel("Honor Rank") == "Honor Rank (6/14, 42% | 0/14, 0%)" and subLabel("Battlegrounds") == "Battlegrounds (2% | 0%)", "the labels on Account: " .. subLabel("Honor Rank") .. ", " .. subLabel("Battlegrounds"))
	J.SetMasterView("H")
	tick(1)
	assert(subLabel("Honor Rank") == "Honor Rank (6/14, 42%)" and subLabel("Battlegrounds") == "Battlegrounds (2%)", "the labels on Horde: " .. subLabel("Honor Rank") .. ", " .. subLabel("Battlegrounds"))
	J.SetMasterView("A")
	tick(1)
	assert(subLabel("Honor Rank") == "Honor Rank (0/14, 0%)", "the label on Alliance: " .. subLabel("Honor Rank"))
	-- every page has its Sync row, which works on the character's own faction alone
	for _, key in ipairs({ "pvp", "pvpbg", "pvparena", "pvpworld", "pvpbounty", "pvpcombat", "pvpbosses" }) do
		pvpOpen(key, "A")
		assert(buttonShown("Sync now") and buttonShown("Sync now"):IsEnabled(), key .. " has no Sync now")
		pvpOpen(key, "H")
		assert(not buttonShown("Sync now"):IsEnabled(), key .. " syncs on the other faction's view")
	end
	local synced
	J.Pvp.SyncTab("bg", function (granted, held) synced = granted == 1 and held == 2 end)
	tick(1)
	assert(synced, "PVPY answer not read")
	-- Rank Sync, and the Auto-sync setting both ways.
	for _, want in ipairs({ { true, nil, 2, true, 1 }, { false, false, 0, false, 0 }, { false, true, 0, true, 0 } }) do
		local got
		J.Pvp.SyncRank(want[1], want[2], function (granted, held, on, achievements) got = granted == want[3] and held == 6 and on == want[4] and achievements == want[5] end)
		tick(1)
		assert(got, "PVPS answer not read")
	end
end)

step("PvP Honor Rank: each faction's rank, the characters, and the notice", function ()
	date = date or os.date
	pvpOpen("pvp", "E")
	assert(plainShown("Rank 6: Stone Guard") and plainShown("No Rank Yet") and plainShown("2,890 / 3,500"), "the factions' ranks on Account")
	assert(textShown("^Rank Ladder$") and textShown("^Knight$") and textShown("^Stone Guard$"), "the ladder doesn't have both factions' titles")
	assert(plainShown("Zhaal") and plainShown("Grimtusk") and plainShown("Tester  (you)"), "the account's characters")
	assert(not textShown("Honor Rank is outdated"), "a notice for a character that is up to date")
	-- the rank and honorable kill achievements, each once for each faction
	assert(plainShown("Achievements 2 / 6"), "the achievements on Account")
	pvpOpen("pvp", "H")
	assert(plainShown("Rank 6: Stone Guard") and not plainShown("No Rank Yet") and not textShown("^Knight$") and not plainShown("Tester  (you)"), "the Horde's rank")
	assert(plainShown("Achievements 2 / 3"), "the achievements on Horde")
	-- a character whose faction has a rank its titles lack
	fakePvp = { behind = true }
	J.Pvp.Stale()
	pvpOpen("pvp", "A")
	assert(plainShown("Rank 2: Corporal") and textShown("Honor Rank is outdated"), "out-of-sync notice not shown")
	pvpOpen("pvp", "H")
	assert(not textShown("Honor Rank is outdated"), "the notice shows on the other faction's view")
	fakePvp = nil
	J.Pvp.Stale()
end)

step("PvP Battlegrounds: results by battleground in every view", function ()
	date = date or os.date
	J.Pvp.Stale()
	pvpOpen("pvpbg", "E")
	assert(textShown("^Results by Battleground$") and textShown("^Isle of Conquest$") and textShown("^Alterac Valley$"), "a battleground without a card")
	-- an achievement counts once for each faction, and a series (Warsong Gulch's two here) once
	assert(plainShown("Achievements (Level 19 Bracket) 1 / 2") and plainShown("Achievements 0 / 2") and not plainShown("Achievements 0 / 4"), "the achievements on Account")
	assert(plainShown("53% (26 / 49)") and plainShown("55% (25 / 45)"), "the account's win rates")
	local from = #sent
	for view, rates in pairs({ H = { "56% (22 / 39)", "56% (22 / 39)" }, A = { "40% (4 / 10)", "50% (3 / 6)" }, C = { "40% (4 / 10)", "50% (3 / 6)" } }) do
		J.SetMasterView(view)
		tick(1)
		pvpDrawn("Battlegrounds on " .. view)
		assert(plainShown(rates[1]) and plainShown(rates[2]), "the win rates on " .. view)
		assert(plainShown("Achievements (Level 19 Bracket) " .. (view == "H" and "1 / 1" or "0 / 1")) and plainShown("Achievements 0 / 1"), "the achievements on " .. view)
	end
	assert(askedSince(from, "^PVPG:") == 0 and askedSince(from, "^PVPM:") == 0, "a change of view asked for the figures or the marks again")
	-- no game of a battleground: a dash, not 0%
	assert(find(function (f) return f.__kind == "FontString" and f.__text == "|cff9d9d9d-|r" and f:IsVisible() end), "no dash for a battleground without a game")
	-- a mark: this character's, then each faction's
	J.SetMasterView("E")
	tick(1)
	assert(plainShown("20 (64 | 64)"), "the marks")
end)

step("PvP Objectives: captures by faction, and who holds a zone", function ()
	date = date or os.date
	pvpOpen("pvpworld", "H")
	assert(textShown("^Eastern Plaguelands$") and plainShown("Captured 1 / 2") and textShown("^|c%x+Not yet|r$") and textShown("Zhaal|r$"), "the Horde's captures")
	assert(plainShown("Eastwall Tower Banner") and plainShown("Northpass Tower Banner"), "the objectives")
	assert(textShown("^Towers: .*3.*1.*of 4%. Held by .*Horde"), "who holds the towers")
	pvpOpen("pvpworld", "A")
	assert(plainShown("Captured 1 / 2") and textShown("Tester|r$") and not textShown("Zhaal|r$"), "the Alliance's captures")
	pvpOpen("pvpworld", "E")
	assert(plainShown("Captured 2 / 4") and textShown("Zhaal|r$") and textShown("Tester|r$"), "the account's captures: once for each faction")
	assert(plainShown("Looted 0 / 2"), "the Gurubashi Arena chest")
end)

step("PvP Bounties: whose enemies, the counts, and Hide Killed", function ()
	date = date or os.date
	pvpOpen("pvpbounty", "H")
	assert(plainShown("Brannoc") and not plainShown("Grokka") and plainShown("1 / 2") and textShown("^Officer$"), "the Horde's enemies")
	assert(textShown("^Elites$") and textShown("^<Method>$") and plainShown("Aldren"), "the elites")
	J.SetFilterShown("pvpbounty", "killed", false)
	tick(0.5)
	assert(not plainShown("Brannoc") and plainShown("Zorvane") and plainShown("1 / 2"), "a killed target hidden: the list and the count")
	J.ResetFilters("pvpbounty")
	pvpOpen("pvpbounty", "A")
	assert(plainShown("Grokka") and not plainShown("Brannoc") and plainShown("0 / 1"), "the Alliance's enemies")
	pvpOpen("pvpbounty", "E")
	assert(plainShown("Grokka") and plainShown("Brannoc") and plainShown("1 / 2 | 0 / 1"), "both factions' enemies")
	assert(not textShown("Faction Bosses"), "the leaders are on Cities")
end)

step("PvP Arena: teams, peaks, results, queueing, and the organizer", function ()
	date = date or os.date
	J.Pvp.Stale()
	pvpOpen("pvparena", "E")
	-- the best team of the account, with whose it is
	assert(plainShown("Tofu Tactics (Grimtusk, Zhaal)") and not plainShown("Lone Stand"), "the account's best team")
	assert(plainShown("Rating 1,512 (Peak: 1,604)") and plainShown("Rank 41 (Peak: 22)"), "ratings and peaks")
	assert(plainShown("This Week 60% (6 / 10) · Season 55% (40 / 72)") and plainShown("All Rated 53% (15 / 28)"), "the team's record, and every rated game, one played by two characters once")
	assert(plainShown("Velyra") and plainShown("Offline") and plainShown("Online"), "team members")
	assert(plainShown("60% (12 / 20)") and textShown("^The Ring of Valor$"), "results by arena")
	assert(plainShown("No 3v3 Team") and plainShown("Peak Team Rating 1,450"), "a size without a team")
	local function queue(text) return findAll(function (f) return f.__kind == "Button" and f.__text == text and f:IsVisible() end) end
	assert(#queue("Skirmish") == 3 and not queue("Skirmish")[1]:IsEnabled() and queue("Skirmish")[2]:IsEnabled(), "a team without this character can be queued")
	local from = #sent
	J.SetMasterView("H")
	tick(1)
	pvpDrawn("Arena on H")
	assert(plainShown("Tofu Tactics (Grimtusk, Zhaal)") and plainShown("All Rated 60% (12 / 20)"), "the Horde's team")
	J.SetMasterView("C")
	tick(1)
	pvpDrawn("Arena on C")
	assert(plainShown("Lone Stand") and not plainShown("Tofu Tactics") and plainShown("All Rated 37% (3 / 8)") and plainShown("Tester (you)"), "this character's own team")
	assert(askedSince(from, "^PVPT:") == 0 and askedSince(from, "^PVPG:") == 0, "a change of view asked for the record or the figures again")
	-- queueing, and the server's no
	local skirmish = queue("Skirmish")[2]
	assert(skirmish:IsEnabled(), "a skirmish needs no team")
	skirmish.__scripts.OnClick(skirmish)
	tick(1)
	assert(askedSince(from, "^PVPQ:%d+:3:S$") == 1, "Skirmish didn't queue for 3v3")
	local said
	J.Pvp.JoinArena(2, "R", function (result) said = result end)
	tick(1)
	assert(said == "team", "PVPQ refusal not read")
	J.OpenSection("dungeons", true)
	tick(0.5)
	-- a view switched while the page loads ends on the view shown
	J.Pvp.Stale()
	J.SetMasterView("E")
	J.OpenSection("pvparena", true)
	J.SetMasterView("H")
	tick(2)
	pvpDrawn("Arena switched while loading")
	assert(plainShown("Tofu Tactics (Grimtusk, Zhaal)") and plainShown("All Rated 60% (12 / 20)"), "Arena kept the view it was loading")
	J.SetMasterView("E")
	J.OpenSection("dungeons", true)
	tick(0.5)
end)

step("PvP Battlegrounds: the Call to Arms card, the next one, and joining Wintergrasp", function ()
	date = date or os.date
	local function open()
		J.OpenSection("dungeons", true)
		tick(0.5)
		J.Pvp.Stale() -- the fake server's answers change between two openings
		J.OpenSection("pvpbg", true)
		tick(2)
		assert(not textShown("couldn't be drawn"), tostring((find(function (f) return f.__kind == "FontString" and f.__text:find("couldn't be drawn") end) or {}).__text))
	end
	-- the buttons of Wintergrasp's card are the last pair on the page
	local function last(text)
		local out
		find(function (f)
			if f.__kind == "Button" and f:IsVisible() and tostring(rawget(f, "__fs") and f.__fs.__text or f.__text or "") == text then out = f end
		end)
		return out
	end
	local savedParty, savedLeader = GetNumPartyMembers, IsPartyLeader
	J.SetMasterView("E")
	-- a Call to Arms runs: its card, and no slim one
	fakePvp = { cta = "V,20,1,90000,Call to Arms: Warsong Gulch!,345600" }
	open()
	assert(textShown("^Warsong Gulch$") and not textShown("Next Call to Arms"), "the running Call to Arms has no card")
	do
		-- from the top: Call to Arms, the name, and the levels, which are under the name on every card
		local function top(pattern) return select(5, textShown(pattern):GetPoint()) end
		assert(top("^Call to Arms$") > top("^Warsong Gulch$"), "Call to Arms is not over the name")
		local levels = findAll(function (f) return f.__kind == "FontString" and f:IsVisible() and tostring(f.__text or ""):find("^%(%d+%-%d+%)$") end)
		assert(#levels > 0, "no levels")
		for _, l in ipairs(levels) do
			local _, _, _, x, y = l:GetPoint()
			assert(find(function (f)
				if f.__kind ~= "FontString" or not f:IsVisible() then return end
				local _, _, _, fx, fy = f:GetPoint()
				return fx == x and fy == y + 18
			end), l.__text .. " is not under a name")
		end
	end
	-- none runs: the slim card with its start and length, and the battleground's own card under its plain name; no battle for over 15 minutes
	fakePvp = { cta = "V,20,0,9840,Call to Arms: Warsong Gulch!,345600", war = "0,6720" }
	open()
	assert(textShown("^Next Call to Arms: Warsong Gulch$") and textShown("^Starts in 2h %d+m, lasts 4 days$"), "the next Call to Arms is not named with its start and length")
	assert(not textShown("^Call to Arms: "), "a battleground without a running Call to Arms is titled as one")
	assert(textShown("^%(75%-80%)$"), "Wintergrasp's levels are missing")
	-- the queue opens while the page is open
	fakePvp.war = "0,905"
	open()
	local before = #sent
	tick(7)
	fakePvp.join = "queued"
	local join = last("Join")
	assert(join, "no Join button")
	join.__scripts.OnClick(join)
	tick(1)
	local asked
	for i = before + 1, #sent do asked = asked or sent[i]:find("^PVPW:%d+:S$") end
	assert(asked, "Join didn't ask to join Wintergrasp alone")
	-- a battle: with a party the leader brings the group
	fakePvp.war, fakePvp.join = "1,1200", "ok"
	GetNumPartyMembers, IsPartyLeader = function () return 3 end, function () return 1 end
	open()
	assert(textShown("The battle is on"), "the battle isn't shown")
	before = #sent
	local group = last("Group Join")
	group.__scripts.OnClick(group)
	tick(1)
	asked = nil
	for i = before + 1, #sent do asked = asked or sent[i]:find("^PVPW:%d+:G$") end
	assert(asked, "Group Join didn't ask to join Wintergrasp with the group")
	GetNumPartyMembers, IsPartyLeader = savedParty, savedLeader
	fakePvp = nil
	J.OpenSection("dungeons", true)
	tick(0.5)
end)

step("PvP cards that open and close, the bounty achievements, and the ladder's mailed rewards", function ()
	date = date or os.date
	J.SetMasterView("H")
	J.OpenSection("pvpbounty", true)
	tick(1)
	assert(not textShown("couldn't be"), "Bounties wasn't drawn: " .. tostring((textShown("couldn't be") or {}).__text))
	assert(textShown("Brannoc"), "ganker row missing")
	assert(not textShown("^All Bounties$") and textShown("^Gankers$"), "the guilds' cards")
	assert(#findAll(function (f) return f.__kind == "FontString" and f:IsVisible() and f.__text:find("Achievements %d / %d") end) == 1, "one achievement card for all bounties")
	assert(textShown("^Bounties to Come$") and textShown("^Work in Progress$"), "the to-do card on Bounties")
	J.SetMasterView("E")
	tick(1)
	-- sorting: A to Z, Z to A, and the same order on the page
	local function head(key) return find(function (f) return f.__kind == "Button" and rawget(f, "sort") == key and f:IsVisible() end) end
	local function names()
		local rows = findAll(function (f) return f.__kind == "Button" and f:IsVisible() and f.text and rawget(f, "sort") == nil and tostring(f.text.__text):find("^|cff%x+%a+|r$") end)
		local at = {}
		for _, f in ipairs(rows) do local _, _, _, _, y = f:GetPoint() table.insert(at, { y, (f.text.__text:gsub("|cff%x%x%x%x%x%x", ""):gsub("|r", "")) }) end
		table.sort(at, function (a, b) return a[1] > b[1] end)
		local out = {}
		for _, x in ipairs(at) do table.insert(out, x[2]) end
		return out
	end
	assert(head("bounty-M:name") and head("bounty-M:kills") and head("bounty-M:icons"), "headings that sort")
	head("bounty-M:name").__scripts.OnClick(head("bounty-M:name"))
	tick(1)
	local up = names()
	head("bounty-M:name").__scripts.OnClick(head("bounty-M:name"))
	tick(1)
	local down = names()
	assert(#up > 1 and #up == #down, "rows to sort: " .. #up)
	assert(table.concat(up, " ") ~= table.concat(down, " "), "the second click doesn't turn the order around: " .. table.concat(up, " "))
	for _, key in ipairs({ "rank", "icons", "faction", "level", "gear", "team", "deaths", "kills", "first", "status" }) do
		for _ = 1, 2 do
			head("bounty-M:" .. key).__scripts.OnClick(head("bounty-M:" .. key))
			tick(1)
			assert(not textShown("couldn't be"), "sorting by " .. key .. ": " .. tostring((textShown("couldn't be") or {}).__text))
		end
	end
	J.SetMasterView("H")
	for _, key in ipairs({ "pvpbg", "pvparena", "pvpworld" }) do
		J.OpenSection(key, true)
		tick(2)
		assert(not textShown("couldn't be"), key .. " wasn't drawn: " .. tostring((textShown("couldn't be") or {}).__text))
		assert(textShown("^Work in Progress$"), key .. "'s notice doesn't show when it opens")
	end
	-- the pop-up of an earned achievement
	AchievementAlertFrame_OnClick({ id = 60024 })
	tick(1)
	assert(J.view.section == "achievements", "the pop-up doesn't open the Journal's achievements")
	J.OpenSection("pvpbounty", true)
	tick(1)
	local function fold(key) return find(function (f) return f.__kind == "Button" and rawget(f, "fold") == key and f:IsVisible() end) end
	fold("bounty-M").__scripts.OnClick(fold("bounty-M"))
	tick(1)
	assert(not textShown("Brannoc") and textShown("^Gankers$") and JournalCharDB.pvpClosed["bounty-M"], "a closed guild still lists its members")
	fold("bounty-M").__scripts.OnClick(fold("bounty-M"))
	tick(1)
	assert(textShown("Brannoc") and not JournalCharDB.pvpClosed["bounty-M"], "an opened guild lists nobody")
	J.OpenSection("pvp", true)
	tick(1)
	assert(not textShown("couldn't be"), "Honor Rank wasn't drawn: " .. tostring((textShown("couldn't be") or {}).__text))
	assert(textShown("Reward by Mail") and textShown("Bucketshell") and textShown("Blood Guard"), "the ladder's mailed rewards")
	fold("ladder").__scripts.OnClick(fold("ladder"))
	fold("contributions").__scripts.OnClick(fold("contributions"))
	tick(1)
	fold("contributions").__scripts.OnClick(fold("contributions"))
	tick(1)
	for _, key in ipairs({ "place", "class", "name", "faction", "kills", "honor", "rank", "share" }) do
		head("contributions:" .. key).__scripts.OnClick(head("contributions:" .. key))
		tick(1)
		assert(not textShown("couldn't be"), "sorting Contributions by " .. key .. ": " .. tostring((textShown("couldn't be") or {}).__text))
	end
	fold("contributions").__scripts.OnClick(fold("contributions"))
	tick(1)
	assert(not textShown("Reward by Mail") and not textShown("Personal Rank") and textShown("^Rank Ladder$") and textShown("^Contributions$"), "the closed cards")
	fold("ladder").__scripts.OnClick(fold("ladder"))
	fold("contributions").__scripts.OnClick(fold("contributions"))
	J.SetMasterView("E")
	tick(1)
	assert(not textShown("couldn't be") and textShown("Reward by Mail") and not textShown("Bucketshell"), "the account view shows the rewards as icons")
	assert(J.Pvp.auto.bounty == true, "Bounties has no Auto-sync")
end)

step("PvP World: honor points and where to spend them, Combat above Duels, and the folded parts of Battlegrounds and Arena", function ()
	date = date or os.date
	local function button(text) return find(function (f) return f.__kind == "Button" and f:IsVisible() and tostring(rawget(f, "__fs") and f.__fs.__text or f.__text or "") == text end) end
	local function press(b) b.__scripts.OnClick(b) tick(1) end
	local function fold(key) return find(function (f) return f.__kind == "Button" and rawget(f, "fold") == key and f:IsVisible() end) end
	local function drawn(page) assert(not textShown("couldn't be"), page .. " wasn't drawn: " .. tostring((textShown("couldn't be") or {}).__text)) end
	local function topOf(pattern) local _, _, _, _, y = textShown(pattern):GetPoint() return y end
	assert(J.TOP_TABS[4].subs[1] == "pvpcombat" and J.TOFU_TABS.pvpcombat.name == "World", "World is not PvP's first page")
	J.SetMasterView("E")
	J.OpenSection("pvpcombat", true)
	tick(1)
	drawn("World")
	assert(topOf("^Honor Points$") > topOf("^Combat$") and topOf("^Combat$") > topOf("^Duels$"), "the order of the cards")
	assert(textShown("^8,400$") and textShown("^/ 750,000$"), "the honor held and its cap")
	for _, title in ipairs({ "Account", "Character", "Today", "Yesterday", "Players", "NPCs" }) do assert(textShown("^" .. title .. "$"), title .. "'s cell") end
	-- account: all PvP kills, honor gained, today's, players killed and deaths to them (their pets too), NPCs killed and deaths to them
	for _, value in ipairs({ "3,460", "7,900", "23", "615", "3,010", "61", "450", "79" }) do assert(find(function (f) return f:IsVisible() and tostring(f.__text or ""):find("|cffffffff" .. value .. "|r", 1, true) end), "the account's " .. value) end
	assert(not textShown("Faction Leaders") and not textShown("Honorable Kills"), "old labels on World")
	-- the vendors: asked for when the list opens, one zone once, a locked one says so, and a click on a row opens Exploration where that one stands
	press(button("Honor Vendors"))
	assert(textShown("^Raider Bork$") and textShown("^War Mount Quartermaster$") and textShown("^Perrin Gravecamp$") and #findAll(function (f) return f.__kind == "FontString" and f:IsVisible() and f.__text == "Orgrimmar" end) == 1, "the honor vendors")
	local function person(name) return find(function (f) return f.__kind == "Button" and rawget(f, "person") == name and f:IsVisible() end) end
	assert(not button("Map") and person("Raider Bork") and person("Perrin Gravecamp") and person("Doris Volanthius"), "the rows of the vendors")
	local spot, openSpot = nil, J.OpenExploreSpot
	J.OpenExploreSpot = function (zone, s) spot = { zone, s.name, s.x, s.y } end
	local before, asked = #sent, false
	press(person("Raider Bork"))
	for i = before + 1, #sent do asked = asked or sent[i]:find("^PVPV:%d+:H:12784:Orgrimmar$") end
	assert(asked and spot and spot[1] == 1637 and spot[2] == "Raider Bork" and spot[3] == 0.4 and spot[4] == 0.68, "a click on a vendor's row")
	-- without a map of ours the game's own map gets the flag
	spot = nil
	press(person("Perrin Gravecamp"))
	assert(not spot, "a vendor without a map opened one")
	press(button("Hide Vendors"))
	assert(not textShown("^Raider Bork$") and button("Honor Vendors"), "the list didn't close")
	J.SetMasterView("C")
	tick(1)
	drawn("World on Character")
	J.OpenSection("pvparena", true)
	tick(2)
	drawn("Arena")
	press(button("Arena Vendors"))
	assert(person("Nargle Lashcord"), "the arena point vendors")
	-- the organizers take the vendors' place, and a click opens the map
	press(button("Arena Organizers"))
	assert(not person("Nargle Lashcord") and button("Arena Vendors") and person("Baroness Llana") and person("Kanika Goldwell") and textShown("^Organizer$") and not textShown("^Items$"), "the organizers")
	press(person("Bip Nigstrom"))
	assert(spot and spot[1] == 440 and spot[2] == "Bip Nigstrom", "a click on an organizer's row")
	J.OpenExploreSpot = openSpot
	press(button("Hide Organizers"))
	assert(not person("Bip Nigstrom") and button("Arena Organizers"), "the organizers didn't close")
	J.SetMasterView("H")
	J.OpenSection("pvpbg", true)
	tick(2)
	drawn("Battlegrounds")
	assert(textShown("Achievements %(Level 19 Bracket%) 1 / 1"), "the level 19 bracket's own list")
	assert(not textShown("hosts a constant battle") and fold("lore-2"), "Lore is not closed at first")
	do
		-- the arrow and the whole line are the button, as wide as the card's achievement bar would be
		local _, _, _, x = fold("lore-2"):GetPoint()
		local _, _, _, left = fold("bg-2"):GetPoint()
		assert(x == left and fold("lore-2"):GetWidth() > fold("bg-2"):GetWidth(), "only a part of the Lore line is a button")
	end
	press(fold("lore-2"))
	assert(textShown("hosts a constant battle") and textShown("Silverwing Sentinels") and JournalCharDB.pvpOpen["lore-2"], "Lore doesn't open")
	press(fold("lore-2"))
	assert(not textShown("hosts a constant battle") and not JournalCharDB.pvpOpen["lore-2"], "Lore doesn't close")
	J.OpenSection("pvp", true)
	tick(1)
	drawn("Honor Rank")
	J.OpenSection("dungeons", true)
	tick(0.5)
end)

step("PvP cards minimize on every page and stay so", function ()
	date = date or os.date
	J.SetMasterView("H")
	local function fold(key) return find(function (f) return f.__kind == "Button" and rawget(f, "fold") == key and f:IsVisible() end) end
	local function click(key)
		local b = assert(fold(key), "no arrow for " .. key)
		b.__scripts.OnClick(b)
		tick(1)
		assert(not textShown("couldn't be"), key .. ": " .. tostring((textShown("couldn't be") or {}).__text))
	end
	local savedCount, savedInfo = GetNumBattlegroundTypes, GetBattlegroundInfo
	GetNumBattlegroundTypes = function () return 2 end
	GetBattlegroundInfo = function (i)
		if i == 1 then return "Random Battleground", true, false, true, 32 end
		return "Warsong Gulch", true, true, false, 2
	end
	-- page, card, a text that goes when it closes, a text that stays; Warsong Gulch is the Call to Arms here
	for _, c in ipairs({
		{ "pvpbg", "bg-2", nil, "^Warsong Gulch$" }, { "pvpbg", "bg-random", nil, "^Random" }, { "pvpbg", "bg-wg", "Vault of Archavon:", "^Wintergrasp$" }, { "pvpbg", "bg-results", nil, "^Results by Battleground$" },
		{ "pvparena", "arena-2", nil, "2v2" }, { "pvparena", "arena-3", nil, "3v3" }, { "pvparena", "arena-5", nil, "5v5" }, { "pvparena", "arena-results", "^Dalaran Sewers$", "^Results by Arena$" },
		{ "pvpworld", "world-EP", "Eastwall Tower", "^Eastern Plaguelands$" }, { "pvpworld", "world-GURU", nil, "^Gurubashi Arena$" },
		{ "pvpcombat", "combat", "^NPCs$", "^Combat$" }, { "pvpcombat", "duels", nil, "^Duels$" },
		{ "pvpbosses", "bosses-H", "^King Varian Wrynn$", "^Alliance Leaders$" }, { "pvpbosses", "bosses-cities", nil, "^City Raids and Defense$" },
	}) do
		local page, key, goes, stays = c[1], c[2], c[3], c[4]
		J.OpenSection(page, true)
		tick(1)
		assert(not textShown("couldn't be"), page .. ": " .. tostring((textShown("couldn't be") or {}).__text))
		if goes then assert(textShown(goes), key .. " open: " .. goes) end
		click(key)
		assert(JournalCharDB.pvpClosed[key], key .. " wasn't saved as closed")
		assert(textShown(stays), key .. " closed: its title is gone")
		if goes then assert(not textShown(goes), key .. " closed: still shows " .. goes) end
		-- left and opened again
		J.OpenSection("dungeons", true)
		J.OpenSection(page, true)
		tick(1)
		assert(textShown(stays) and not (goes and textShown(goes)), key .. " didn't stay closed")
		click(key)
		assert(not JournalCharDB.pvpClosed[key], key .. " didn't open again")
		if goes then assert(textShown(goes), key .. " opened again: " .. goes) end
	end
	GetNumBattlegroundTypes, GetBattlegroundInfo = savedCount, savedInfo
	-- a pair in one row: a closed card keeps its own height, two closed ones share one
	local pg = J.Pvp.bossesPanel.pg
	local one, two = { low = -50, open = false }, { low = -200, open = true }
	assert(pg:RowEnds({ one, two }) == -200 and one.bottom == -50 and two.bottom == -200, "a closed card beside an open one")
	two = { low = -60, open = false }
	assert(pg:RowEnds({ one, two }) == -60 and one.bottom == -60 and two.bottom == -60, "two closed cards")
	J.OpenSection("dungeons", true)
	tick(0.5)
end)

step("PvP Cities: both factions' targets, models, Map, and the sub-tab names", function ()
	date = date or os.date
	J.SetMasterView("E")
	J.Pvp.RefreshCompletion()
	J.OpenSection("pvpbosses", true)
	tick(1)
	assert(subLabel("Cities") == "Cities (2/5, 40% | 1/5, 20%)", "the shown label on Account: " .. subLabel("Cities"))
	assert(subLabel("Bounties") == "Bounties (20% | 0%)" and subLabel("Objectives"):find("^Objectives %(") and subLabel("World") ~= "not shown", "the other sub-tabs' names")
	assert(not textShown("couldn't be"), "the page wasn't drawn: " .. tostring((textShown("couldn't be") or {}).__text))
	for _, name in ipairs({ "Alliance Leaders", "Horde Leaders", "King Magni Bronzebeard", "High Tinker Mekkatorque", "Cairne Bloodhoof", "Vol'jin" }) do assert(textShown("^" .. name .. "$"), name .. " not shown") end
	for _, gone in ipairs({ "^Thunder Bluff$", "^by ", "^Not Killed$", "^Killed" }) do assert(not textShown(gone), gone .. " is still on a card") end
	-- Info opens one leader's icons under its card: Auto Attack first, then what it casts; again closes it.
	local function buttonsNamed(name) return findAll(function (f) return f.__kind == "Button" and f.__text == name and f:IsVisible() end) end
	local function swords() return #findAll(function (f) return f.__kind == "Texture" and f:IsVisible() and tostring(f:GetTexture()):find("INV_Sword_04", 1, true) end) end
	local none = swords()
	assert(#buttonsNamed("Info") == 10, #buttonsNamed("Info") .. " Info buttons")
	buttonsNamed("Info")[1].__scripts.OnClick(buttonsNamed("Info")[1])
	assert(swords() == none + 1, "Info didn't show the auto attack")
	buttonsNamed("Info")[2].__scripts.OnClick(buttonsNamed("Info")[2])
	assert(swords() == none + 2, "a second leader's Info closed the first")
	J.OpenSection("dungeons", true)
	J.OpenSection("pvpbosses", true)
	tick(1)
	assert(swords() == none + 2, "Info didn't stay open")
	for i = 1, 2 do buttonsNamed("Info")[i].__scripts.OnClick(buttonsNamed("Info")[i]) end
	assert(swords() == none, "Info didn't close")
	-- A model shows only while its card is wholly in the scroll area, and lies outside it.
	local area = find(function (f) return f.__kind == "ScrollFrame" and f:IsVisible() and f.__parent == J.Pvp.bossesPanel end)
	local function modelsShown() return findAll(function (f) return f.__kind == "DressUpModel" and f.__parent == J.Pvp.bossesPanel and f:IsVisible() end) end
	area:SetHeight(520)
	J.SetMasterView("H")
	tick(1)
	assert(#modelsShown() == 5 and textShown("^Alliance Leaders$") and not textShown("^Horde Leaders$"), "the Horde view: " .. #modelsShown() .. " models")
	assert(subLabel("Cities") == "Cities (2/5, 40%)", "the shown label on a faction view: " .. subLabel("Cities"))
	area:SetVerticalScroll(120)
	area.__scripts.OnVerticalScroll(area, 120)
	assert(#modelsShown() == 0, "models over a scrolled page")
	area:SetVerticalScroll(0)
	area.__scripts.OnVerticalScroll(area, 0)
	assert(#modelsShown() == 5, "models didn't come back")
	J.SetMasterView("E")
	tick(1)
	assert(#modelsShown() == 10, "the account view: " .. #modelsShown() .. " models")
	assert(textShown("^City Raids and Defense$"), "the city achievements' card")
	assert(find(function (f) return f.__kind == "Texture" and f:IsVisible() and tostring(f:GetTexture()):find("symbol_gnome") end), "Mekkatorque's symbol")
	-- Map flags the boss's own spawn.
	local maps = findAll(function (f) return f.__kind == "Button" and f.__text == "Map" and f:IsVisible() end)
	assert(#maps == 10, #maps .. " Map buttons")
	local before, asked = #sent, false
	maps[1].__scripts.OnClick(maps[1])
	tick(1)
	for i = before + 1, #sent do asked = asked or sent[i]:find("^BTYW:%d+:29611:0$") end
	assert(asked, "Map didn't ask for the first boss's spawn")
	J.Pvp.LoadAutoSync("bosses", false)
	tick(1)
	assert(J.Pvp.auto.bosses == false and J.Pvp.auto.combat == true, "Auto-sync's seventh switch")
	J.OpenSection("pvpcombat", true)
	tick(1)
	assert(#modelsShown() == 0, "models left over another page")
end)

step("Accomplishments: achievements, statistics, titles, and the challenges board, each by character, faction, and account", function ()
	date = date or os.date
	local names = { "GetAchievementInfo", "GetAchievementCategory", "GetCategoryList", "GetStatisticsCategoryList", "GetCategoryInfo", "GetCategoryNumAchievements", "GetAchievementNumCriteria", "GetAchievementCriteriaInfo", "GetStatistic", "GetCurrentTitle", "SetCurrentTitle" }
	local saved = {}
	for _, n in ipairs(names) do saved[n] = _G[n] or false end
	local client = {
		[6] = { "Level 10", 10, true, 12, 19, 25, "Reach level 10.", 92 }, [7] = { "Level 20", 10, false, nil, nil, nil, "Reach level 20.", 92 }, [610] = { "For the Alliance", 20, false, nil, nil, nil, "Kill them.", 95 },
		[700] = { "Old Feat", 0, false, nil, nil, nil, "Gone.", 81 }, [900] = { "Outland Hero", 10, false, nil, nil, nil, "Do Outland.", 92 }, [701] = { "Realm First! Miner", 0, false, nil, nil, nil, "Mine.", 81 }, [1020] = { "Ten Tabards", 10, false, nil, nil, nil, "Equip 10 tabards.", 92 },
		[908] = { "Call to Arms!", 10, false, nil, nil, nil, "Do the dailies.", 95 }, [909] = { "Call to Arms!", 10, false, nil, nil, nil, "Do the dailies.", 95 },
		[166] = { "Flag Hero", 10, false, nil, nil, nil, "Carry flags.", 95 }, [1786] = { "School of Hard Knocks", 10, false, nil, nil, nil, "Take your orphan.", 92 },
		[60] = { "Total deaths", 0, false, nil, nil, nil, "", 122 }, [328] = { "Total gold", 0, false, nil, nil, nil, "", 122 }, [1125] = { "Bandage used most", 0, false, nil, nil, nil, "", 122 },
		[60000] = { "Unfallen", 0, false, nil, nil, nil, "", 81 }, [60001] = { "Self-Founded", 0, false, nil, nil, nil, "", 81 }, [60005] = { "Master of Challenges", 0, false, nil, nil, nil, "", 81 },
	}
	-- 611, the other faction's, is one the client doesn't give.
	GetAchievementInfo = function (id, i)
		if i then id = ({ [92] = { 7, 6 } })[id] and ({ 7, 6 })[i] end
		local a = client[id]
		if a then return id, a[1], a[2], a[3], a[4], a[5], a[6], a[7], 0, "Interface\\Icons\\A", "" end
	end
	GetAchievementCategory = function (id) return client[id] and client[id][8] end
	GetCategoryList = function () return { 92, 95, 81 } end
	GetStatisticsCategoryList = function () return { 1, 122 } end
	GetCategoryInfo = function (id) return ({ [92] = "General", [95] = "Player vs. Player", [81] = "Feats of Strength", [1] = "Character", [122] = "Deaths" })[id], id == 122 and 1 or -1, 0 end
	GetCategoryNumAchievements = function (id) return id == 92 and 2 or 0 end
	GetAchievementNumCriteria = function (id) return (id == 7 or id == 1125) and 1 or 0 end
	GetAchievementCriteriaInfo = function (id) if id == 1125 then return "Heavy Runecloth", 0, false, 0, 1, "", 0, 0, "", 501 end return "Reach level 20", 0, false, 12, 20, "", 0, 0, "12 / 20", 71 end
	GetStatistic = function (id) return id == 60 and "7" or "--" end
	local title = -1
	GetCurrentTitle = function () return title end
	SetCurrentTitle = function (bit_) title = bit_ end
	local A = J.Accomplish
	J.Account.Refresh()
	backgroundProgress = true
	syncMissing = 7
	J.Fire("CACHE_RESET")
	tick(1)

	-- asked for before the list is loaded: opens once it is (A8)
	Journal.OpenAchievement(7)
	tick(2)
	assert(J.view.section == "achievements" and textShown("^Level 20$") and textShown("Reach level 20%.$"), "OpenAchievement before the list loaded didn't open it")
	local function cell(name) return find(function (f) return f.__kind == "Button" and rawget(f, "spec") and f.spec.name == name and f:IsVisible() end) end
	local function block(test) return find(function (f) return rawget(f, "block") and f:IsVisible() and test(f.block) end) end
	-- the series is one card: n of m, then the furthest character's progress; its steps under it while open
	assert(textShown("^1 of 2 · Horde: Zhaal 20 / 20 · Alliance: Tester 12 / 20$") and cell("Level 10"), "the series' card or its open steps")
	-- the detail: a Progress line for each faction, its furthest character, the union only as a note
	assert(textShown("^Progress$") and textShown("^Criteria$") and textShown("^|cff%x+Horde|r$") and textShown("^Series$"), "detail sections")
	assert(textShown("Horde|r  Zhaal 20 / 20$") and textShown("Alliance|r  Tester 12 / 20$"), "a progress line for each faction")
	assert(textShown("It completes when one of them gets there%.$"), "the together note")
	assert(textShown("^7$") and not textShown("Origin"), "the ID at the bottom, no origin line")
	assert(A.byId[6].doneHere and A.byId[6].first.name == "Zhaal" and A.byId[6].by.A.name == "Tester", "who earned it")
	-- the viewer has a server-only achievement another Alliance character earned first: done here all the same
	assert(A.byId[60001].doneHere and A.byId[60001].by.A.name == "Brannoc" and J.DoneIn(A.byId[60001], "C"), "the viewer's own, not first of its faction")
	assert(textShown("^Accomplishments %("), "top tab's title")
	-- the Sync row, by the server's count
	assert(textShown("^Your character is out of sync with the Journal%. Sync%?$") and buttonShown("Sync now"), "Sync row")
	-- the points card and Recently earned follow the view, over distinct achievements
	assert(textShown("4 / 8|r\n|c%x+1 / 8|r$") and textShown("^achievements earned$") and textShown("%d+ / [%d,]+ points|r\n|c%x+%d+ / [%d,]+ points|r$") and textShown("^Recently earned$") and textShown("^Zhaal %d%d/%d%d/%d%d$"), "summary row")
	do
		local seen, line = {}, GameTooltip.AddLine
		GameTooltip.AddLine = function (_, text) seen[#seen + 1] = tostring(text) end
		find(function (f) if f.__kind == "Frame" and f.__parent == find(function (p) return rawget(p, "SetHalves") end) and f:IsVisible() and f.__scripts.OnEnter then f.__scripts.OnEnter(f) end end)
		GameTooltip.AddLine = line
		local all = table.concat(seen, "\n")
		assert(#seen == 24 and all:find("Horde|r\n4 of 8 achievements earned\n%d+ of [%d,]+ achievement points") and all:find("Alliance|r\n1 of 8 achievements earned"), "the factions' hovers: " .. all)
	end
	-- Sync now copies, says so once, and leaves the row without its notice
	local syncButton = find(function (f) return f.__kind == "Button" and f:IsVisible() and f.GetText and f:GetText() == "Sync now" end)
	syncButton.__scripts.OnClick(syncButton)
	tick(2)
	assert(chatShown("Sync copied 7 achievements from your account to this character%. 3 achievements wait for a later progression stage%."), "Sync's summary line")
	assert(AlertFrame.events.ACHIEVEMENT_EARNED and syncMissing == 0 and not textShown("out of sync with the Journal"), "after Sync now")
	J.Sync.SetAuto("ach", false)
	tick(1)
	assert(not syncAuto, "Auto-sync off")
	-- the login run says nothing when it copies nothing
	local lines = #chatLines
	J.Sync.Run("ach", function (result) J.Sync.Report(result, true) end, true)
	tick(1)
	assert(#chatLines == lines, "an empty login run printed something")
	local series = find(function (f) return f.__kind == "Button" and rawget(f, "spec") and f.spec.series and f:IsVisible() end)
	series.__scripts.OnClick(series)
	tick(1)
	assert(not cell("Level 10"), "a closed series still shows its steps")

	-- counts: distinct achievements, both factions' exclusives on the account, Feats of Strength left out
	local function count(view) local d, n = A.Count(A.Counted(), view) return d .. "/" .. n end
	assert(count("E") == "5/16" and count("C") == "1/8" and count("A") == "1/8" and count("H") == "4/8", "counts: " .. count("E") .. " " .. count("C") .. " " .. count("A") .. " " .. count("H"))
	assert(J.ViewsOf("achievements") and J.ViewsOf("titles") and not J.ViewsOf("statistics"), "views registered with the master view")
	local function rail(name) return find(function (f) return f.__kind == "Button" and rawget(f, "category") and f.category.name == name and f:IsVisible() end) end
	rail("Player vs. Player").__scripts.OnClick(rail("Player vs. Player"))
	tick(1)
	-- each faction's version of one achievement is one card on the account view: started while only one faction has it
	assert(cell("For the Horde, Brothers").spec.state == "started" and cell("For the Horde, Brothers").spec.line:find("^Horde: Zhaal .* · Alliance: not started$") and not cell("For the Alliance"), "a pair's card, earned by one faction")
	local function cards(name) local n = 0 find(function (f) if f.__kind == "Button" and rawget(f, "spec") and f.spec.name == name and f:IsVisible() then n = n + 1 end end) return n end
	assert(cards("Call to Arms!") == 1 and cell("Call to Arms!").spec.line == "Horde: Zhaal 2 / 4 · Alliance: 0 / 4", "a pair's card, by the faction further along")
	-- its detail: both factions' progress, the criteria of the version shown, the other a click away
	cell("Call to Arms!").__scripts.OnClick(cell("Call to Arms!"))
	tick(1)
	assert(textShown("Horde|r  Zhaal 2 / 4$") and textShown("Alliance|r  0 / 4$") and textShown("^Criteria$") and textShown("^|cffff5a4aHorde|r$") and textShown("^2 / 4$") and textShown("^909$"), "a pair's progress lines")
	local otherLine = block(function (b) return b.text and b.text:find("Alliance|r  0 / 4$") end)
	otherLine.__scripts.OnClick(otherLine)
	tick(1)
	assert(textShown("^908$") and textShown("^Criteria$") and textShown("^|cff6aa8ffAlliance|r$") and textShown("^0 / 4$") and textShown("Horde|r  Zhaal 2 / 4$"), "the pair's other version")
	assert(cell("Call to Arms!").spec.selected, "the pair's card stays selected")
	Journal.OpenAchievement(610)
	tick(1)
	assert(textShown("^For the Horde, Brothers$") and textShown("Horde|r  Zhaal %d%d/%d%d/%d%d$"), "the other version's own name")
	J.SetMasterView("C")
	tick(1)
	assert(not textShown("For the Horde") and textShown("^For the Alliance$") and textShown("^1 / 8$"), "the character view")
	J.SetMasterView("H")
	tick(1)
	assert(textShown("^For the Horde, Brothers$") and textShown("^4 / 8$"), "the Horde view")
	J.SetMasterView("E")
	tick(1)
	rail("General").__scripts.OnClick(rail("General"))
	tick(1)
	assert(cell("Outland Hero").spec.state == "started" and not cell("Outland Hero").fill:IsShown() and cell("Outland Hero").spec.line:find("^Horde: Zhaal .* · Alliance: ") and cell("Level 10") == nil, "card states: outside PvP too the account needs both factions")
	cell("Outland Hero").__scripts.OnClick(cell("Outland Hero"))
	tick(1)
	assert(textShown("^Progress$"), "the details of the card clicked")

	-- a PvP one both factions can earn: each faction's progress, and done on the account view only with both
	assert(A.byId[166].scope == "faction" and A.byId[900].scope == "faction" and not A.byId[610].scope and not A.byId[328].scope, "which ones are counted for each faction")
	rail("Player vs. Player").__scripts.OnClick(rail("Player vs. Player"))
	tick(1)
	assert(cell("Flag Hero").spec.state == "started" and not cell("Flag Hero").fill:IsShown() and cell("Flag Hero").spec.line:find("^Horde: Zhaal .* · Alliance: Tester 3 / 5$") and cell("Flag Hero").spec.amount.have == 3, "a PvP card one faction has: " .. tostring(cell("Flag Hero").spec.line))
	cell("Flag Hero").__scripts.OnClick(cell("Flag Hero"))
	tick(1)
	assert(textShown("Horde|r  Zhaal %d%d/%d%d/%d%d$") and textShown("Alliance|r  Tester 3 / 5$") and textShown("^Criteria$") and textShown("^|cff6aa8ffAlliance|r$") and textShown("^3 / 5$"), "a PvP one's detail, the faction still at it")
	J.SetMasterView("H")
	tick(1)
	assert(cell("Flag Hero").spec.state == "done" and cell("Flag Hero").fill:IsShown(), "done on the Horde view")
	J.SetMasterView("A")
	tick(1)
	assert(cell("Flag Hero").spec.state == "started" and cell("Flag Hero").spec.line == "Tester 3 / 5", "in progress on the Alliance view")
	J.SetMasterView("E")
	tick(1)
	-- the labels of the sub-tabs beside it fill in without opening them
	assert(subLabel("Achievements") == "Achievements (4/8, 50% | 1/8, 12%)" and subLabel("Titles"):find("^Titles %(%d+%% | %d+%%%)$") and subLabel("Challenges & Progression") == "Challenges & Progression" and subLabel("Statistics") == "Statistics", "the sub-tabs' labels: " .. table.concat({ subLabel("Achievements"), subLabel("Titles"), subLabel("Challenges") }, "; "))

	-- any of these count: the stock line and bar, the list behind the caret
	Journal.OpenAchievement(1020)
	tick(1)
	assert(textShown("^Any 2 of 3$") and textShown("^1 / 2$") and not textShown("Arathor Battle Tabard"), "the stock criteria")
	local caret = block(function (b) return b.toggle end)
	assert(caret and caret.__kind == "Button", "the caret beside the bar")
	caret.__scripts.OnClick(caret)
	tick(1)
	local tabard = block(function (b) return (b.text or ""):find("Arathor Battle Tabard", 1, true) end) -- the player's own faction has this one, Zhaal the Consortium's
	assert(tabard and tabard.block.done and tabard.block.item == 20132 and textShown("Contest Winner's Tabard"), "the expanded list or what the account has of it")
	assert(textShown("^Location$") and buttonShown("Map") == nil, "where, without a map flag for a vendor")
	-- earned: a full bar, no Where, and no guess at which ones counted
	local by = A.byId[1020].by
	A.byId[1020].by, A.byId[1020].first = { A = { guid = 3, date = 1766016000, name = "Brannoc" } }, { guid = 3, date = 1766016000, name = "Brannoc" }
	J.SetMasterView("A")
	Journal.OpenAchievement(1020)
	tick(1)
	assert(textShown("^2 / 2$") and textShown("no longer keeps which ones counted%.$") and not textShown("^Location$"), "an earned achievement whose progress the core deleted")
	A.byId[1020].by, A.byId[1020].first = by, nil
	J.SetMasterView("E")
	-- a zone's quests
	Journal.OpenAchievement(900)
	tick(1)
	caret = block(function (b) return b.toggle end)
	caret.__scripts.OnClick(caret)
	tick(1)
	assert(textShown("Lost Boots|r$") and textShown("Grateful|r$"), "the zone's quests")
	-- Feats of Strength in subsections
	Journal.OpenAchievement(701)
	tick(1)
	assert(rail("Realm Firsts") and rail("Rare Mounts") and rail("Professions") and textShown("^Realm First! Miner$"), "Feats of Strength subsections")
	-- a Realm First opens its subcategory, and its hover says that everyone earns it; Realm Firsts itself has nothing of its own and shows a bar per subcategory, never what is in them
	assert(JournalCharDB.tofuAchievements.category == 15253, "a Realm First didn't open its subcategory: " .. tostring(JournalCharDB.tofuAchievements.category))
	wipe(tipLines)
	cell("Realm First! Miner").__scripts.OnEnter(cell("Realm First! Miner"))
	assert(table.concat(tipLines, " "):find("early players have no advantage", 1, true), "a Realm First's hover: " .. table.concat(tipLines, " / "))
	local firsts = rail("Realm Firsts")
	firsts.__scripts.OnClick(firsts)
	tick(1)
	assert(JournalCharDB.tofuAchievements.category == 15249 and not cell("Realm First! Miner") and textShown("^|c%x+%d / 3|r | |c%x+%d / 3|r$"), "Realm Firsts lists what is in its subcategories, or has no bars")
	-- the Filter, and OpenAchievement through it
	J.SetFilterShown("achievements", "earned", false)
	Journal.OpenAchievement(6)
	tick(1)
	assert(cell("Level 10") and J.FilterShown("achievements", "earned"), "OpenAchievement didn't open a filtered one")
	-- Back returns to the tab that opened it
	J.OpenSection("pvp", true)
	tick(1)
	Journal.OpenAchievement(7)
	tick(1)
	assert(not block(function (b) return b.text and b.text:find("^Back to") end), "the detail panel has a Back button of its own")
	J.backButton.__scripts.OnClick(J.backButton)
	tick(1)
	assert(J.view.section == "pvp", "Back didn't go back")

	J.OpenSection("statistics", true)
	tick(2)
	assert(textShown("^Total deaths$") and textShown("^7$") and textShown("^1,200$") and textShown("^1,500$"), "statistics columns")
	assert(textShown("^Heavy Runecloth$"), "the leading criterion's name")

	J.OpenSection("titles", true)
	tick(2)
	-- the title in use, the count, and the latest ones first (Loremaster 12/20, Scout 12/19, Private 12/18)
	assert(textShown("^Current title$") and textShown("^None$") and textShown("2 / 3|r | |c%x+1 / 3|r titles earned$"), "the title in use and the count")
	local tiles = {}
	find(function (f) if f.__kind == "Button" and rawget(f, "recent") and f:IsVisible() then table.insert(tiles, f.recent.name) end end)
	assert(#tiles == 3, "recent titles: " .. table.concat(tiles, ", "))
	do
	-- one table: a row per title, a heading for each category; the page opens on All titles
	local function titleRow(name) return find(function (f) return f.__kind == "Button" and rawget(f, "wear") and f.entry and f.entry.text == name and f:IsVisible() end) end
	local function heads() local out = {} find(function (f) if f.__kind == "Button" and rawget(f, "wear") and type(rawget(f, "heading")) == "table" and f:IsVisible() then table.insert(out, f.heading.name) end end) return table.concat(out, ", ") end
	local function names() local out = {} find(function (f) if f.__kind == "Button" and rawget(f, "wear") and f.entry and f:IsVisible() then table.insert(out, f.entry.short) end end) return table.concat(out, ", ") end
	local function head(key) return find(function (f) return f.__kind == "Button" and rawget(f, "column") and f.column.key == key and f:IsVisible() end) end
	local function click(f) assert(f, "nothing to click").__scripts.OnClick(f) tick(1) end
	assert(rail("All titles") and rail("Realm Firsts").progress:IsShown() and rail("Realm Firsts").shownIcon and not rail("Honor Ranks"), "the sidebar's rows")
	assert(heads() == "Player vs. Player, Realm Firsts, Quests and Exploration, Unobtainable", "the headings: " .. heads())
	assert(titleRow("Tester the Dreamwalker").desc.__text:find("^Realm First! Miner") and titleRow("Private Tester").cells.points.__text == "15" and titleRow("Scout Tester").cells.points.__text == "-", "a row's source and points")
	assert(titleRow("Loremaster Tester").cells.first.__text ~= "-" and titleRow("Gladiator Tester").cells.first.__text == "-", "who had it first")
	-- a column sorts everything and takes the headings away; the sidebar brings them back
	click(head("date"))
	assert(heads() == "" and names():find("^Loremaster, Scout, Private"), "sorted by date: " .. names())
	click(head("date"))
	assert(names():find("^Private, Scout, Loremaster"), "the other way: " .. names())
	click(head("points"))
	assert(names():find("^Private"), "by points: " .. names())
	click(rail("All titles"))
	assert(heads():find("^Player vs"), "All titles without its headings")
	-- a heading closes and opens
	local bar = find(function (f) return f.__kind == "Button" and rawget(f, "wear") and type(rawget(f, "heading")) == "table" and f.heading.name == "Player vs. Player" and f:IsVisible() end)
	click(bar)
	assert(not titleRow("Private Tester") and titleRow("Loremaster Tester"), "a closed heading")
	click(find(function (f) return f.__kind == "Button" and rawget(f, "wear") and type(rawget(f, "heading")) == "table" and f.heading.name == "Player vs. Player" and f:IsVisible() end))
	-- one category alone, with its subcategories as headings
	click(rail("Player vs. Player"))
	assert(heads() == "Honor Ranks" and titleRow("Scout Tester") and not titleRow("Loremaster Tester"), "a category with subcategories: " .. heads())
	click(rail("Unobtainable"))
	assert(heads() == "" and titleRow("Gladiator Tester") and not titleRow("Loremaster Tester"), "a category alone")
	J.SetMasterView("C")
	tick(1)
	assert(not rail("Realm Firsts"), "a druid's title in the character view")
	J.SetMasterView("E")
	click(rail("Honor Ranks") or rail("All titles"))
	-- the box puts a title on and takes it off; a title this character lacks has none
	assert(not titleRow("Scout Tester").wear:IsShown() and titleRow("Private Tester").wear:IsShown() and not titleRow("Private Tester").worn:IsShown(), "the boxes")
	click(titleRow("Private Tester").wear)
	assert(title == 1 and textShown("^Private Tester$") and titleRow("Private Tester").worn:IsShown() and titleRow("Private Tester").wear:GetChecked() and not buttonShown("Remove"), "putting a title on")
	click(titleRow("Private Tester").wear)
	tick(4)
	assert(title == -1 and textShown("^None$") and not titleRow("Private Tester").worn:IsShown(), "taking a title off")
	-- the star: Favorites is the first category while there is one, with what anybody on the account has
	assert(not rail("Favorites") and titleRow("Scout Tester").star:IsShown() and not titleRow("Gladiator Tester").star:IsShown(), "the stars")
	click(titleRow("Loremaster Tester").star)
	assert(JournalDB.pins.titles[125] and titleRow("Loremaster Tester").star.on and rail("Favorites"), "a favorite")
	click(rail("Favorites"))
	assert(names() == "Loremaster" and heads() == "", "the category Favorites: " .. names())
	JournalFrame:Hide()
	JournalFrame:Show()
	J.OpenSection("titles", true)
	tick(1)
	assert(heads():find("^Player vs") and rail("Favorites"), "with a favorite the page still opens on All titles: " .. heads())
	click(rail("Favorites"))
	click(titleRow("Loremaster Tester").star)
	assert(not rail("Favorites") and titleRow("Private Tester") and not titleRow("Loremaster Tester").star.on, "the last favorite taken out")
	-- a click on a row opens where it comes from: an honor rank's is the achievement for holding it
	click(titleRow("Private Tester"))
	assert(J.view.section == "achievements" and textShown("^Reach level 10%.$"), "an honor rank's source")
	J.OpenSection("titles", true)
	tick(1)
	click(titleRow("Loremaster Tester"))
	assert(J.view.section == "achievements" and textShown("^Reach level 10%.$"), "a title's source")
	end

	-- one Filter, in the title bar, on both pages with a list
	for _, key in ipairs({ "achievements", "titles" }) do
		J.OpenSection(key, true)
		tick(1)
		assert(J.filterButton:IsVisible() and J.filterButton:IsEnabled() and #findAll(function (f) return f.__kind == "Button" and f:IsVisible() and f.__text == "Filter" end) == 1, "the Filter of " .. key)
	end

	-- the challenges and progression board: a table with a cell per class and achievement, and this character's choices
	JournalCharDB.view.section = "progression" -- a choice saved before the two were joined
	J.OpenSection("challenges", true)
	tick(2)
	local function press(f) f.__scripts.OnClick(f) end
	local function cellOf(class, name) return find(function (f) return f.__kind == "Button" and rawget(f, "standings") and f.col.name == name and f.__parent.class == class and f:IsVisible() end) end
	local function mark(class, name)
		local m = cellOf(class, name)
		local text = tostring(m.text:GetText())
		assert(m.back:IsShown() == (m.check:IsShown() or text ~= "-" and text ~= "X" and text ~= ""), "a cell done or in progress is shaded, and no other: " .. text)
		return m.check:IsShown() and "check" or tostring(m.text:GetText())
	end
	local function pick(name) return find(function (f) return f.__kind == "Button" and rawget(f, "pick") and f.pick.name == name and f:IsVisible() end) end
	-- A hover's lines as one text.
	local function hover(f)
		local lines, line, double = {}, GameTooltip.AddLine, GameTooltip.AddDoubleLine
		GameTooltip.AddLine = function (_, text) table.insert(lines, tostring(text)) end
		GameTooltip.AddDoubleLine = function (_, a, b) table.insert(lines, a .. " = " .. b) end
		f.__scripts.OnEnter(f)
		GameTooltip.AddLine, GameTooltip.AddDoubleLine = line, double
		return table.concat(lines, "\n")
	end
	assert(not J.filterButton:IsEnabled() and J.ViewsOf("challenges").E and not J.ViewsOf("challenges").C, "the board's Filter and views")
	assert(mark(1, "Hardcore") == "34" and mark(1, "Classic") == "-" and mark(2, "Hardcore") == "check" and mark(2, "Self-Made") == "20" and mark(2, "Classic") == "T1" and mark(2, "Outland") == "-" and mark(2, "Lord of Azeroth") == "1/3" and mark(6, "Classic") == "", "the marks")
	local tip = hover(cellOf(2, "Hardcore"))
	assert(tip:find("Rules & Restrictions\n\226\128\162 Challenge is completed at level 80.\n\226\128\162 Death is permanent.\n \nRewards\n\226\128\162 +7 talent points, title \"the Unfallen\"\n", 1, true) and tip:find("Redemption code: Lil Phylactery", 1, true) and tip:find("Zhaal|r = Completed " .. J.FormatDate(1766016000), 1, true), "a cell's hover: " .. tip)
	assert(hover(cellOf(2, "Classic")):find("1. Molten Core cleared", 1, true) and hover(cellOf(6, "Classic")):find("nothing to earn", 1, true), "an expansion's hover")
	-- the choices: a box on each goal this character doesn't hold, one question for all ticked, and a refusal is said
	assert(pick("Hardcore").status:GetText() == "Level 34" and not pick("Hardcore").box:IsVisible() and pick("Self-Made").box:IsVisible() and pick("Exiled").box:IsVisible() and pick("Progression").box:IsVisible(), "the boxes")
	assert(pick("Hardcore").text:GetText() == "One life. No second chances.", "a row's line: " .. tostring(pick("Hardcore").text:GetText()))
	tip = hover(pick("Exiled"))
	assert(tip:find("No portal will take you there.", 1, true) and tip:find("+1 talent point, title \"the Unwelcome\"\n\226\128\162 Oathkeeper buff", 1, true) and tip:find("This challenge is not enabled for Tester.\nClick to choose it.", 1, true) and not tip:find("Counts toward", 1, true), "a choice's hover: " .. tip)
	assert(pick("Hardcore").back:IsShown() and not pick("Exiled").back:IsShown(), "a taken challenge is shaded, one not taken isn't")
	assert(textShown("^Challenges$") and #pick("Progression").segments.items == 18 and pick("Progression").segments.used == 18 and pick("Progression").name:GetText() == "Progression", "Progression's own card")
	assert(hover(pick("Progression")):find("Witness of the Ages buff", 1, true), "Progression's rewards")
	local function tickBox(name)
		local box = pick(name).box
		box:SetChecked(true)
		box.__scripts.OnClick(box)
	end
	local take = find(function (f) return f.__kind == "Button" and f.__text == "Take" and f:IsVisible() end)
	assert(not take:IsEnabled(), "Take without a tick")
	tickBox("Exiled")
	press(pick("Progression")) -- the card ticks its box, and unticks it
	assert(pick("Progression").box:GetChecked() and pick("Progression").back:IsShown() and J.view.section == "challenges", "a click on a card ticks it")
	press(pick("Progression"))
	assert(not pick("Progression").box:GetChecked() and not pick("Progression").back:IsShown() and take.__text == "Take 1", "a second click unticks it")
	press(pick("Progression"))
	assert(take.__text == "Take 2" and take:IsEnabled(), "Take counts the ticks")
	local ask = function () return find(function (f) return rawget(f, "accept") and rawget(f, "cancel") and f:IsVisible() end) end
	take.__scripts.OnClick(take)
	assert(ask() and ask().text:GetText():find("You are banished from GM Island. No portal will take you there.", 1, true) and ask().text:GetText():find("The world opens up", 1, true) and not ask().text:GetText():find("Self-Made", 1, true), "the question names what is ticked, with its full rules")
	ask().cancel.__scripts.OnClick(ask().cancel)
	assert(not ask() and pick("Exiled").status:GetText() == "", "Cancel takes nothing")
	take.__scripts.OnClick(take)
	ask().accept.__scripts.OnClick(ask().accept)
	tick(1)
	assert(UIErrorsFrame.messages[#UIErrorsFrame.messages] == "Progression: Characters past level 1 can't take a challenge.", "the refusal: " .. tostring(UIErrorsFrame.messages[#UIErrorsFrame.messages]))
	assert(pick("Exiled").status:GetText() == "Level 34" and mark(1, "Exiled") == "34" and not pick("Exiled").box:IsVisible() and pick("Exiled").back:IsShown() and not pick("Self-Made").back:IsShown() and pick("Self-Made").status:GetText() == "Not taken" and not pick("Self-Made").box:IsVisible() and not take:IsVisible(), "the board after taking one")
	for _, name in ipairs({ "Hardcore", "Self-Made", "Progression" }) do hover(pick(name)) end
	J.SetMasterView("A")
	tick(1)
	assert(mark(2, "Hardcore") == "-" and mark(2, "Self-Made") == "20", "the Alliance view")
	J.SetMasterView("C")
	tick(1)
	assert(J.ViewFor("challenges") == J.OwnFaction(), "Character shows the character's own faction")
	J.SetMasterView("E")
	tick(1)
	press(cellOf(2, "Hardcore"))
	tick(1)
	assert(J.view.section == "achievements", "a cell doesn't open its achievement")
	J.OpenSection("challenges", true)
	tick(1)
	press(pick("Hardcore").open)
	tick(1)
	assert(J.view.section == "achievements", "a choice's icon doesn't open its achievement")
	J.OpenSection("challenges", true)
	tick(1)
	press(pick("Hardcore"))
	tick(1)
	assert(J.view.section == "achievements", "a choice doesn't open its achievement")
	J.OpenSection("challenges", true)
	tick(1)
	for _, n in ipairs(names) do _G[n] = saved[n] or nil end
	backgroundProgress = false
end)

step("Accomplishments: Rewards, the category tree, and Challenges & Progression", function ()
	local names = { "GetAchievementInfo", "GetAchievementCategory", "GetCategoryList", "GetStatisticsCategoryList", "GetCategoryInfo", "GetCategoryNumAchievements", "GetAchievementNumCriteria", "GetAchievementCriteriaInfo" }
	local saved = {}
	for _, n in ipairs(names) do saved[n] = _G[n] or false end
	local client = {
		[6] = { "Level 10", 10, "Reach level 10.", 92, "" }, [2143] = { "Leading the Cavalry", 10, "Obtain 50 mounts.", 92, "Reward: Albino Drake" }, [60007] = { "Warrior at 80", 10, "Reach level 80 as a warrior.", 92, "" },
		[60035] = { "First Stripes", 10, "Be a Sergeant.", 95, "" }, [60036] = { "First Stripes", 10, "Be a Sergeant.", 95, "" }, [60023] = { "The Full Flagg", 10, "Use any 2 of the 3 lists.", 95, "" }, [399] = { "Unsorted PvP", 10, "Fight.", 95, "" }, [60019] = { "Nineteen Flags", 10, "Capture 19 flags.", 14804, "" },
		[60166] = { "Azeroth Reclaimed: Warrior", 10, "Clear Azeroth.", 15207, "" }, [60266] = { "Azeroth Reclaimed: Warrior", 10, "Clear Azeroth.", 15207, "" }, [60176] = { "Azeroth Reclaimed", 50, "Every class.", 15207, "" }, [60276] = { "Azeroth Reclaimed", 50, "Every class.", 15207, "" },
		[60100] = { "The Unfallen: Warrior", 10, "Hardcore.", 15201, "" }, [60299] = { "Making the Impossible Possible", 100, "Everything at once.", 15200, "" },
	}
	local categories = { [92] = { "General", -1 }, [95] = { "Player vs. Player", -1 }, [14804] = { "Warsong Gulch", 95 }, [15200] = { "Challenges & Progression", -1 }, [15201] = { "Hardcore", 15200 }, [15207] = { "Progression", 15200 } }
	local listed = { [15207] = { 60176, 60166 } }
	GetAchievementInfo = function (id, i)
		if i then id = listed[id] and listed[id][i] end
		local a = client[id]
		if a then return id, a[1], a[2], false, nil, nil, nil, a[3], 0, "Interface\\Icons\\A", a[5] end
	end
	GetAchievementCategory = function (id) return client[id] and client[id][4] end
	GetCategoryList = function () return { 92, 95, 14804, 15200, 15201, 15207 } end
	GetStatisticsCategoryList = function () return {} end
	GetCategoryInfo = function (id) return categories[id][1], categories[id][2], 0 end
	GetCategoryNumAchievements = function (id) return listed[id] and #listed[id] or 0 end
	GetAchievementNumCriteria = function (id) return id == 60023 and 3 or 0 end
	GetAchievementCriteriaInfo = function (id, i) return ({ "Scrolls", "Potions", "Runes" })[i], 0, false, 0, 1, "", 0, 0, "", 60022 + i end
	local A = J.Accomplish
	overhaul = {
		ACH = { "6,128,-,0", "2143,128,-,0", "60007,128,-,0", "60035,0,A,0", "60036,0,H,0", "60023,128,-,0", "399,128,-,0", "60019,0,A,0", "60100,8,A,0", "60166,8,A,0", "60266,8,H,0", "60176,8,A,0", "60276,8,H,0", "60299,136,-,0" },
		ACHG = { "C,92,0,1,Achievement_General,General,-", "C,15216,92,1,Ability_Mount_RidingHorse,Mount Collection,-", "C,15219,92,1,INV_Misc_Toy_10,Toys,-", "C,95,0,1,Achievement_BG_winWSG,Player vs. Player,-", "C,14804,95,1,Achievement_BG_winWSG,Warsong Gulch,-", "C,15225,95,1,INV_Crown_02,City Raids and Defense,-", "C,15227,95,1,Achievement_Level_80,Level 19 Bracket,-", "C,15200,0,1,Achievement_Boss_Kiljaedan,Challenges & Progression,-", "C,15201,15200,1,INV_Misc_Bone_HumanSkull_01,Hardcore,-", "C,15207,15200,1,Achievement_Boss_LichKing,Progression,-", "P,15216,2143,2143", "P,15216,60007,60007", "P,15225,60035,60036", "P,15227,399,399", "P,15227,60023,60023" },
		ACHT = { "60035,60036", "60166,60266", "60176,60276" }, ACHN = {}, ACHP = { "60023,N,2,3,1,1,1,0,0,1,1,1,0,1" }, ACHA = { "60266,0,0,2,1766016000,0", "60276,0,0,2,1766016000,0" },
		ACHW = { "60023,0,U,16060023,1,1,Some Creature,No fixed spawn: summoned or scripted,-", "60024,0,U,16060024,1,0,-,No fixed spawn: summoned or scripted,-", "60025,0,U,639,1,1,Edwin,Westfall,-" }, ACHC = { "60023,1,0,0,0,0" },
	}
	J.SetMasterView("E")
	J.ShowAll("achievements", {})
	J.Fire("CACHE_RESET")
	JournalDB.cache.accomplishments = nil
	Journal.OpenAchievement(2143)
	tick(2)
	local function rail(name) return find(function (f) return f.__kind == "Button" and rawget(f, "category") and f.category.name == name and f:IsVisible() end) end
	local function cells(name) local n, last = 0, nil find(function (f) if f.__kind == "Button" and rawget(f, "spec") and f.spec.name == name and f:IsVisible() then n, last = n + 1, f end end) return n, last end
	local function row(test) return find(function (f) return rawget(f, "block") and f.block.kind == "row" and f:IsVisible() and test(f.block) end) end
	local function press(f) f.__scripts.OnClick(f) tick(1) end

	-- an older server doesn't know the command: the client's own text, in the same section
	assert(A.RewardOf(2143) == nil and textShown("^Rewards$") and textShown("^Reward: Albino Drake$"), "the client's reward text")
	Journal.OpenAchievement(6)
	tick(1)
	assert(not textShown("^Rewards$"), "Rewards without a reward")

	-- the server's: a title and an item, each a row
	tick(33) -- the unanswered request is dropped
	overhaul.ACHI = { "2143,44178,4,0,Reins of the Albino Drake,-", "60299,402569,5,187,Crown%2C Ruined,%25s%2C Emperor of the Great Beyond,0,-,701001x1+54218x10", "60100,0,0,0,-,-,900084,Oathkeeper,-" }
	J.Fire("CACHE_RESET")
	Journal.OpenAchievement(60299)
	tick(2)
	assert(textShown("^Rewards$") and textShown("^Tester, Emperor of the Great Beyond$"), "the title's row")
	local item = row(function (b) return b.item == 402569 end)
	assert(item and item.block.icon and item.check:GetTexture() == item.block.icon and item.text:GetText():find("Crown, Ruined", 1, true), "the item's row")
	local boxes = row(function (b) return b.item == 54218 end)
	assert(boxes and boxes.text:GetText():find(" x 10", 1, true) and row(function (b) return b.item == 701001 end) and not row(function (b) return b.note == "Permanent buff" end), "the letter's other items")
	item.__scripts.OnEnter(item)
	assert(tipLines[#tipLines] == "Sent by mail", "the mail line: " .. tostring(tipLines[#tipLines]))
	inserted = nil
	modified.CHATLINK = true
	item.__scripts.OnClick(item)
	modified.CHATLINK = nil
	assert(inserted and inserted:find("item:402569"), "a click didn't link the item")
	Journal.OpenAchievement(2143)
	tick(1)
	item = row(function (b) return b.item == 44178 end)
	item.__scripts.OnEnter(item)
	assert(tipLines[#tipLines] == "Sent by mail" and not textShown("^Reward: Albino Drake$") and not row(function (b) return b.tip == "Title reward." end), "an item alone")

	-- General lists only its own; a mount count opens its subcategory, and an empty one (Toys) is left out
	assert(JournalCharDB.tofuAchievements.category == 15216 and rail("Mount Collection").shownIcon and rail("Mount Collection").progress:IsShown() and not rail("Toys"), "General's subcategories")
	press(rail("General"))
	assert(cells("Level 10") == 1 and cells("Leading the Cavalry") == 0 and rail("General").category.total == 6 and textShown("^|c%x+0 / 1|r | |c%x+0 / 1|r$"), "General's own list and its count")
	-- a subcategory with one achievement, both factions' versions of one included, folds into its parent
	press(rail("Player vs. Player"))
	assert(rail("Level 19 Bracket") and not rail("Warsong Gulch") and not rail("City Raids and Defense"), "PvP's subcategories")
	assert(cells("First Stripes") == 1 and cells("Nineteen Flags") == 1 and cells("Unsorted PvP") == 0, "PvP's own list")
	-- a faction pair counts once each, one both can earn once for each faction
	assert(rail("Level 19 Bracket").category.total == 4 and rail("Player vs. Player").category.total == 7 and textShown("^|c%x+0 / 1|r | |c%x+0 / 2|r$"), "PvP's totals: " .. rail("Player vs. Player").category.total)
	Journal.OpenAchievement(60019)
	tick(1)
	assert(cells("Nineteen Flags") == 1 and JournalCharDB.tofuAchievements.category == 95, "one whose subcategory folded opens in its parent")

	-- Challenges & Progression
	press(rail("Challenges & Progression"))
	assert(cells("Making the Impossible Possible") == 1 and cells("The Unfallen: Warrior") == 1 and not rail("Hardcore") and rail("Progression").shownIcon ~= rail("Challenges & Progression").shownIcon, "the category and its icons")
	assert(rail("Challenges & Progression").category.total == 7 and rail("Challenges & Progression").category.done == 2, "its totals")
	press(rail("Progression"))
	local n, card = cells("Azeroth Reclaimed: Warrior")
	local m, meta = cells("Azeroth Reclaimed")
	assert(n == 1 and m == 1 and card.spec.state == "started" and meta.spec.points == 50 and not A.byId[60166].scope, "a class goal and the goal's own, each one card for both factions")
	assert(textShown("^|c%x+60|r\n|c%x+0|r$"), "points: the Horde's 10 and 50, the Alliance's none")
	Journal.OpenAchievement(60166)
	tick(1)
	local footer = find(function (f) return rawget(f, "tip") == "Achievement ID: Tofu Worldview" end)
	assert(footer and textShown("^60166$"), "the ID's hover")

	-- the board counts them, and a goal opens the class's own achievement
	J.OpenSection("challenges", true)
	tick(1)
	assert(subLabel("Challenges & Progression") == "Challenges & Progression (2/3, 66% | 0/4, 0%)", "the board's label: " .. subLabel("Challenges"))
	local function boardCell(class, name) return find(function (f) return f.__kind == "Button" and rawget(f, "standings") and f.col.name == name and f.__parent.class == class and f:IsVisible() end) end
	local metas = findAll(function (f) return f.__kind == "Button" and rawget(f, "count") and rawget(f, "frame") and f.col.name == "Classic" and f:IsVisible() end)
	assert(#metas == 2 and metas[1].count:GetText() == "0/9", "a total for each faction, without death knights")
	for _, f in ipairs(findAll(function (f) return f.__kind == "Button" and rawget(f, "tip") and rawget(f, "click") and f:IsVisible() end)) do if type(f.tip) == "function" then f.__scripts.OnEnter(f) end end
	press(boardCell(1, "Hardcore"))
	tick(1)
	assert(textShown("^60100$") and row(function (b) return b.note == "Permanent buff" end), "the warrior's Hardcore achievement and its buff")

	-- the list under a status buff, from the server
	local aura = UnitAura
	UnitAura = function () return "Oathbound", nil, "icon", 0, nil, 0, 0, "player", nil, nil, 900080 end
	local guidOf = UnitGUID
	UnitGUID = function () return "0x0000000000000001" end
	wipe(tipLines)
	GameTooltip:SetUnitAura("player", 1, "HELPFUL")
	tick(1)
	wipe(tipLines)
	GameTooltip:SetUnitAura("player", 1, "HELPFUL")
	assert(tipLines[1] == " " and tipLines[2] == "Hardcore" and tipLines[3] == "Progression: Molten Core (stage 0)", "Oathbound's list: " .. tostring(tipLines[2]))
	UnitAura, UnitGUID = aura, guidOf

	overhaul = nil
	J.Fire("CACHE_RESET")
	JournalDB.cache.accomplishments = nil
	for _, name in ipairs(names) do _G[name] = saved[name] or nil end
	JournalCharDB.tofuAchievements.category = nil
end)

step("sub-tab labels and averaged titles fill in when a top tab opens", function ()
	backgroundProgress, ownedByHorde = true, true
	J.Fire("CACHE_RESET")
	J.OpenSection("dungeons", true)
	tick(1)
	J.OpenSection("explore", true)
	tick(12) -- each faction's counts are asked one at a time
	assert(subLabel("Exploration"):find("^Exploration %(4/%d+, %d+%%%)$"), "Exploration's own label: " .. subLabel("Exploration"))
	assert(subLabel("Quests"):find("^Quests %(%d+%% | %d+%%%)$") and subLabel("Rares"):find("^Rares %(50%%%)$") and subLabel("Critters"):find("^Critters %(50%%%)$") and subLabel("Elite & World Bosses"):find("^Elite & World Bosses %(25%%%)$") and subLabel("Library"):find("^Library %(%d+%%%)$"),
		"World's other labels: " .. table.concat({ subLabel("Quests"), subLabel("Rares"), subLabel("Critters"), subLabel("Elite & World Bosses"), subLabel("Library") }, "; "))
	assert(JournalFrame.title:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):find("^PvE: World %(%d+%.%d%% | %d+%.%d%%%)$"), "World's title: " .. tostring(JournalFrame.title:GetText()))
	J.OpenSection("mounts", true)
	tick(4)
	local one = " %(%d+%%%)$"
	assert(subLabel("Mounts"):find("^Mounts %(%d/%d, %d+%%%)$"), "Mounts, one count for the account: " .. subLabel("Mounts"))
	for _, name in ipairs({ "Pets", "Toys", "Consumables", "Gear Vault" }) do assert(subLabel(name):find("^" .. name .. one), "Collections' label: " .. subLabel(name)) end
	assert(JournalFrame.title:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):find("^Collections %(%d+%.%d%%%)$"), "Collections' title: " .. tostring(JournalFrame.title:GetText()))
	J.OpenSection("professions", true)
	tick(2)
	assert(subLabel("Primary") ~= "not shown", "Primary isn't shown") -- its count is professions_test.lua's
	-- the page's own count and the one worked out without it agree
	for _, kind in ipairs({ "mounts", "pets", "toys", "consumables", "appearance", "curiosities", "fish" }) do
		J.LoadCatalog(kind, function (catalog)
			local have, total = J.CollectionCount(kind, catalog)
			local _, have2, total2 = J.FilteredEntries(kind, catalog, "")
			assert(have == have2 and total == total2, kind .. ": " .. have .. "/" .. total .. " against " .. have2 .. "/" .. total2)
		end)
		tick(0.5)
	end
	J.OpenSection("dungeons", true)
	J.searchBox:SetText("")
	J.searchBox.__scripts.OnTextChanged(J.searchBox)
	tick(0.5)
	assert(subLabel("Dungeons & Raids") == "Dungeons & Raids (5/7, 71%)", "bosses defeated: " .. subLabel("Dungeons & Raids"))
	assert(JournalFrame.title:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") == "PvE: Dungeons & Raids (71.4%)", "PvE's title: " .. tostring(JournalFrame.title:GetText()))
	assert(textShown("^|cffffffff2/2|r$") and textShown("^|cffffffff2/3|r$"), "a dungeon's own count, and one with a fight that needs both factions")
	assert(J.BossDefeated({ id = 18 }, { key = 1 }, "E") and not J.BossDefeated({ id = 18 }, { key = 0 }, "E") and J.BossDefeated({ id = 18 }, { key = 0 }, "H") and J.BossTwoSided({ id = 18 }, { key = 0 }), "a fight with a version for each faction")
	J.SetMasterView("H")
	tick(1)
	assert(subLabel("Dungeons & Raids") == "Dungeons & Raids (4/7, 57%)" and textShown("^|cffff5a4a3/3|r$"), "the Horde view: " .. subLabel("Dungeons & Raids"))
	J.SetMasterView("E")
	ownedByHorde = false
	backgroundProgress = false
end)

step("every label fills in after login without a click, and the last ones show at once", function ()
	backgroundProgress = true
	JournalFrame:Hide()
	tick(31) -- what opening a tab asked for less than 30 seconds ago isn't asked again
	JournalCharDB.counts = nil
	J.Fire("MASTER_VIEW", "E") -- nothing kept: no label
	J.FillProgress(true, 0)
	tick(90)
	local kept = JournalCharDB.counts.E
	for _, key in ipairs({ "titles", "quests" }) do
		assert(kept[key] and kept[key].sides and kept[key].sides.H and kept[key].sides.A, key .. " has no split though no tab was opened")
	end
	for _, key in ipairs({ "explore", "rares", "library", "dungeons", "mounts", "pets", "toys", "consumables", "gear" }) do
		assert(kept[key] and not kept[key].sides, key .. " is one shared count")
	end
	assert(JournalCharDB.counts.H.quests.total == kept.quests.sides.H.total, "what the account view learned of Horde isn't kept for its view")
	-- A new session: the labels are there before any answer.
	J.Fire("LOGIN")
	J.OpenSection("mounts", true)
	assert(subLabel("Pets"):find("^Pets %(%d+%%%)$"), "the kept label: " .. subLabel("Pets"))
	tick(1)
	backgroundProgress = false
	J.FillProgress(false, 0)
	tick(90)
end)

-- Tofu (Shell S1, S5): eight top tabs along the bottom, each top tab's sections as sub-tabs under the title, the last sub-tab remembered per top tab; and the shared lock helpers.
step("two-level tabs", function ()
	local tops = {}
	for _, t in ipairs(J.TopTabs()) do tops[t.key] = t end
	assert(tops.pve and tops.pve.shown and table.concat(tops.pve.subs, ",") == "dungeons,emblems", "PvE's sub-tabs")
	assert(tops.achievements and tops.achievements.name == "Accomplishments" and table.concat(tops.achievements.subs, ",") == "achievements,titles,challenges,statistics", "Accomplishments' sub-tabs")
	assert(tops.world and table.concat(tops.world.subs, ",") == "explore,quests,reputations,library,rares,critters,bosses,events", "World's sub-tabs")
	assert(tops.collections and tops.collections.subs[1] == "mounts" and tops.collections.subs[3] == "stable" and tops.collections.subs[4] == "toys", "Collections doesn't hold Mounts, Pets, Stable, Toys")
	assert(tops.character and tops.character.name == "Character" and table.concat(tops.character.subs, ",") == "trygear,charpet,stats,companions,spells,talents,group,guild,services,who", "Character's sub-tabs")
	local infoSubs = table.concat(tops.info and tops.info.subs or {}, ",")
	assert(infoSubs:match("directory,beasts$"), "an unmapped tab didn't land last under Info: " .. infoSubs)
	assert(J.tabLog and J.tabLog[1]:match("beasts"), "no log line for the unmapped tab")
	J.OpenSection("mounts", true)
	tick(0.5)
	local function subShown(text)
		return find(function (f) return f.__kind == "Button" and f.__parent == J.subBar and f.__text and f.__text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub(" %(.*$", "") == text and f:IsVisible() end)
	end
	assert(subShown("Mounts") and subShown("Pets") and subShown("Stable") and subShown("Toys"), "Collections' sub-tabs not shown")
	assert(not subShown("Dungeons & Raids"), "PvE's sub-tabs shown under Collections")
	J.OpenSection("raids", true)
	tick(0.5)
	assert(J.view.section == "dungeons" and subShown("Dungeons & Raids") and not subShown("Dungeon Finder") and not subShown("Mounts"), "PvE's sub-tabs not shown, or the old key of Raids")
	J.OpenSection("lfd", true)
	tick(0.5)
	J.OpenSection("pets", true)
	tick(0.5)
	assert(J.OpenTop("pve") and J.view.section == "dungeons" and J.view.page == "finder", "PvE didn't reopen on the Dungeon Finder's view")
	tick(0.5)
	assert(J.OpenTop("collections") and J.view.section == "pets", "Collections didn't reopen on Pets")
	assert(JournalCharDB.view.lastSub.pve == "dungeons", "last sub-tab not saved per character")
	assert(J.TopTabOf("dungeons") == "pve" and J.TopTabOf("achievements") == "achievements" and J.TopTabOf("nope") == "info", "TopTabOf")
	-- lock helpers: the test server's stage is 3
	assert(not J.StageLocked(3) and J.StageLocked(8) and not J.StageLocked(0), "StageLocked")
	assert(J.LockLine(9) == "Advance to progression stage 9/18 (Serpentshrine Cavern and Tempest Keep) to unlock." and J.EraName(13) == "Wrath of the Lich King", "LockLine")
	local host = CreateFrame("Button", nil, UIParent)
	local fs = host:CreateFontString()
	J.SetLocked(host, true, { texts = { fs } })
	assert(host.tofuLock and host.tofuLock:IsShown() and host.tofuLocked, "padlock not shown")
	J.SetLocked(host, false, { texts = { fs } })
	assert(not host.tofuLock:IsShown() and not host.tofuLocked, "padlock not hidden")
	local list = { { era = 3 }, { era = 9 }, {} }
	assert(#J.FilterLocked(list, "smoke") == 3, "Hide locked on by default")
	J.SetHideLocked("smoke", true)
	assert(J.HideLocked("smoke") and #J.FilterLocked(list, "smoke") == 2, "Hide locked didn't hide the stage 9 entry")
	J.HideLockedMenuItem("smoke").func()
	assert(not J.HideLocked("smoke"), "the menu entry didn't turn it off")
	J.OpenSection("dungeons", true)
	tick(0.5)
end)

step("account-wide display", function ()
	date = date or os.date
	-- the test server's stage is 3; the player is an Alliance warrior
	local here = { era = 1, doneHere = true, first = { guid = 1, date = 1766102400, name = "Smokey" } }
	local acct = { era = 2, first = { guid = 2, date = 0, name = "Alty" } }
	local open = { era = 3 }
	local locked = { era = 9 }
	local doneLocked = { era = 12, first = { guid = 2, date = 1766102400, name = "Alty" } }
	local horde = { era = 1, faction = "H" }
	local mage = { era = 1, classMask = 128 }
	assert(J.DoneState(here) == "here" and J.DoneState(acct) == "account" and J.DoneState(open) == nil and J.DoneState(locked) == "locked" and J.DoneState(doneLocked) == "account", "DoneState")
	assert(J.DoneButLocked(doneLocked) and not J.DoneButLocked(here) and not J.DoneButLocked(locked), "DoneButLocked")
	local host = CreateFrame("Button", nil, UIParent)
	assert(J.ApplyDoneLook(host, locked) == "locked" and host.tofuLocked, "locked entry not grayed")
	assert(J.ApplyDoneLook(host, doneLocked) == "account" and not host.tofuLocked, "done-but-locked entry grayed")
	assert(J.OtherTag(horde) == "Horde" and J.OtherTag(mage) == "Mage" and J.OtherTag(here) == nil and J.OtherTag({ faction = "H", classMask = 128 }) == "Horde, Mage", "OtherTag")
	assert(J.OtherTag({ classMask = 1 }) == nil, "own class tagged")
	assert(J.TIER_NAMES[13] == "Naxxramas, Eye of Eternity, and Obsidian Sanctum" and J.TIER_NAMES[18] == "Ruby Sanctum" and J.TIER_NAMES[0] == "Classic", "TIER_NAMES")
	GameTooltip:ClearLines()
	local before = #tipLines
	J.AddAccountLines(GameTooltip, doneLocked)
	J.AddAccountLines(GameTooltip, acct)
	local got = table.concat(tipLines, "|", before + 1)
	assert(got:find("First done %d%d/%d%d/%d%d by Alty") and got:find("Advance to progression stage 12/18 %(Sunwell Plateau%) to unlock.") and got:find("Done by Alty", 1, true) and not got:find("First done by", 1, true), "tooltip lines: " .. got)
	local all = { here, acct, open, locked, doneLocked, horde, mage }
	local c = J.CountDone(all)
	assert(c.account == 3 and c.total == 7 and c.here == 1 and c.hereTotal == 5, "CountDone")
	assert(J.TotalsText(c) == "Account 3/7 - This character 1/5", "TotalsText")
	local scope = "smokeacct"
	local missed = { era = 1, missed = true }
	local cats = J.FilterCategories({ { key = "missed", text = "No longer available", test = function (e) return e.missed end } })
	table.insert(all, missed)
	assert(#J.FilterEntries(all, scope, cats) == 8, "Show all by default")
	J.SetFilterShown(scope, "missed", false)
	J.SetFilterShown(scope, "doneHere", false)
	assert(#J.FilterEntries(all, scope, cats) == 6, "filters didn't hide")
	assert(not J.HideLocked(scope), "locked hidden")
	J.SetHideLocked(scope, true)
	assert(not J.FilterShown(scope, "locked") and #J.FilterEntries(all, scope, cats) == 5, "Hide locked not the locked category")
	J.ShowAll(scope, cats)
	assert(#J.FilterEntries(all, scope, cats) == 8 and not J.HideLocked(scope), "Show all didn't show all")
	JournalCharDB.hideLocked = { old = true }
	assert(J.HideLocked("old") and not J.FilterShown("old", "locked"), "old Hide locked setting lost")
	J.SetHideLocked("old", false)
	assert(not J.HideLocked("old") and JournalCharDB.hideLocked.old == nil, "old setting not cleared")
end)

step("the Filter button: one spot, each page's own menu, views, and restriction marks", function ()
	local fb = J.filterButton
	local function check(text)
		return find(function (f) return f.__kind == "CheckButton" and f.__parent == J.filterMenu and f.label and f.label.__text == text and f:IsVisible() end)
	end
	local function click(cb) cb:SetChecked(not cb:GetChecked()) cb.__scripts.OnClick(cb) end
	-- A page with none is grayed, one that still draws its own has only that one.
	J.OpenSection("talents", true)
	tick(0.5)
	assert(fb:IsVisible() and not fb:IsEnabled(), "Filter not grayed on a page without one")
	fb.__scripts.OnClick(fb)
	assert(not J.filterMenu:IsShown(), "a grayed Filter opened")
	J.OpenSection("quests", true)
	tick(0.5)
	for _, key in ipairs({ "quests", "mounts", "pets", "toys", "consumables", "appearance", "gear", "professions", "explore", "rares", "critters", "bosses", "library", "pvpbounty" }) do
		J.OpenSection(key, true)
		tick(0.5)
		assert(fb:IsVisible() and fb:IsEnabled() and fb:GetText() == "Filter", "no Filter on " .. key)
		assert(#findAll(function (f) return f.__kind == "Button" and f:IsVisible() and f.__text == "Filter" end) == 1, "a second Filter on " .. key)
		fb.__scripts.OnClick(fb)
		assert(J.filterMenu:IsShown() and #findAll(function (f) return f.__kind == "CheckButton" and f.__parent == J.filterMenu and f:IsVisible() end) >= 3, "the menu of " .. key)
		for _, word in ipairs({ "Horde", "Alliance", "My class", "Other faction" }) do assert(not check(word), key .. " filters by " .. word) end
		J.OpenSection("dungeons", true)
		assert(not J.filterMenu:IsShown(), "the menu stayed open on another page")
	end
	-- Ticks, the label, Show all, Reset to default, Shift-click.
	J.OpenSection("mounts", true)
	tick(0.5)
	fb.__scripts.OnClick(fb)
	assert(check("Unobtainable"):GetChecked() and check("Collected"):GetChecked() and check("Flying"), "the mounts menu's defaults")
	assert(check("Vendor") and not check("Guild Vendor"), "sources no mount has are offered, or one it has is not")
	click(check("Collected"))
	assert(fb:GetText():find("on") and not textShown("^Black Stallion$"), "Collected didn't untick")
	buttonShown("Show all").__scripts.OnClick()
	assert(check("Unobtainable"):GetChecked() and check("Collected"):GetChecked() and fb:GetText() == "Filter", "Show all")
	buttonShown("Reset to default").__scripts.OnClick()
	assert(check("Unobtainable"):GetChecked() and fb:GetText() == "Filter" and next(JournalCharDB.filters.mounts) == nil, "Reset to default")
	modified.SHIFT = true
	click(check("Flying"))
	assert(check("Flying"):GetChecked() and not check("Ground"):GetChecked() and check("Collected"):GetChecked(), "Shift-click: only this one of its section")
	click(check("Flying"))
	assert(check("Flying"):GetChecked(), "Shift-click on the only one unticked it")
	modified.SHIFT = nil
	buttonShown("Reset to default").__scripts.OnClick()
	J.frame:Hide()
	J.filterMenu.__scripts.OnHide(J.filterMenu) -- the client runs it when the window hides
	J.frame:Show()
	assert(not J.filterMenu:IsShown(), "the menu came back with the window")
	-- Gear: the views list, the count is over the view whatever the filter hides, and the marks name faction and class.
	J.OpenSection("gear", true)
	tick(0.5)
	local function classes() return #findAll(function (f) return f.__kind == "Button" and rawget(f, "entry") and rawget(f, "desc") and f:IsVisible() end) end
	assert(textShown("^Battlegear of Might$") and classes() == 3 and railRow("R").category.done == 1 and railRow("R").category.total == 5, "the Armory on Account")
	J.SetMasterView("A")
	assert(classes() == 2 and railRow("R").category.total == 4, "the Armory on Alliance")
	J.SetMasterView("C")
	assert(textShown("^Battlegear of Might$") and classes() == 1 and railRow("R").category.total == 2, "the Armory on Character")
	J.SetFilterShown("gear", "complete", false)
	assert(not textShown("^Battlegear of Might$") and railRow("R").category.total == 2 and textShown("^Tier 2$") and not textShown("^Tier 1$"), "the Armory's Complete")
	J.SetMasterView("E")
	local gearBox = find(isSearch)
	gearBox:SetText("wrath")
	tick(0.5)
	assert(textShown("^Battlegear of Wrath$"), "a search doesn't look through every group")
	gearBox:SetText("")
	tick(0.5)
	J.SetFilterShown("gear", "locked", false)
	assert(not textShown("^Tier 5$"), "the Armory's Locked")
	J.ResetFilters("gear")
	-- Rares, Critters, Elite & World Bosses: a page each, from the continents; Collected and Not collected on Critters; a world boss once, whoever killed it.
	J.OpenSection("rares", true)
	tick(0.5)
	fb.__scripts.OnClick(fb)
	assert(check("Killed") and not check("Collected"), "Critters' filters outside Critters")
	J.filterMenu:Hide()
	local slark, digger = 20000519, 20001424
	assert(railRow("R:Eastern Kingdoms").category.total == 2 and railRow("g1") and not railRow("g2") and not railRow("R:Kalimdor"), "Rares' sidebar, and the first zone opened")
	assert(railRow(slark) and railRow(digger) and buttonShown("Overview"), "Rares' rows, and the first one's page")
	J.SetFilterShown("rares", "killed", false)
	assert(not railRow(slark) and railRow(digger), "Rares' Killed")
	J.ResetFilters("rares")
	J.SetFilterShown("rares", "locked", false)
	assert(railRow(slark) and not railRow(digger), "Rares' Locked")
	J.ResetFilters("rares")
	J.OpenSection("critters", true)
	tick(0.5)
	J.SetFilterShown("critters", "collected", false)
	assert(fb:GetText():find("on") and not textShown("^Rabbit$") and textShown("^Deer$"), "Critters' Collected")
	J.ResetFilters("critters")
	J.OpenSection("bosses", true)
	tick(0.5)
	assert(railRow("kindworld").category.done == 2 and railRow("kindworld").category.total == 2 and railRow(40006109) and railRow(40006110), "Elite & World Bosses' sidebar")
	J.SetFilterShown("bosses", "killed", false)
	assert(not textShown("^Azuregos$") and not textShown("^Twice Slain$"), "a boss killed by either faction is Killed")
	J.ResetFilters("bosses")
	railRow(40006109).__scripts.OnClick(railRow(40006109))
	tick(0.5)
	assert(textShown("^By Hordechar") and buttonShown("Overview"), "a killed boss's page")
	-- Professions: a recipe from several sources shows while one is ticked; a locked one the view doesn't know can be hidden.
	local spellInfo = GetSpellInfo
	GetSpellInfo = function (id) local names = { [2330] = "Minor Healing", [2337] = "Lesser Healing", [28590] = "Fel Mana" } if names[id] then return names[id], "", "Interface\\Icons\\X" end return spellInfo(id) end
	J.OpenSection("professions", true)
	tick(0.5)
	assert(textShown("^Minor Healing$") and textShown("^Lesser Healing$") and textShown("^Fel Mana$"), "Professions' list")
	J.SetFilterShown("professions", "vendor", false)
	assert(textShown("^Lesser Healing$") and textShown("^Fel Mana$"), "a recipe hid while one of its sources is ticked")
	J.SetFilterShown("professions", "drop", false)
	assert(textShown("^Lesser Healing$") and not textShown("^Fel Mana$"), "Professions' Drop")
	J.ResetFilters("professions")
	J.SetFilterShown("professions", "known", false)
	assert(not textShown("^Minor Healing$") and textShown("^Fel Mana$"), "Professions' Known")
	J.ResetFilters("professions")
	fb.__scripts.OnClick(fb)
	assert(check("Locked by a later stage"):GetChecked(), "locked recipes aren't listed by default")
	J.filterMenu:Hide()
	J.SetFilterShown("professions", "locked", false)
	assert(textShown("^Minor Healing$") and textShown("^Lesser Healing$") and not textShown("^Fel Mana$"), "Professions' Locked")
	J.ResetFilters("professions")
	GetSpellInfo = spellInfo
	J.OpenSection("mounts", true)
	tick(0.5)
	-- The view decides whose entries are listed.
	local cat
	J.LoadCatalog("mounts", function (c) cat = c end)
	local counts = {}
	for _, v in ipairs({ "E", "H", "A", "C" }) do
		J.SetMasterView(v)
		counts[v] = 0
		for _, e in ipairs(J.FilteredEntries("mounts", cat, "")) do
			assert(v == "E" or v == "H" and e.faction ~= "A" or v ~= "H" and e.faction ~= "H" or e.mine, "view " .. v .. " lists the other faction's")
			counts[v] = counts[v] + 1
		end
	end
	assert(textShown("^Collected: "), "the Character view's count")
	assert(counts.E >= counts.A and counts.E >= counts.H and counts.A >= counts.C, "views")
	J.SetMasterView("E")
	-- A section an entry can be several of (any), a category that starts off, and one that doesn't apply.
	local on = true
	local cats = {
		{ key = "v", section = "Source", any = true, text = "V", test = function (e) return e.v end },
		{ key = "d", section = "Source", any = true, text = "D", test = function (e) return e.d end },
		{ key = "gone", text = "Gone", default = false, test = function (e) return e.gone end },
		{ key = "odd", text = "Odd", when = function () return on end, test = function (e) return e.odd end },
	}
	J.RegisterFilter("smokefilter", cats)
	local list = { { v = true }, { d = true }, { v = true, d = true }, {}, { gone = true }, { odd = true } }
	local function n() return #J.FilterEntries(list, "smokefilter") end
	assert(n() == 5, "a category that starts off shows")
	J.SetFilterShown("smokefilter", "v", false)
	assert(n() == 4, "only the entry with nothing but V should go")
	J.SetFilterShown("smokefilter", "d", false)
	assert(n() == 2, "an entry of no source, or the odd one, went with the sources")
	J.SetFilterShown("smokefilter", "odd", false)
	assert(n() == 1 and #J.FiltersChanged("smokefilter") == 3, "odd shown")
	on = false
	assert(n() == 2 and #J.FiltersChanged("smokefilter") == 2, "a category that doesn't apply still hides")
	local fires = 0
	J.On("FILTER_CHANGED", function (scope) if scope == "smokefilter" then fires = fires + 1 end end)
	J.ShowAll("smokefilter")
	assert(n() == 6 and fires == 1, "Show all: one event for all")
	-- Restrictions: the player is a Human Warrior.
	local function marks(e) local t = {} for _, r in ipairs(J.Restrictions(e)) do table.insert(t, r.text) end return table.concat(t, "|") end
	assert(marks({}) == "" and marks({ faction = "H" }) == "Horde only", "faction mark")
	assert(marks({ raceMask = 690 }) == "Horde only" and marks({ raceMask = 1791 }) == "", "whole-faction race masks")
	assert(marks({ raceMask = 2 }) == "Horde only|Orc only" and marks({ raceMask = 2 + 128 }) == "Horde only|Orc or Troll only|Orc or Troll only", "race marks: " .. marks({ raceMask = 130 }))
	assert(marks({ classMask = 1 }) == "Warrior only" and marks({ classMask = 1535 }) == "", "class marks")
	assert(J.CountIn({ raceMask = 4 }, "C") == 0 and not J.InView({ raceMask = 4 }, "C") and J.InView({ raceMask = 4 }, "A") and not J.InView({ raceMask = 4 }, "H") and J.InView({ raceMask = 1 }, "C"), "race mask in the views")
	assert(J.RestrictionColor({ faction = "H", classMask = 1 }) == 1 and J.RestrictionColor({ classMask = 1 }) == 0.78 and J.RestrictionColor({ classMask = 129 }) == nil, "title colors")
	local host = CreateFrame("Button", nil, UIParent)
	local clicked
	host:SetScript("OnClick", function () clicked = true end)
	local m = J.CreateMarks(host, 16)
	assert(m:SetEntry({ raceMask = 2, classMask = 1 }) == 54 and m:IsShown(), "marks width")
	local icon = find(function (f) return f.__parent == m and f.__kind == "Button" end)
	icon.__scripts.OnEnter(icon)
	assert(tipLines[1] == "Horde only", "mark hover")
	icon.__scripts.OnClick(icon)
	assert(clicked, "a click on a mark isn't a click on its row")
	assert(m:SetEntry({}) == 0 and not m:IsShown(), "marks not cleared")
end)

step("the redirected keys open one page each", function ()
	for key, page in pairs({ achievements = "achievements", pvp = "pvpcombat", lfd = "dungeons", help = "services", reputation = "reputations", social = "guild", raid = "group", who = "who", spells = "spells", talents = "talents", calendar = "events" }) do
		local other = ({ achievements = "titles", pvp = "pvpbg", lfd = "emblems", help = "who", reputation = "rares", social = "who", raid = "guild", who = "rares", spells = "talents", talents = "rares", calendar = "rares" })[key]
		J.OpenSection(other, true)
		tick(0.3)
		local press = _G["JournalTofuRedirect_" .. key].__scripts.OnClick
		press()
		tick(0.3)
		assert(J.frame:IsShown() and J.view.section == page, key .. " from " .. other .. " opened " .. J.view.section)
		press()
		assert(not J.frame:IsShown(), key .. " again didn't close the journal")
		press()
		assert(J.frame:IsShown() and J.view.section == page, key .. " with the journal closed")
		tick(0.3)
	end
end)

step("a key for each tab along the bottom, on the page last shown there", function ()
	local file = assert(io.open(dir .. "/Bindings.xml"))
	local xml = file:read("*a")
	file:close()
	for _, top in ipairs(J.TOP_TABS) do
		local name = "JOURNAL_TAB_" .. top.key:upper()
		assert(_G["BINDING_NAME_" .. name] == "Tab: " .. top.name, "no name for the key of " .. top.key)
		local body = assert(xml:match('<Binding name="' .. name .. '">(.-)</Binding>'), "no key for " .. top.key)
		local second = top.subs[2] == J.SUB_DIVIDER and top.subs[3] or top.subs[2]
		assert(J.OpenSection(second, true), second .. " didn't open")
		tick(0.3)
		local page = J.view.section
		J.OpenSection(top.key == "pvp" and "mounts" or "pvpbg", true)
		tick(0.3)
		assert(load(body))()
		assert(J.frame:IsShown() and J.view.section == page, top.key .. "'s key opened " .. J.view.section)
		assert(load(body))()
		assert(not J.frame:IsShown(), top.key .. "'s key again didn't close the journal")
	end
end)

step("the Journal's own key opens the page last shown, in an instance too, and every key has a page", function ()
	J.OpenSection("library", true) tick(0.3)
	J.frame:Hide()
	local inside, here, asked = IsInInstance, J.Here, false
	IsInInstance = function () return true, "party" end
	J.Here = function () asked = true end
	J.Toggle() tick(0.3)
	assert(J.frame:IsShown() and J.view.section == "library" and not asked, "J opened " .. J.view.section)
	J.Toggle()
	assert(not J.frame:IsShown(), "J again")
	IsInInstance, J.Here = inside, here
	local file = assert(io.open(dir .. "/Bindings.xml"))
	for name in file:read("*a"):gmatch('<Binding name="JOURNAL_([%u_]+)"') do
		local what = name:lower()
		local known = what == "toggle" or what == "back" or what == "forward" or what:find("^tab_") or what == "lore" or what == "currencies" or J.TAB_GROUP[what]
		assert(known and _G["BINDING_NAME_JOURNAL_" .. name], "the key " .. name .. " has no page or no name")
	end
	file:close()
end)

step("the Character key and menu button always open Equipment, and Stock the game's window", function ()
	local pushed, stock, over, enabled = nil, nil, true, 1
	local b, saved = CharacterMicroButton, { ToggleCharacter, CharacterFrame }
	b.IsMouseOver = function () return over end
	b.IsEnabled = function () return enabled end
	ToggleCharacter = function (tab) stock = tab end
	CharacterFrame = { IsShown = function () return false end }
	local function press() b.__scripts.OnMouseDown(b) b.__scripts.OnMouseUp(b) tick(0.3) end
	J.OpenSection("talents", true) tick(0.3)
	J.OpenSection("library", true) tick(0.3)
	press()
	assert(J.frame:IsShown() and J.view.section == "trygear" and not stock, "the button opened " .. J.view.section .. ", " .. tostring(stock))
	press()
	assert(not J.frame:IsShown(), "the button again")
	over = false press() over = true
	assert(not J.frame:IsShown(), "let go beside the button")
	J.TofuRedirectOpen("character") tick(0.3)
	assert(J.view.section == "trygear", "the key")
	assert(Journal.TofuStockWindow("character") and stock == "PaperDollFrame" and not J.frame:IsShown(), "Stock")
	ToggleCharacter, CharacterFrame = unpack(saved)
end)

step("a crafting window opens its profession in the Journal, and the stock one where it should", function ()
	local names = { "GetTradeSkillLine", "IsTradeSkillLinked", "CloseTradeSkill", "TradeSkillFrame_LoadUI", "TradeSkillFrame_Show", "GetSpellInfo" }
	local saved = {}
	for _, n in ipairs(names) do saved[n] = rawget(_G, n) or false end
	local line, linked, stock, closed = nil, nil, 0, 0
	GetTradeSkillLine = function () return line, 1, 75 end
	IsTradeSkillLinked = function () return linked end
	CloseTradeSkill = function () closed = closed + 1 end
	TradeSkillFrame_LoadUI = function () end
	TradeSkillFrame_Show = function () stock = stock + 1 end
	local spells = { [2656] = "Smelting", [2575] = "Mining", [25229] = "Jewelcrafting", [2550] = "Cooking", [53428] = "Runeforging" }
	GetSpellInfo = function (id) return spells[id] or saved.GetSpellInfo and saved.GetSpellInfo(id) end
	local bad
	local function show(name, page)
		line = name
		local before, ended = stock, closed
		fire("TRADE_SKILL_SHOW")
		tick(1)
		local mine = J.frame:IsShown() and J.view.section == page
		if page and not (mine and stock == before and closed == ended + 1) then bad = bad or name .. " didn't open " .. page end
		if not page and not (stock == before + 1 and closed == ended) then bad = bad or tostring(name) .. " didn't open the stock window" end
	end
	J.frame:Hide()
	show("Jewelcrafting", "professions")
	show("Mining", "professions")
	show("Cooking", "profsecondary")
	show("Runeforging", "profother")
	show("Basket Weaving")
	linked = 1
	show("Cooking")
	linked = nil
	J.OpenSection("professions", true)
	tick(1)
	JournalTofuStockSpell.__scripts.PreClick(JournalTofuStockSpell)
	show("Jewelcrafting")
	show("Jewelcrafting", "professions")
	local ready = J.serverReady
	J.serverReady = false
	show("Jewelcrafting")
	J.serverReady = ready
	for _, n in ipairs(names) do _G[n] = saved[n] or nil end
	assert(not bad, bad)
end)

step("the Stock button on every kind of page, and no Open with", function ()
	local names = { "ToggleAchievementFrame", "TogglePVPFrame", "ToggleLFDParentFrame", "ToggleHelpFrame", "ShowUIPanel", "QuestLogFrame" }
	local saved = {}
	for _, n in ipairs(names) do saved[n] = rawget(_G, n) or false end
	local opened
	for i = 1, 4 do _G[names[i]] = function () opened = names[i] end end
	QuestLogFrame = CreateFrame("Frame")
	ShowUIPanel = function (f) opened = f == QuestLogFrame and "QuestLogFrame" or "another window" end
	local results = {}
	for _, page in ipairs({ { "achievements", names[1] }, { "statistics", names[1] }, { "pvp", names[2] }, { "pvpbg", names[2] }, { "lfd", names[3] }, { "services", names[4] }, { "quests", "QuestLogFrame" }, { "dungeons" }, { "library" } }) do
		J.OpenSection(page[1], true)
		tick(0.5)
		opened = nil
		local stock = buttonShown("Stock")
		local enabled = stock and stock:IsEnabled()
		local box = find(function (f) return f.__kind == "CheckButton" and f:IsVisible() and f.label and tostring(f.label.__text):find("^Open ") end) -- "Open with <key>", or "Open from the menu bar" without a key
		if enabled then stock.__scripts.OnClick(stock) end
		table.insert(results, { page[1], page[2], stock, enabled, box, opened, J.frame:IsShown() })
		J.frame:Show()
	end
	for _, n in ipairs(names) do _G[n] = saved[n] or nil end
	for _, x in ipairs(results) do
		assert(x[3], x[1] .. " has no Stock button")
		assert(not x[5], x[1] .. " shows Open with, which the server didn't ask for")
		if x[2] then assert(x[4] and x[6] == x[2] and not x[7], x[1] .. ": Stock opened " .. tostring(x[6])) else assert(not x[4], x[1] .. ": Stock isn't gray where the game has no window") end
	end
	-- a server that lets players choose
	local flags = J.flags
	J.flags = bit.bor(flags, J.HELLO_STOCK_TOGGLE)
	J.OpenSection("dungeons", true)
	J.OpenSection("pvp", true)
	tick(0.5)
	local box = find(function (f) return f.__kind == "CheckButton" and f:IsVisible() and f.label and tostring(f.label.__text):find("^Open ") end)
	J.flags = flags
	J.OpenSection("dungeons", true)
	assert(box, "no Open with where the server lets players choose")
end)

step("Badges & Emblems, Reputations, World Events, and the Compendium open with what the server sends", function ()
	date = date or os.date
	J.SetMasterView("E")
	local function open(key, ...)
		J.OpenSection(key, true)
		tick(2)
		assert(J.view.section == key and not textShown("couldn't be"), key .. " wasn't drawn: " .. tostring((textShown("couldn't be") or {}).__text))
		local page = (find(function (f) return type(rawget(f, "Page")) == "table" and f.Page.key == key end) or {}).Page
		for _, row in ipairs({ ... }) do
			page.OpenRow(row[1])
			tick(1)
			local entry
			for _, e in ipairs(page.entries) do if e.name == row[2] then entry = e end end
			assert(entry, key .. " doesn't list " .. row[2])
			page.Select(entry)
			tick(1)
			assert(plainShown(row[3]), key .. ": " .. row[3] .. " isn't on the card of " .. row[2])
		end
	end
	open("emblems", { "c47241/s11", "Bloodshed Band", "Arcanist Miluria" })
	JournalCharDB.tofuReputations = { sections = true, folds = {} } -- its sections start closed
	open("reputations", { "world/e2", "Cenarion Expedition", "Fedryen Swiftspear" })
	open("events")
	local events = find(function (f) return type(rawget(f, "Page")) == "table" and f.Page.key == "events" end).Page
	local veil = assert(find(function (f) return type(rawget(f, "line")) == "table" and f.line.name == "Winter Veil" and f:IsVisible() end), "the calendar's list has no Winter Veil")
	veil.__scripts.OnClick(veil)
	tick(1)
	assert(events.picked.id == "veil" and plainShown("The Abominable Greench"), "Winter Veil's boss isn't on its card")
	open("profcatalog")
	assert(find(function (f) return f.__kind == "Button" and rawget(f, "compendium") and rawget(f, "entry") and f.entry.name == "Copper Bar" and f:IsVisible() end), "no slot for Copper Bar")
	J.OpenSection("dungeons", true)
	tick(0.5)
end)

step("rewards open their own pages: a mount, a pet, a title, an item without a page, and Honor Rank's", function ()
	local A = J.Accomplish
	local steps = J.HistorySteps()
	overhaul = { ACHI = { "900,5656,3,125,Brown Horse Bridle,Loremaster %25s,0,-,8485x1+90615x1+54218x10" } }
	J.SetMasterView("E")
	J.Fire("CACHE_RESET")
	J.OpenSection("dungeons", true)
	tick(33) -- an unanswered request of an earlier step is dropped
	wipe(steps)
	Journal.OpenAchievement(900)
	tick(2)
	local function row(item) return find(function (f) return rawget(f, "block") and f.block.kind == "row" and f:IsVisible() and (f.block.item == item or item == "title" and tostring(f.block.tip):find("^Title reward")) end) end
	local function hover(item) local f = row(item) assert(f, "no row for " .. item) f.__scripts.OnEnter(f) return tipLines[#tipLines] end
	local function press(item) local f = row(item) f.__scripts.OnClick(f) tick(1) end
	local function back()
		assert(Journal.Back(), "nothing to go back to")
		tick(1)
		assert(J.view.section == "achievements" and textShown("^" .. A.Info(900).name .. "$") and row(5656), "Back didn't return to the achievement")
	end
	-- a mount: its page, in its category, though another category, the view, and the filter hide it
	assert(hover(5656) == "Click to open it in Mounts.", "the mount's hover: " .. tostring(tipLines[#tipLines]))
	JournalCharDB.collectionTree = JournalCharDB.collectionTree or {}
	JournalCharDB.collectionTree.mounts = { S = "S:64-54218" }
	J.SetMasterView("H")
	J.SetFilterShown("mounts", "missing", false)
	press(5656)
	assert(J.view.section == "mounts" and JournalCharDB.collectionSelected.mounts == 458 and textShown("^Brown Horse$"), "the mount")
	J.SetMasterView("E")
	back()
	-- one nothing gives, which the page hides by default
	press(90615)
	assert(J.view.section == "mounts" and JournalCharDB.collectionSelected.mounts == 90615, "the unobtainable mount")
	J.ResetFilters("mounts")
	back()
	assert(hover(8485) == "Click to open it in Pets.", "the pet's hover")
	press(8485)
	assert(J.view.section == "pets" and JournalCharDB.collectionSelected.pets == 10673, "the pet")
	back()
	-- no page: no line, and a click does nothing
	assert(hover(54218) == "Sent by mail", "a box's hover: " .. tostring(tipLines[#tipLines]))
	local n = #steps
	press(54218)
	assert(J.view.section == "achievements" and #steps == n, "a box opened something")
	-- Shift still links
	inserted, modified.CHATLINK = nil, true
	press(5656)
	modified.CHATLINK = nil
	assert(inserted and inserted:find("item:5656") and J.view.section == "achievements", "Shift-click")
	-- a title: its category, though another one, a search, and the filter hide it; the second time the page is built and loaded already
	for _, group in ipairs({ "PH", "X" }) do
		JournalCharDB.tofuTitles = JournalCharDB.tofuTitles or {}
		JournalCharDB.tofuTitles.at = JournalCharDB.tofuTitles.at or {}
		JournalCharDB.tofuTitles.at.category = group
		J.SetFilterShown("titles", "doneAccount", false)
		press("title")
		tick(1)
		local row = find(function (f) return f.__kind == "Button" and rawget(f, "wear") and f.entry and f.entry.short == "Loremaster" and f.selectedBg:IsShown() and f:IsVisible() end)
		assert(J.view.section == "titles" and JournalCharDB.tofuTitles.at.category == "Q" and row, "the title, from " .. group)
		back()
	end
	J.ResetFilters("titles")
	-- Honor Rank's mailed rewards, by name on a faction view
	J.SetMasterView("H")
	Journal.OpenTab("pvp")
	tick(2)
	local linkOf, opened = J.CollectionLink, nil
	J.CollectionLink = function (item) return { tip = "Click to open it in Pets.", open = function () opened = item return true end } end
	local reached = false
	for _, f in ipairs(findAll(function (f) return f.__kind == "Button" and f:IsVisible() and f.__scripts and f.__scripts.OnClick and rawget(f, "text") and type(f.text) == "table" and f.text.GetText and tostring(f.text:GetText()):find("Bucketshell") end)) do
		f.__scripts.OnEnter(f)
		reached = tipLines[#tipLines] == "Click to open it in Pets."
		f.__scripts.OnClick(f)
	end
	J.CollectionLink = linkOf
	assert(reached and opened == 412479, "Honor Rank's reward: " .. tostring(opened))
	overhaul = nil
	J.SetMasterView("E")
	J.Fire("CACHE_RESET")
	wipe(steps)
	J.OpenSection("dungeons", true)
	tick(1)
end)

step("Back: links, tabs, pages of Dungeons and Raids, what was picked, and mouse button 4", function ()
	local A = J.Accomplish
	local steps = J.HistorySteps()
	local function open(key) J.OpenSection(key, true) tick(1) end
	local function back() assert(Journal.Back(), "nothing to go back to") tick(1) end
	open("dungeons")
	wipe(steps)
	-- an achievement, a quest, another achievement: each comes back as it was
	open("achievements")
	Journal.OpenAchievement(7) -- whatever an earlier step left picked, or the next one could be no step
	tick(1)
	wipe(steps)
	open("dungeons")
	wipe(steps)
	open("achievements")
	Journal.OpenAchievement(900)
	tick(1)
	assert(#steps == 2, "steps after a link inside Achievements: " .. #steps)
	tick(70) -- the pane keeps places for a minute
	Journal.OpenQuest(167)
	tick(1)
	assert(J.view.section == "quests" and #steps == 3, "the quest")
	Journal.OpenAchievement(7)
	tick(1)
	assert(#steps == 4, "steps after two links: " .. #steps)
	JournalCharDB.questTab.heading = 12
	back()
	assert(J.view.section == "quests" and JournalCharDB.questTab.heading == 40 and textShown("Part 2 of 2"), "the quest didn't come back")
	J.backButton.__scripts.OnEnter(J.backButton)
	assert(tipLines[2] == "Takes you back to Achievements: " .. A.Info(900).name .. ".", "the hover: " .. tostring(tipLines[2]))
	J.backButton.__scripts.OnLeave(J.backButton)
	back()
	assert(J.view.section == "achievements" and textShown("^" .. A.Info(900).name .. "$"), "the achievement didn't come back")
	-- a filter is no step, and a category is one
	local n = #steps
	J.SetFilterShown("achievements", "earned", false)
	J.ResetFilters("achievements")
	tick(0.5)
	assert(#steps == n, "a filter became a step")
	local row = find(function (f) return f.__kind == "Button" and type(rawget(f, "category")) == "table" and f.category.id ~= JournalCharDB.tofuAchievements.category and f:IsVisible() end)
	row.__scripts.OnClick(row)
	tick(0.5)
	assert(#steps == n + 1, "a category is no step")
	back()
	assert(textShown("^" .. A.Info(900).name .. "$"), "Back from a category")
	back() back()
	assert(J.view.section == "dungeons" and #steps == 0 and not Journal.Back(), "the first page, and the end")
	assert(not J.backButton.__enabled, "Back isn't gray at the end")
	-- pages, instances, bosses, and the tabs beside them
	J.view.instance, J.view.boss = nil, nil
	J.OpenInstance(6)
	tick(1)
	J.Show({ boss = 3 })
	tick(0.5)
	J.Show({ tab = "loot" })
	tick(0.5)
	assert(#steps == 3, "steps in an instance: " .. #steps)
	open("mounts")
	back()
	assert(J.view.section == "dungeons" and J.view.instance == 6 and J.view.boss == 3 and J.view.tab == "loot", "the boss's loot")
	back()
	assert(J.view.boss == 3 and J.view.tab == "overview", "the boss's Overview")
	back()
	assert(J.view.page == "instance" and J.view.boss == nil, "the instance without a boss: " .. tostring(J.view.boss))
	back()
	assert(J.view.page == "home", "the list of instances")
	-- every page: what is picked survives a look at another entry
	local function picked(key)
		local n = #steps
		J.RememberPlace(key)
		local p = steps[#steps].pick
		if #steps > n then table.remove(steps) end
		local out = {}
		for k, v in pairs(p or {}) do table.insert(out, k .. "=" .. (type(v) == "table" and tostring(v.area or v.entry) or tostring(v))) end
		table.sort(out)
		return table.concat(out, " ")
	end
	local function roundTrip(key, first, second)
		open(key)
		first() tick(1.5)
		local was = picked(key)
		J.RememberPlace(key)
		second() tick(1.5)
		local now = picked(key)
		assert(was ~= "" and now ~= was, key .. ": two picks alike: " .. was)
		back() tick(1)
		assert(picked(key) == was, key .. " inside the page: " .. picked(key) .. " instead of " .. was)
		second() tick(1.5)
		open("titles")
		back() tick(1)
		assert(J.view.section == key and picked(key) == now, key .. " from another page: " .. picked(key) .. " instead of " .. now)
		-- another entry opened there in the meantime
		local depth = #steps
		open("titles")
		open(key)
		first() tick(1.5)
		while #steps > depth do back() end
		tick(1)
		assert(J.view.section == key and picked(key) == now, key .. " after another pick: " .. picked(key) .. " instead of " .. now)
	end
	local function railOf(id, group) return function () if not railRow(id) then clickRail(group) end clickRail(id) end end
	local function textClick(text) return function ()
		local fs = assert(textShown("^" .. text .. "$"), text .. " isn't shown")
		local b = fs.__parent
		while b and not (b.__kind == "Button" and b.__scripts.OnClick) do b = b.__parent end
		assert(b, text .. " can't be clicked").__scripts.OnClick(b, "LeftButton")
	end end
	J.SetMasterView("E")
	for _, key in ipairs({ "quests", "gear", "rares", "mounts" }) do J.ResetFilters(key) end
	roundTrip("quests", railOf(12, "ZE"), railOf(40, "ZE"))
	roundTrip("quests", function () Journal.OpenQuest(167) end, railOf(12, "ZE"))
	roundTrip("explore", function () J.OpenLore(12) end, function () J.OpenLore(40) end)
	roundTrip("library", function () J.OpenLibrary(1001) end, railOf(12, "E"))
	roundTrip("gear", railOf("R:Tier 1", "R"), railOf("R:Tier 2", "R")) -- a tier shows the set of the character's class at once
	roundTrip("rares", textClick("Slark"), textClick("Master Digger"))
	roundTrip("directory", railOf("c7"), railOf("c" .. 1))
	local function wikiCategory(n) return function ()
		local rows = findAll(function (f) return f.__kind == "Button" and type(rawget(f, "category")) == "table" and f:IsVisible() end)
		assert(rows[n], "the Wiki's row " .. n).__scripts.OnClick(rows[n])
	end end
	-- By name: which row is the second one depends on whether the first category is open.
	local function wikiPage(name) return function ()
		local b = find(function (f) return f.__kind == "Button" and type(rawget(f, "category")) == "table" and f.category.name == name and f:IsVisible() end)
		assert(b, "the Wiki's row " .. name).__scripts.OnClick(b)
	end end
	roundTrip("server", wikiPage("Collections"), wikiPage("Leveling"))
	roundTrip("statistics", wikiCategory(1), wikiCategory(2))
	roundTrip("mounts", function () Journal.ShowCollection("mounts", 458) end, function () Journal.ShowCollection("mounts", 470) end)
	wipe(steps)
	-- the thumb button: only over the window, once per press
	open("pvp")
	open("titles")
	open("pvp")
	buttonsDown.Button4, mouseFocus = true, UIParent
	tick(0.2)
	assert(J.view.section == "pvp", "mouse button 4 away from the window")
	mouseFocus = J.viewButton
	tick(0.2)
	assert(J.view.section == "pvp", "a press that began elsewhere")
	buttonsDown.Button4 = nil
	tick(0.1)
	buttonsDown.Button4 = true
	tick(0.5)
	assert(J.view.section == "titles", "mouse button 4 over the window: " .. J.view.section)
	buttonsDown.Button4, mouseFocus = nil, nil
	tick(0.1)
	-- closed and opened again, nothing leads back (CoreReset.lua); never more than 100
	J.frame:Hide()
	assert(not Journal.Back(), "Back while closed")
	open("pvp")
	assert(#steps == 0 and not Journal.Back(), "steps from before the window closed: " .. #steps)
	for _ = 1, 60 do J.OpenSection("titles") J.OpenSection("pvp") end
	assert(#steps == 100, "steps kept: " .. #steps)
	open("dungeons")
end)

step("Forward: the way back again, a new way that drops it, mouse button 5, and what never is a step", function ()
	local steps, ahead = J.HistorySteps()
	local function open(key) J.OpenSection(key, true) tick(1) end
	local function back() assert(Journal.Back(), "nothing to go back to") tick(1) end
	local function forward() assert(Journal.Forward(), "nothing to go forward to") tick(1) end
	local function at(key, what) assert(J.view.section == key, what .. ": " .. J.view.section) end
	open("titles")
	wipe(steps) wipe(ahead)
	tick(0.5)
	assert(not J.forwardButton.__enabled and not Journal.Forward(), "Forward with nothing ahead")
	-- A, B, C, back to B, then D and E: C is gone
	open("pvp") open("statistics")
	back() at("pvp", "C to B")
	assert(J.forwardButton.__enabled, "Forward is gray after Back")
	J.forwardButton.__scripts.OnEnter(J.forwardButton)
	assert(tipLines[1] == "Forward" and tipLines[2]:find("^Takes you forward to Statistics") and tipLines[3]:find("Mouse button 5"), "Forward's hover: " .. tostring(tipLines[2]))
	J.forwardButton.__scripts.OnLeave(J.forwardButton)
	forward() at("statistics", "B to C")
	back() open("pvpbg") open("pvparena")
	assert(#ahead == 0 and not Journal.Forward(), "the old way ahead is still there")
	back() at("pvpbg", "E to D")
	back() at("pvp", "D to B")
	back() at("titles", "B to A")
	forward() forward() forward() at("pvparena", "A to E")
	back()
	-- the thumb button
	buttonsDown.Button5, mouseFocus = true, UIParent
	tick(0.2)
	at("pvpbg", "mouse button 5 away from the window")
	buttonsDown.Button5, mouseFocus = nil, J.filterButton
	tick(0.1)
	buttonsDown.Button5 = true
	tick(0.5)
	at("pvparena", "mouse button 5 over the window")
	buttonsDown.Button5, mouseFocus = nil, nil
	tick(0.1)
	-- the tabs beside a boss, both ways, with the difficulty and the stage left alone
	J.OpenInstance(6) tick(1)
	J.Show({ boss = 3 }) tick(0.5)
	local n = #steps
	local loot = assert(find(function (f) return f.__kind == "Button" and rawget(f, "opens") == "loot" and f:IsVisible() end), "no Loot tab")
	loot.__scripts.OnClick(loot) tick(0.5)
	assert(J.view.tab == "loot" and #steps == n + 1, "Loot is no step")
	local kept = J.view.variant
	J.Show({ variant = "another" }) tick(0.5)
	J.Show({ tab = "map" }) tick(0.5)
	assert(#steps == n + 1 and J.view.tab == "loot", "the difficulty or the map became a step")
	local now = J.view.variant
	back()
	assert(J.view.tab == "overview" and J.view.boss == 3 and J.view.variant == now, "Back to Overview")
	forward()
	assert(J.view.tab == "loot" and J.view.variant == now, "Forward to Loot")
	J.view.variant = kept
	-- the same click again is no step, and a link to what is open leaves nothing to go back to twice
	n = #steps
	loot.__scripts.OnClick(loot) tick(0.5)
	assert(#steps == n, "the tab that is open became a step")
	-- Viewing, Filter, and Organize are none, and Back leaves Organize as it is
	open("gear")
	clickRail("R") tick(0.5)
	n = #steps
	J.SetMasterView("H") tick(0.5)
	J.SetMasterView("E") tick(0.5)
	assert(#steps == n, "Viewing became a step")
	local page = find(function (f) return type(rawget(f, "Page")) == "table" and f.Page.key == "gear" end).Page
	local first = page.picked
	J.Step(page.OpenAt, "source", "R:Tier 1") tick(0.5)
	local second = page.picked
	assert(second and #steps >= n, "a tier")
	page.org.SetOrder("rarity")
	page.org.PickFor(second)
	page.Draw() tick(0.5)
	back()
	assert(page.org.Order() == "rarity", "Back changed Organize")
	page.org.SetOrder("source")
	page.Draw()
	open("dungeons")
	wipe(steps) wipe(ahead)
end)

step("a page that errors says so in chat", function ()
	J.AddSection({ key = "smokeboom", name = "Boom", build = function () end, onShow = function () error("smoke boom") end })
	local before = #chatLines
	J.OpenSection("smokeboom", true) tick(1)
	local said = false
	for i = before + 1, #chatLines do said = said or (chatLines[i]:find("the Boom tab failed") and chatLines[i]:find("smoke boom")) ~= nil end
	assert(said, "a tab error was swallowed")
	J.OpenSection("dungeons", true) tick(1)
end)

step("slash commands", function ()
	SlashCmdList.JOURNAL("help")
	SlashCmdList.JOURNAL("minimap")
	assert(JournalDB.minimap.hide, "minimap toggle")
	SlashCmdList.JOURNAL("minimap")
	SlashCmdList.JOURNAL("reset")
	SlashCmdList.JOURNAL("smite")
	tick(1)
end)

print(errors == 0 and "OK" or (errors .. " error(s)"))
os.exit(errors == 0 and 0 or 1)
