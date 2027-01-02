-- Tofu Worldview fork: buttons of the Journal that cast. Only a secure button may cast, summon, or feed a pet, and a frame a secure one is anchored to can't be moved or hidden in combat. So the page draws its own plain button, and a secure one without a look lies over it: placed by numbers, never anchored, following the plain button out of combat and away before a fight begins.

local J = Journal

local covers = {} -- the plain buttons, each with the secure one over it, or false until it has cast once: none can be made in combat

local function hide(cover)
	if not cover or not cover:IsShown() then return end
	cover:Hide()
	cover.host:UnlockHighlight()
end

local function make()
	local c = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
	c:Hide()
	c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	c.set = {}
	c:SetScript("OnEnter", function (self)
		self.host:LockHighlight()
		local enter = self.host:GetScript("OnEnter")
		if enter then enter(self.host) end
	end)
	c:SetScript("OnLeave", function (self)
		self.host:UnlockHighlight()
		local leave = self.host:GetScript("OnLeave")
		if leave then leave(self.host) end
	end)
	c:SetScript("OnMouseDown", function (self) if self.host.pressed then self.host:SetButtonState("PUSHED") end end)
	c:SetScript("OnMouseUp", function (self) if self.host.pressed then self.host:SetButtonState("NORMAL") end end)
	c:SetScript("OnDragStart", function (self)
		if InCombatLockdown() or not self.host.drag then return end
		if self.host.pressed then self.host:SetButtonState("NORMAL") end
		self.host.drag()
	end)
	c:SetScript("PostClick", function (self, button)
		if IsModifiedClick("CHATLINK") and self.host.link then J.LinkInChat(self.host.link()) return end
		if self.host.used then self.host.used(button) end
	end)
	return c
end

-- What the button is to do, as attributes of SecureActionButtonTemplate. A Shift-click does nothing, so that it can link.
local function apply(c, what)
	for k in pairs(c.set) do if what[k] == nil then c:SetAttribute(k, nil) c.set[k] = nil end end
	for k, v in pairs(what) do if c.set[k] ~= v then c:SetAttribute(k, v) c.set[k] = v end end
	if not c.quiet then
		c.quiet = true
		c:SetAttribute("shift-type1", "none")
		c:SetAttribute("shift-type2", "none")
	end
end

local function place(c, host)
	local x, y = host:GetLeft(), host:GetBottom()
	if not x or not y then return false end
	local scale = host:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local w, h = host:GetWidth() * scale, host:GetHeight() * scale
	x, y = x * scale, y * scale
	local strata, level = host:GetFrameStrata(), host:GetFrameLevel() + 4
	if c.x ~= x or c.y ~= y or c.w ~= w or c.h ~= h then
		c.x, c.y, c.w, c.h = x, y, w, h
		c:ClearAllPoints()
		c:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
		c:SetSize(w, h)
	end
	if c:GetFrameStrata() ~= strata then c:SetFrameStrata(strata) end
	if c:GetFrameLevel() ~= level then c:SetFrameLevel(level) end
	return true
end

local driver = CreateFrame("Frame")
driver:Hide()

local function update()
	if InCombatLockdown() then return end
	local any = false
	for host, cover in pairs(covers) do
		local what = host:IsVisible() and host.casts
		if what and not cover then
			cover = make()
			cover.host, host.cover, covers[host] = host, cover, cover
		end
		if what and place(cover, host) then
			any = true
			apply(cover, what)
			local drags = host.drag ~= nil
			if (cover.drags or false) ~= drags then
				cover.drags = drags
				if drags then cover:RegisterForDrag("LeftButton") else cover:RegisterForDrag() end
			end
			if not cover:IsShown() then cover:Show() end
		else
			hide(cover)
		end
	end
	if not any then driver:Hide() end
end
driver:SetScript("OnUpdate", update)

-- Makes a plain button of a page cast. host.casts: what a click does, { type1 = "spell", spell1 = name, type2 = "macro", macrotext2 = "..." }, or nil for nothing; set it and call J.CastersChanged(). host.link(): what a Shift-click links. host.used(button): after a click. host.drag(), when the page gives one: a drag with the left button began, never in combat; it puts something on the cursor. host.pressed: it shows its presses, for a button with pushed art. In combat nothing casts: the page grays the button out (J.On("COMBAT", ...)).
function J.MakeCaster(host)
	if covers[host] ~= nil then return end
	covers[host] = false
	host:HookScript("OnShow", function () driver:Show() end)
	host:HookScript("OnHide", function () if not InCombatLockdown() then hide(covers[host]) end end)
end
function J.CastersChanged() driver:Show() end

-- Before the lockdown begins, everything goes; after it, what is still wanted comes back. COMBAT tells the pages.
local combat = CreateFrame("Frame")
combat:RegisterEvent("PLAYER_REGEN_DISABLED")
combat:RegisterEvent("PLAYER_REGEN_ENABLED")
combat:SetScript("OnEvent", function (_, event)
	local on = event == "PLAYER_REGEN_DISABLED"
	J.inCombat = on
	if on then
		driver:Hide()
		for _, cover in pairs(covers) do hide(cover) end
	else
		driver:Show()
	end
	J.Fire("COMBAT", on)
end)
