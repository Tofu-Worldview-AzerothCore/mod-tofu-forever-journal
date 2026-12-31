-- The Journal and the game's windows in front of each other (CoreWindowOrder.lua), on a stand-in that orders frames as the client does: SetFrameStrata takes every child along (Wow.exe 0x491020), and a press or Raise brings a toplevel window over the others of its layer (0x4951a0). Run: lua tools/window_order_test.lua addon/Journal. Expected: window order test OK.
local dir = arg and arg[1] or "addon/Journal"
local LAYERS = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5 }
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
local all, fight, down, focus = {}, false, {}, nil

local F = {}
F.__index = F
function CreateFrame(_, name, parent, template)
	local f = setmetatable({ name = name, parent = parent, scripts = {}, kids = {}, shown = true, layer = parent and parent.layer or "MEDIUM", level = parent and parent.level + 1 or 0, secure = template == "secure" }, F)
	if parent then table.insert(parent.kids, f) end
	if name then _G[name] = f end
	table.insert(all, f)
	return f
end
function F:GetName() return self.name end
function F:GetParent() return self.parent end
function F:IsToplevel() return self.top end
function F:IsProtected() return self.secure end
function F:GetFrameStrata() return self.layer end
function F:GetFrameLevel() return self.level end
function F:IsShown() return self.shown end
function F:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function F:RegisterEvent(e) self[e] = true end
function F:SetScript(k, fn) self.scripts[k] = fn end
function F:HookScript(k, fn)
	local old = self.scripts[k]
	self.scripts[k] = function (...) if old then old(...) end fn(...) end
end
function F:Free() assert(not (fight and self.secure), "a secure frame changed in combat: " .. tostring(self.name)) end
function F:SetFrameStrata(layer)
	self:Free()
	self.layer = layer
	for _, k in ipairs(self.kids) do k:SetFrameStrata(layer) end
end
function F:SetFrameLevel(level)
	self:Free()
	local by = level - self.level
	self.level = level
	for _, k in ipairs(self.kids) do k:SetFrameLevel(k.level + by) end
end
function F:Raise()
	self:Free()
	local most = 0
	for _, f in ipairs(all) do if f.layer == self.layer and f:IsVisible() then most = math.max(most, f.level) end end
	self:SetFrameLevel(most + 1)
end
function F:Show()
	if self.shown then return end
	self.shown = true
	if self.top then self:Raise() end
	if self.scripts.OnShow then self.scripts.OnShow(self) end
end
function F:Hide()
	if not self.shown then return end
	self.shown = false
	if self.scripts.OnHide then self.scripts.OnHide(self) end
end

function InCombatLockdown() return fight end
function IsMouseButtonDown(b) return down[b] end
function GetMouseFocus() return focus end
function ShowUIPanel(f) f:Show() end
function hooksecurefunc(name, fn)
	local old = _G[name]
	_G[name] = function (...) old(...) fn(...) end
end

UIParent = CreateFrame("Frame", "UIParent")
WorldFrame = CreateFrame("Frame", "WorldFrame")
local function window(name, layer)
	local f = CreateFrame("Frame", name, UIParent)
	f.top, f.shown, f.layer = true, false, layer or "MEDIUM"
	f.part = CreateFrame("Button", nil, f)
	return f
end
NUM_CONTAINER_FRAMES = 13
for i = 1, NUM_CONTAINER_FRAMES do window("ContainerFrame" .. i) end
window("CharacterFrame")
window("VehicleMenuBar"):Show()
local bar = window("MultiBarBottomLeft", "HIGH")
bar:Show()

local journal = window("JournalFrame", "HIGH")
local menu = CreateFrame("Frame", "JournalFilterMenu", journal)
menu.layer = "DIALOG"
local events = {}
local J = { frame = journal, filterMenu = menu, On = function (e, fn) events[e] = fn end }
Journal = J
assert(loadfile(dir .. "/CoreWindowOrder.lua"))()
local spells = CreateFrame("Frame", "JournalSpells", UIParent, "secure")
spells.layer, spells.shown = "DIALOG", false
local spell = CreateFrame("Button", nil, spells, "secure")
J.SpellsRoot = spells
events.LOGIN()

local function tick() for _, f in ipairs(all) do if f:IsVisible() and f.scripts.OnUpdate then f.scripts.OnUpdate(f, 0.02) end end end
local function press(f)
	focus = f
	down.LeftButton = true
	local top = f
	while top and not top.top do top = top.parent end
	if top then top:Raise() end
	tick()
end
local function release(f) focus, down.LeftButton = f or focus, nil tick() end
local function click(f) press(f) release() end
local function setFight(on)
	if not on then fight = false end
	for _, f in ipairs(all) do if f[on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED"] then f.scripts.OnEvent(f, on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED") end end
	fight = on
end
local function over(a, b)
	local x, y = LAYERS[a.layer], LAYERS[b.layer]
	return x > y or x == y and a.level > b.level
end
local function check(what, ok) if not ok then error("FAILED: " .. what, 2) end end
local bag, bag2, char = ContainerFrame1, ContainerFrame2, CharacterFrame
local function front(what) check(what, over(journal, bag) and over(journal, char) and journal.layer == "HIGH" and over(journal, bar) and menu.layer == "DIALOG" and spells.layer == "DIALOG") end
local function behind(what, w) check(what, over(w, journal) and over(w, journal.part) and (not spells.shown or over(w, spell)) and over(spells, journal.part) and menu.layer == "DIALOG") end

bag:Show() bag2:Show()
journal:Show() tick()
front("the Journal opens over open bags")
click(bag.part)
behind("a click on a bag brings it over", bag)
behind("and the other open bags with it", bag2)
click(journal.part)
front("a click on the Journal brings it back")

press(bag.part) release(journal.part)
behind("an item dragged onto the Journal leaves the bag in front", bag)
press(journal.part)
check("a press on the Journal shows it over the bags at once", over(journal.part, bag))
check("its layer waits for the button", journal.layer == "MEDIUM")
release()
front("and it is all in front once the button is let go")

click(WorldFrame) click(bar.part) click(VehicleMenuBar.part)
check("the world and the action bars leave it in its layer", journal.layer == "HIGH") -- a bar shares it, so the client's own click order holds there, as before
click(journal.part)
ShowUIPanel(char) tick()
behind("a window that opens comes in front", char)
char:Hide() tick()
front("with that one closed the Journal is over the bags, as it was before")
click(bag.part) ShowUIPanel(char) char:Hide() tick()
behind("a bag that was in front stays there when another window closes", bag)
bag:Hide() bag2:Hide() tick()
front("with nothing left in front the Journal is")
bag:Show() tick()
behind("a bag that opens comes in front", bag)
journal:Hide()
click(bag.part)
journal:Show() tick()
front("closed behind a bag, it opens in front")
for _ = 1, 40 do click(bag.part) behind("again and again", bag) click(journal.part) front("again and again") end

-- the Spellbook's buttons
click(bag.part)
spells:Show()
behind("buttons that appear while the Journal is behind stay behind too", bag)
click(journal.part)
spells:Hide()
local level = spells.level
spells:Show()
click(bag.part)
behind("the spell buttons go behind with the page", bag)
click(spell)
front("a click on a spell button is one on the Journal")
check("the spell buttons get their level back", spells.level == level)
click(bag.part)
setFight(true)
front("a fight brings the Spellbook to the front")
click(bag.part)
front("and keeps it there")
setFight(false)
click(bag.part)
behind("until it ends", bag)
spells:Hide()
setFight(true)
check("in a fight on another page the bag stays in front", over(bag, journal))
check("with the spell buttons in their own layer", spells.layer == "DIALOG")
spells.shown = true -- the game's secure code
tick()
front("the spellbook key in a fight brings the Journal to the front")
spells.shown = false
click(bag.part)
behind = function (what, w) check(what, over(w, journal)) end
behind("on another page a bag still comes over in a fight", bag)
setFight(false)
check("after the fight the spell buttons are behind with the rest", spells.layer == "MEDIUM")
print("window order test OK")
