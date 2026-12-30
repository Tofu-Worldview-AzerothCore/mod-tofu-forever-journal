-- Tofu Worldview fork: the Achievements (Y), PvP (H), and Dungeon Finder (I) keys and micro buttons, the Social ones (O) with the keys of the social window's tabs, the Reputation key (U), the Currency key (none by default), the Spellbook (P) and Talents (N) keys and buttons, the Character ones (C; Equipment), and the menu bar's question mark (Help Request, with the Knowledge Base), each open one sub-tab of the Journal instead of the stock window, whichever was shown last (Chris, 2026-12-26): Achievements, PvP's World, Dungeon Finder, Guild (Group and Who for their own keys), Reputations, Spellbook, Talents, and Services & Settings; the Currency key opens Equipment with its Currencies view. The calendar button at the minimap and /calendar open World Events (Chris, 2026-12-29). A spell that opens a crafting window opens its profession on the Professions tab instead (Chris, 2026-12-29). Not a tab: the Dungeon Finder tab is TofuLfd.lua, the PvP tab TofuPvp.lua, the Achievements tab TofuAchievements.lua. No server side.
--
-- Keys: override bindings (SetOverrideBinding) on whatever keys the player bound to the stock actions, pointed at hidden buttons, so the player's own key set and Bindings.xml are untouched. Micro buttons: their scripts are wrapped. The pop-up of an earned achievement opens it in the Journal too. The stock Toggle functions are never replaced, so the Stock button and every other way into the stock windows (achievement links, the minimap eye, gossip) open them as before.
--
-- Setting: JournalDB.tofuRedirect[key] = false turns one window's redirect off (account-wide; missing means on). The "Open with <key>" check box in the title bar and /jredirect change it, and both exist only while the server reveals them (Journal.StockToggle.Show = 1, sent as J.HELLO_STOCK_TOGGLE). Otherwise every redirect is on whatever was saved, so the Stock button is the way to a stock window (Chris, 2026-12-21).

local J = Journal

local WINDOWS = {
	-- section: the sub-tab the key opens, when that is not the window's own key; the key closes the journal while that sub-tab is shown. top: the top tab (J.TOP_TABS) whose every sub-tab has this window on its Stock button.
	achievements = { binding = "TOGGLEACHIEVEMENT", label = "Achievements", stock = "ToggleAchievementFrame", section = "achievements", top = "achievements" },
	pvp = { binding = "TOGGLECHARACTER4", label = "PvP", stock = "TogglePVPFrame", section = "pvpcombat", top = "pvp" },
	lfd = { binding = "TOGGLELFGPARENT", label = "Dungeon Finder", stock = "ToggleLFDParentFrame" },
	-- The 3.3.5a client has no key binding for the Help window, so its key is the journal's own JOURNAL_SERVICES (Bindings.xml), which players bind themselves and which needs no override.
	help = { label = "Help Request", stock = "ToggleHelpFrame", section = "services" },
	reputation = { binding = "TOGGLECHARACTER2", label = "Reputation", section = "reputations" }, -- stock is set below, with the other panes of the character window
	currency = { binding = "TOGGLECURRENCY", label = "Currency", run = function () return J.ToggleCurrencies() end },
	-- run: what the key does instead of opening and closing a sub-tab; false when it can't.
	skills = { binding = "TOGGLECHARACTER1", label = "Skills", section = "stats", run = function ()
		-- A page is built at its first opening.
		if not J.ToggleSkills then J.OpenSection("stats") end
		if J.ToggleSkills then J.ToggleSkills() end
		return J.ToggleSkills ~= nil
	end },
	-- also: more of the game's keys that lead to the same page.
	social = { binding = "TOGGLESOCIAL", also = { "TOGGLEGUILDTAB", "TOGGLEFRIENDSTAB" }, label = "Social", section = "guild", stock = function () ToggleFriendsFrame(J.StockSocialTab and J.StockSocialTab() or 1) end },
	raid = { binding = "TOGGLERAIDTAB", label = "Raid", section = "group", stock = function () ToggleFriendsFrame(5) end },
	who = { binding = "TOGGLEWHOTAB", label = "Who List", section = "who", stock = function () ToggleFriendsFrame(2) end },
	-- Its key and menu button work in combat too, and Stock needs a secure click: TofuSpells.lua.
	spells = { binding = "TOGGLESPELLBOOK", also = { "TOGGLEPETBOOK" }, label = "Spellbook" },
	talents = { binding = "TOGGLETALENTS", also = { "TOGGLEINSCRIPTION" }, label = "Talents", stock = "ToggleTalentFrame" },
	-- Equipment, whichever page of the Character tab was shown last (Chris, 2026-12-30).
	character = { binding = "TOGGLECHARACTER0", label = "Character", section = "trygear", stock = function () ToggleCharacter("PaperDollFrame") end },
	-- No key: the 3.3.5a client has none for its calendar, only the button at the minimap and /calendar.
	calendar = { label = "Calendar", section = "events", stock = function ()
		Calendar_LoadUI()
		if Calendar_Show then Calendar_Show() end
	end },
	-- No key: the crafting windows, which the client opens with TRADE_SKILL_SHOW (below).
	crafting = { label = "crafting" },
}
local ORDER = { "achievements", "pvp", "lfd", "reputation", "skills", "currency", "social", "raid", "who", "spells", "talents", "character", "calendar", "help", "crafting" }

-- The master Stock button: which of the game's own windows it opens on each page. A page without a row here has WINDOWS' of its top tab, or none (the button is gray, and says so). A page's window is one of these by name:
--   label      in "Opens the game's own <label> window."
--   open()     opens it; looked up at call time, so another addon's hook on it still runs
--   blocked()  why it can't be opened right now, or nil
local function showCharacter(tab, more)
	return function ()
		if not (CharacterFrame:IsShown() and _G[tab]:IsShown()) then ToggleCharacter(tab) end
		if more then more() end
	end
end
WINDOWS.reputation.stock = showCharacter("ReputationFrame")
WINDOWS.skills.stock = showCharacter("SkillFrame")
WINDOWS.currency.stock = showCharacter("TokenFrame")
local function companions(kind, page, what)
	return {
		label = what, open = showCharacter("PetPaperDollFrame", function () PetPaperDollFrame_SetTab(page) end),
		blocked = function () if (GetNumCompanions(kind) or 0) == 0 then return "The game has no such window until this character has one of its own." end end,
	}
end
local STOCK = {
	questlog = { label = "Quest Log", open = function () ShowUIPanel(QuestLogFrame) end },
	-- Its quest areas are protected frames, so an addon can't open it in combat.
	worldmap = { label = "World Map", open = function () ShowUIPanel(WorldMapFrame) end, blocked = function () if InCombatLockdown() then return "The game doesn't let an addon open the map in combat. Its own key does." end end },
	character = { label = "Character", open = showCharacter("PaperDollFrame") },
	skills = { label = "Skills", open = showCharacter("SkillFrame") },
	mounts = companions("MOUNT", 3, "Mounts"),
	pets = companions("CRITTER", 2, "Companions"),
	charpet = {
		label = "Pet", open = showCharacter("PetPaperDollFrame", function () PetPaperDollFrame_SetTab(1) end),
		blocked = function () if not HasPetUI() then return "The game has no such window until this character has a pet out." end end,
	},
	-- A button of the page's own lies over Stock and opens it (TofuSpells.lua).
	spells = { label = "Spellbook", open = function () ToggleSpellBook(BOOKTYPE_SPELL) end, blocked = function () if not J.SpellsRoot:IsShown() then return "Show your spells first, with your spellbook key." end end },
}
-- A function: the window goes by what the page shows; it fires STOCK_CHANGED when that changes.
local STOCK_OF = { quests = "questlog", explore = "worldmap", mounts = "mounts", pets = "pets", stats = "skills", trygear = function () return J.CurrenciesShown() and "currency" or "character" end, spells = "spells", charpet = "charpet", companions = "mounts", report = "help" }

-- A page whose stock window only the player's own click can open (a profession's: CastSpellByName is protected). what() returns the window's name and the spell that opens it, or nil and why there is none now. The page fires STOCK_CHANGED when the answer changes.
local bySpell = {}
function J.StockBySpell(section, what) bySpell[section] = what end

-- Whether the server lets players turn redirects off.
local function toggleShown()
	return J.Has and J.HELLO_STOCK_TOGGLE and J.Has(J.HELLO_STOCK_TOGGLE) or false
end

local function isOn(key)
	if not toggleShown() then return true end
	local s = JournalDB and JournalDB.tofuRedirect
	return not (s and s[key] == false)
end

J.RedirectIsOn = isOn

-- Opens a redirected window; looked up at call time, so another addon's hook on it still runs.
local function openStock(key)
	local fn = WINDOWS[key].stock
	if type(fn) == "string" then fn = _G[fn] end
	if type(fn) == "function" then fn() end
end

-- What the key and the micro button do: the sub-tab, or the Journal closes when it already shows it (as the stock keys toggle). One that is not registered falls back to the stock window.
local function openKey(key)
	if not isOn(key) then openStock(key) return end
	if WINDOWS[key].run then
		if not WINDOWS[key].run() then openStock(key) end
		return
	end
	local section = WINDOWS[key].section or key
	if J.frame:IsShown() and J.view.section == section then
		J.frame:Hide()
		return
	end
	if not J.OpenSection(section) then openStock(key) end
end
J.TofuRedirectOpen = openKey

-- Journal.TofuStockWindow(key): closes the journal and opens a stock window, of WINDOWS or STOCK (the Stock button). False when there is none, or it can't open now.
function Journal.TofuStockWindow(key)
	local window = STOCK[key]
	if not (window or WINDOWS[key] and WINDOWS[key].stock) then return false end
	local why = window and window.blocked and window.blocked()
	if why then J.Print(why) return false end
	J.frame:Hide()
	if window then window.open() else openStock(key) end
	return true
end

-----------------------------------------
-- keys

local owner = CreateFrame("Frame", "JournalTofuRedirectOwner", UIParent)
for _, key in ipairs(ORDER) do
	-- Secure, so that in combat the spell buttons show for their own key and go away for the others (TofuSpells.lua).
	local b = CreateFrame("Button", "JournalTofuRedirect_" .. key, UIParent, "SecureHandlerClickTemplate")
	b:Hide()
	b:SetAttribute("_onclick", key == "spells" and J.SPELLS_TOGGLE or J.SPELLS_HIDE)
	SecureHandlerSetFrameRef(b, "root", J.SpellsRoot)
	b:HookScript("OnClick", function () if key == "spells" then J.PressSpells() else openKey(key) end end)
end

-- The Journal's own key bindings (Bindings.xml) go through secure buttons too, so that in combat none of them leaves the spell buttons behind. A new one in Bindings.xml works by its name, JOURNAL_TAB_<top tab> or JOURNAL_<sub-tab>; one with another name than its page needs a line here.
local OWN_SECTION = { lore = "explore" }
local own = {} -- binding name -> its button
local function runOwn(name)
	local what = name:match("^JOURNAL_(.+)$"):lower()
	local top = what:match("^tab_(.+)$")
	if top then J.ToggleTop(top)
	elseif what == "toggle" then J.Toggle()
	elseif what == "back" then Journal.Back()
	elseif what == "forward" then Journal.Forward()
	elseif what == "spells" then J.PressSpells()
	elseif what == "currencies" then J.ToggleCurrencies()
	else J.ToggleSection(OWN_SECTION[what] or what) end
end
local function ownButton(name)
	if not own[name] then
		local b = CreateFrame("Button", "JournalTofuKey_" .. name, UIParent, "SecureHandlerClickTemplate")
		b:Hide()
		b:SetAttribute("_onclick", name == "JOURNAL_SPELLS" and J.SPELLS_TOGGLE or J.SPELLS_HIDE)
		SecureHandlerSetFrameRef(b, "root", J.SpellsRoot)
		b:HookScript("OnClick", function () runOwn(name) end)
		own[name] = b
	end
	return own[name]
end

local stockCraft -- when the Stock button was pressed for a profession's own window
local pendingBindings = false
local lastApplied = 0

local function applyBindings()
	if not (ClearOverrideBindings and SetOverrideBinding and GetBindingKey) then return end
	-- Override bindings cannot change in combat; done when it ends.
	if InCombatLockdown() then pendingBindings = true return end
	pendingBindings = false
	lastApplied = GetTime()
	ClearOverrideBindings(owner)
	for _, key in ipairs(ORDER) do
		for _, action in ipairs(isOn(key) and WINDOWS[key].binding and { WINDOWS[key].binding, unpack(WINDOWS[key].also or {}) } or {}) do
			for _, k in ipairs({ GetBindingKey(action) }) do
				SetOverrideBinding(owner, false, k, "CLICK JournalTofuRedirect_" .. key .. ":LeftButton")
			end
		end
	end
	for i = 1, GetNumBindings and GetNumBindings() or 0 do
		local name = GetBinding(i)
		if name and name:find("^JOURNAL_") then
			for _, k in ipairs({ GetBindingKey(name) }) do
				SetOverrideBinding(owner, false, k, "CLICK " .. ownButton(name):GetName() .. ":LeftButton")
			end
		end
	end
end

owner:RegisterEvent("UPDATE_BINDINGS")
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function (self, event)
	if event == "PLAYER_REGEN_ENABLED" then
		if pendingBindings then applyBindings() end
	elseif event == "UPDATE_BINDINGS" then
		-- Our own override changes fire UPDATE_BINDINGS too; only a change the player made afterwards is applied again.
		if GetTime() - lastApplied > 1 then J.Debounce("tofuRedirectBindings", 0.2, applyBindings) end
	end
end)

-----------------------------------------
-- the achievement pop-up

-- A click on an earned achievement's pop-up opens the Journal on it (Chris, 2026-12-25). The stock template's OnClick looks AchievementAlertFrame_OnClick up by name at each click, so replacing the global is enough. The stock window opens as before while the redirect is off, or when the Journal can't show the achievement.
local stockAlertClick = AchievementAlertFrame_OnClick
if type(stockAlertClick) == "function" then
	function AchievementAlertFrame_OnClick(self, ...)
		local id = self and self.id
		if id and isOn("achievements") and Journal.OpenAchievement and Journal.OpenAchievement(id) then return end
		return stockAlertClick(self, ...)
	end
end

-----------------------------------------
-- crafting windows

-- The client says TRADE_SKILL_SHOW when a profession's spell opens its window (Smelting, Jewelcrafting, Runeforging, ...). UIParent no longer hears it: this frame does, and either opens the profession on the Professions tab and ends the client's own session, so that the same spell says it again, or shows the stock window as UIParent would have. Finding, gathering, and fishing spells have no such window.
-- The stock window stays for the Stock button, another player's linked profession, a profession the tab doesn't know, and a server that doesn't answer.
local STOCK_WAIT = 5 -- seconds a press of Stock has to bring its window
local crafting = CreateFrame("Frame")
if UIParent.UnregisterEvent then UIParent:UnregisterEvent("TRADE_SKILL_SHOW") end
crafting:RegisterEvent("TRADE_SKILL_SHOW")
crafting:SetScript("OnEvent", function ()
	local asked = stockCraft and GetTime() - stockCraft < STOCK_WAIT
	stockCraft = nil
	local linked = IsTradeSkillLinked and IsTradeSkillLinked()
	if not asked and not linked and J.serverReady and isOn("crafting") and J.ToggleProfession and J.ToggleProfession((GetTradeSkillLine())) then
		CloseTradeSkill()
		return
	end
	TradeSkillFrame_LoadUI()
	if TradeSkillFrame_Show then TradeSkillFrame_Show() end
end)

-----------------------------------------
-- micro buttons

local function wrapClick(buttonName, key)
	local b = _G[buttonName]
	if not b then return end
	local orig = b:GetScript("OnClick")
	b:SetScript("OnClick", function (self, ...)
		if isOn(key) then openKey(key) elseif orig then orig(self, ...) end
	end)
end

-- The PvP and Character micro buttons open their window from OnMouseDown and OnMouseUp, not OnClick; pushed and normal: their own looks.
local function wrapMouse(b, key, pushed, normal)
	if not b then return end
	local down, up = b:GetScript("OnMouseDown"), b:GetScript("OnMouseUp")
	b:SetScript("OnMouseDown", function (self, ...)
		if not isOn(key) then if down then down(self, ...) end return end
		if self:IsEnabled() ~= 0 and pushed then pushed() end
	end)
	b:SetScript("OnMouseUp", function (self, ...)
		if not isOn(key) then if up then up(self, ...) end return end
		if self:IsEnabled() == 0 then return end
		self.down = nil
		if normal then normal() end
		if self:IsMouseOver() then openKey(key) end
	end)
end

-----------------------------------------
-- the title bar: Stock and "Open with <key>"

-- At the right end of the title bar, beside the close button (Chris, 2026-12-20): "Open with <key>" (only while the server reveals it), then Stock (Chris, 2026-12-21).
local bar = CreateFrame("Frame", nil, J.frame)
bar:SetSize(250, 22)
bar:SetPoint("TOPRIGHT", J.frame, "TOPRIGHT", -36, -8)
bar:SetFrameLevel(J.frame:GetFrameLevel() + 40)
bar:Hide()

local stockButton = J.CreateButton(bar, "Stock", 70, 20)
J.stockButton = stockButton
stockButton:SetPoint("RIGHT", bar, "RIGHT", 0, 0)
local openWith = J.CreateCheck(bar, "")
openWith:SetPoint("RIGHT", stockButton, "LEFT", -80, 0)

-- The window a section stands for: its own key (lfd, the view Finder & Progress of Dungeons & Raids), the key whose section it is (services), or the key whose top tab holds it (every sub-tab of Achievements and PvP).
local function windowKeyOf(section)
	if not section then return nil end
	if WINDOWS[section] and not WINDOWS[section].top then return section end
	for _, key in ipairs(ORDER) do
		if WINDOWS[key].section == section then return key end
	end
	local top = J.TopTabOf and J.TopTabOf(section)
	for _, key in ipairs(ORDER) do
		if WINDOWS[key].top and WINDOWS[key].top == top then return key end
	end
	return WINDOWS[section] and section or nil
end

local shownKey

local function keyText(key)
	local name = WINDOWS[key].binding or key == "help" and "JOURNAL_SERVICES"
	local k = name and GetBindingKey and GetBindingKey(name)
	if k and GetBindingText then return GetBindingText(k, "KEY_") end
	return k
end

local placeSpell -- set below
local stockKey -- the window of the Stock button, nil on a page without one
if stockButton.SetMotionScriptsWhileDisabled then stockButton:SetMotionScriptsWhileDisabled(true) end

-- For J.StockBySpell: a secure button without a look of its own over the Stock button, which shows its presses and its hover. It is placed by numbers and follows the window, because a frame that a secure one is anchored to can't be moved or hidden in combat. Out of combat only.
local caster = CreateFrame("Button", "JournalTofuStockSpell", UIParent, "SecureActionButtonTemplate")
caster:RegisterForClicks("LeftButtonUp")
caster:SetFrameStrata("FULLSCREEN_DIALOG")
caster:SetAttribute("type", "spell")
caster:Hide()

local function follow()
	local x, y = stockButton:GetLeft(), stockButton:GetBottom()
	if not x or not y then return end
	local scale = stockButton:GetEffectiveScale() / UIParent:GetEffectiveScale()
	x, y = x * scale, y * scale
	if x == caster.x and y == caster.y then return end
	caster.x, caster.y = x, y
	caster:ClearAllPoints()
	caster:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
	caster:SetSize(stockButton:GetWidth() * scale, stockButton:GetHeight() * scale)
end

-- Whether the page's window opens by a spell now; the button is over Stock then, and away otherwise.
placeSpell = function ()
	local what = J.frame:IsShown() and bySpell[J.view.section or ""]
	local name, spell
	if what then name, spell = what() end
	if InCombatLockdown() then return false end
	if not name then
		caster:Hide()
		return false
	end
	caster:SetAttribute("spell", spell)
	caster.opens = spell
	follow()
	caster:Show()
	return true
end

caster:SetScript("OnUpdate", function () if not InCombatLockdown() then follow() end end)
caster:SetScript("OnMouseDown", function () stockButton:SetButtonState("PUSHED") end)
caster:SetScript("OnMouseUp", function () stockButton:SetButtonState("NORMAL") end)
caster:SetScript("OnEnter", function ()
	stockButton:LockHighlight()
	stockButton:GetScript("OnEnter")(stockButton)
end)
caster:SetScript("OnLeave", function ()
	stockButton:UnlockHighlight()
	GameTooltip:Hide()
end)
caster:SetScript("PreClick", function () stockCraft = GetTime() end)
caster:SetScript("PostClick", function () if not InCombatLockdown() then J.frame:Hide() end end)

local function updateBar()
	if not J.frame:IsShown() then
		if not InCombatLockdown() then caster:Hide() end
		shownKey, stockKey = nil, nil
		bar:Hide()
		return
	end
	local section = J.view.section
	if section == "dungeons" and J.view.page == "finder" then section = "lfd" end -- a view, not a sub-tab (J.OpenSection in Frame.lua)
	local key = windowKeyOf(section)
	shownKey = WINDOWS[key or ""] and key or nil
	stockKey = STOCK_OF[section or ""] or shownKey
	if type(stockKey) == "function" then stockKey = stockKey() end
	local spell = placeSpell()
	J.SetEnabled(stockButton, stockKey ~= nil or spell)
	if shownKey then
		local k = keyText(key)
		openWith.label:SetText(k and ("Open with " .. k) or "Open from the menu bar")
		openWith:ClearAllPoints()
		openWith:SetPoint("RIGHT", stockButton, "LEFT", -(math.ceil(openWith.label:GetStringWidth() or 70) + 8), 0)
		openWith:SetChecked(isOn(key))
	end
	J.SetShown(openWith, shownKey ~= nil and toggleShown())
	bar:Show()
end

stockButton:SetScript("OnClick", function ()
	if stockKey then Journal.TofuStockWindow(stockKey) end
end)
stockButton:SetScript("OnEnter", function (self)
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
	GameTooltip:AddLine("Stock")
	local window = stockKey and (STOCK[stockKey] or WINDOWS[stockKey])
	if window then
		GameTooltip:AddLine("Opens the game's own " .. window.label .. " window.", 1, 1, 1, true)
		local why = window.blocked and window.blocked()
		if why then GameTooltip:AddLine(why, 1, 0.33, 0.33, true) end
	else
		local what = bySpell[J.view.section or ""]
		local name, why
		if what then name, why = what() end
		GameTooltip:AddLine(name and "Opens the game's own " .. name .. " window." or why or "The game has no window of its own for this page.", 1, 1, 1, true)
		if name and InCombatLockdown() then GameTooltip:AddLine("The game doesn't let an addon open it in combat. Your spellbook does.", 1, 0.33, 0.33, true) end
	end
	GameTooltip:Show()
end)
stockButton:SetScript("OnLeave", function () GameTooltip:Hide() end)

local function setOn(key, on)
	JournalDB.tofuRedirect = JournalDB.tofuRedirect or {}
	JournalDB.tofuRedirect[key] = on and true or false
	applyBindings()
	updateBar()
end

openWith:SetScript("OnClick", function (self)
	if shownKey then setOn(shownKey, self:GetChecked() and true or false) end
end)
openWith:SetScript("OnEnter", function (self)
	if not shownKey then return end
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
	GameTooltip:AddLine("Open with the key")
	GameTooltip:AddLine("Checked: the " .. WINDOWS[shownKey].label .. " key and menu bar button open this page. Unchecked: they open the game's own window. For every character on this account.", 1, 1, 1, true)
	GameTooltip:Show()
end)
openWith:SetScript("OnLeave", function () GameTooltip:Hide() end)

J.On("VIEW", updateBar)
J.On("STOCK_CHANGED", updateBar)
-- The game locks secure buttons in combat, just after the first of these.
local combat = CreateFrame("Frame")
combat:RegisterEvent("PLAYER_REGEN_DISABLED")
combat:RegisterEvent("PLAYER_REGEN_ENABLED")
combat:SetScript("OnEvent", function (_, event)
	if event == "PLAYER_REGEN_ENABLED" then updateBar() return end
	caster:Hide()
	if stockKey == nil then J.SetEnabled(stockButton, false) end
end)
-- The server's answer says whether the check box shows and whether saved switch-offs count.
J.On("READY", function ()
	applyBindings()
	updateBar()
end)
J.frame:HookScript("OnShow", updateBar)
J.frame:HookScript("OnHide", updateBar)

-----------------------------------------
-- setup and /jredirect

J.On("LOGIN", function ()
	JournalDB.tofuRedirect = JournalDB.tofuRedirect or {}
	wrapClick("AchievementMicroButton", "achievements")
	wrapClick("LFDMicroButton", "lfd")
	wrapClick("HelpMicroButton", "help")
	wrapClick("SocialsMicroButton", "social")
	wrapClick("TalentMicroButton", "talents")
	wrapClick("GameTimeFrame", "calendar")
	if GameTimeFrame then
		-- As the game does at a click: the blinking for a new invitation ends.
		GameTimeFrame:HookScript("OnClick", function (self)
			if not isOn("calendar") or not self.flashInvite then return end
			self.flashInvite = false
			GameTimeCalendarInvitesTexture:Hide()
			GameTimeCalendarInvitesGlow:Hide()
		end)
	end
	local slash = SlashCmdList.CALENDAR
	SlashCmdList.CALENDAR = function (...) if isOn("calendar") then openKey("calendar") elseif slash then slash(...) end end
	wrapMouse(PVPMicroButton, "pvp", PVPMicroButton_SetPushed, PVPMicroButton_SetNormal)
	wrapMouse(CharacterMicroButton, "character", CharacterMicroButton_SetPushed, CharacterMicroButton_SetNormal)
	applyBindings()
end)

local function status()
	local parts = {}
	for _, key in ipairs(ORDER) do
		table.insert(parts, key .. " " .. (isOn(key) and "on" or "off"))
	end
	J.Print("the keys and menu bar buttons open the Journal for: " .. table.concat(parts, ", ") .. ". |cffffd200/jredirect <" .. table.concat(ORDER, "|") .. "|all> <on|off>|r changes it.")
end

SLASH_JOURNALREDIRECT1 = "/jredirect"
SlashCmdList.JOURNALREDIRECT = function (msg)
	if not toggleShown() then
		J.Print("the keys and menu bar buttons always open the Journal on this server. Use the Stock button in the Journal for the game's own window.")
		return
	end
	local what, onoff = tostring(msg or ""):lower():match("^%s*(%S*)%s*(%S*)")
	if (what == "all" or WINDOWS[what]) and (onoff == "on" or onoff == "off") then
		for _, key in ipairs(ORDER) do
			if what == "all" or what == key then
				JournalDB.tofuRedirect = JournalDB.tofuRedirect or {}
				JournalDB.tofuRedirect[key] = onoff == "on"
			end
		end
		applyBindings()
		updateBar()
	end
	status()
end
