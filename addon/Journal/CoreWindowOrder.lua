--[[ mod-forever-journal, Tofu Worldview fork: the Journal and the game's own windows come in front of each other by a click, as those windows do among themselves (Chris, 2026-12-31).

The client draws windows in layers (frame strata) and lets a click bring one forward only inside its layer. Bags, the character window, vendors, the bank, and mail are in MEDIUM. The Journal is in HIGH, because the four extra action bars are there too and would lie over its tabs. So it changes layers:
  - In front (the usual state): HIGH.
  - Behind: MEDIUM, under the window that was clicked or opened. It goes back when it is clicked, when it opens, and when nothing is left in front of it.
Only the Journal changes layers, never a window of the game.

SetFrameStrata gives every child the same layer (Wow.exe 0x491020), so the Filter menu gets its own back each time. A press on any part of a window raises the window inside its layer before the part hears of it (0x49553b), so a Journal that is behind comes over the bags at the press, and changes its layer when the button is let go.

J.RideAlong(f): for a secure button or frame that has to stand on UIParent over the Journal: it goes behind with it. Such a frame can't change in combat, so it has its usual layer all through a fight, and with the Spellbook's buttons on the screen the Journal stays in front. ]]

local J = Journal
local frame = J.frame

local FRONT, BEHIND, RIDER = "HIGH", "MEDIUM", "DIALOG"
local OVER = 60 -- a rider's levels above the window, so that it is over everything on a page
local BAGS = NUM_CONTAINER_FRAMES or 13
local NO_WINDOW = { VehicleMenuBar = true } -- in the windows' layer, but a bar

local ahead -- the window last brought in front of the Journal, nil while the Journal is in front
local brought = {} -- all of them since then
local riders, levels = {}, {}

local function placeRider(f, behind)
	if InCombatLockdown() then return end
	if behind then
		levels[f] = levels[f] or f:GetFrameLevel()
		f:SetFrameStrata(BEHIND)
		f:SetFrameLevel(frame:GetFrameLevel() + OVER)
	elseif levels[f] then
		f:SetFrameStrata(RIDER)
		f:SetFrameLevel(levels[f])
		levels[f] = nil
	end
end

local function placeRiders(behind) for f in pairs(riders) do placeRider(f, behind) end end

local function setLayer(layer)
	frame:SetFrameStrata(layer)
	J.filterMenu:SetFrameStrata(RIDER)
end

local function toFront()
	if not ahead then return end
	ahead = nil
	wipe(brought)
	setLayer(FRONT)
	placeRiders(false)
	frame:Raise()
end

-- The Spellbook's buttons can't leave their layer in combat.
local function isStuck() return InCombatLockdown() and J.SpellsRoot and J.SpellsRoot:IsShown() end

local function bring(window)
	brought[window] = true
	if not (InCombatLockdown() and window:IsProtected()) then window:Raise() end
end

local function eachBag(run)
	for i = 1, BAGS do
		local bag = _G["ContainerFrame" .. i]
		if bag and bag:IsVisible() then run(bag) end
	end
end

local function isBag(window) return (window:GetName() or ""):find("^ContainerFrame%d+$") ~= nil end

local function isWindow(f) return f ~= frame and f:IsToplevel() and f:GetFrameStrata() == BEHIND and not NO_WINDOW[f:GetName() or ""] end

local function toBack(window)
	if not frame:IsVisible() or isStuck() then return end
	if not ahead then
		ahead = window
		setLayer(BEHIND)
		placeRiders(true)
	end
	ahead = window
	if isBag(window) then eachBag(bring) end
	bring(window)
end

function J.RideAlong(f)
	riders[f] = true
	placeRider(f, ahead ~= nil)
	-- One that appears later stands over the window in front until that one is raised again.
	f:HookScript("OnShow", function () if ahead then toBack(ahead) end end)
end

-- What the pointer is on: the Journal's frame, a window of the game, or nil.
local function pointedAt()
	local f = GetMouseFocus()
	while f do
		if f == frame or riders[f] then return frame end
		if isWindow(f) then return f end
		f = f:GetParent()
	end
end

local function isDown() return (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) and true or false end

local held, onJournal = false, false
local watcher = CreateFrame("Frame", nil, frame)
watcher:SetScript("OnUpdate", function ()
	local down = isDown()
	if down and not held then
		local window = pointedAt()
		onJournal = window == frame
		if window and not onJournal then toBack(window) end
	elseif held and not down and onJournal then
		toFront()
	end
	held = down
	if not ahead or down then return end
	local left = false
	for window in pairs(brought) do left = left or window:IsVisible() end
	if not left or isStuck() then toFront() end
end)

frame:HookScript("OnShow", function ()
	held, onJournal = isDown(), false
	toFront()
	frame:Raise()
end)
frame:HookScript("OnHide", toFront)

-- A window that opens comes in front.
local function opened(window) if window and window:IsVisible() and isWindow(window) then toBack(window) end end
hooksecurefunc("ShowUIPanel", opened)
for i = 1, BAGS do
	local bag = _G["ContainerFrame" .. i]
	if bag then bag:HookScript("OnShow", opened) end
end

-- PLAYER_REGEN_DISABLED comes just before the lockdown: the last chance to give the riders their usual layer.
local combat = CreateFrame("Frame")
combat:RegisterEvent("PLAYER_REGEN_DISABLED")
combat:RegisterEvent("PLAYER_REGEN_ENABLED")
combat:SetScript("OnEvent", function (_, event)
	if event == "PLAYER_REGEN_ENABLED" then placeRiders(ahead ~= nil) return end
	if J.SpellsRoot and J.SpellsRoot:IsShown() then toFront() else placeRiders(false) end
end)

J.On("LOGIN", function () if J.SpellsRoot then J.RideAlong(J.SpellsRoot) end end)
