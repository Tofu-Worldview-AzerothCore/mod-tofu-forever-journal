-- The Journal starts over when it closes (CoreReset.lua), on the smoke test's stand-in for the game. Every page is written down as a new character sees it; then whatever can be clicked on it is clicked at random, the Journal is closed and opened, and the page has to be the same again. Run it as the smoke test; expected: start over test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local file = assert(io.open("tools/addon_smoke_test.lua"))
local source = file:read("*a")
file:close()
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, frames = allFrames, menu = function () local m = lastMenu lastMenu = nil return m end, errors = function () return errors end })
]==]
date = os.date
local failed = false
local TRIES, CLICKS = tonumber(os.getenv("TRIES")) or 2, 14
-- Buttons that do something in the world, or leave the page: not what a page looks like.
local NEVER = { "^Sync", "^Auto%-sync", "^Leave", "^Join", "^Queue", "^Enter", "^Take", "^Craft", "^Resume", "^Stop", "^Got It", "^Stock", "^Viewing", "^Hide locked", "^Pause", "^Buy", "^Use ", "^Summon", "^Dismiss", "^Every Rank", "^Show Dividers", "^Hide Basic Passives", "^Pin", "^Unpin", "^Favorite", "^Unfavorite", "^Add Friend", "^Okay", "^Set as goal", "^Stop tracking", "^Auto%-summon", "^Track" }
-- Pages left out, and why.
local WAITING = { profoverview = "nothing: the stand-in has no answer for it" }
local ONLY = os.getenv("ONLY")

-- What Equipment draws the character with, who has nothing on: a link to a currency opens that page without waiting for its items.
EQUIPMENT_SET_IGNORED_SLOT = 1
for _, name in ipairs({ "GetInventoryItemLink", "GetInventoryItemTexture", "GetInventoryItemBroken", "IsInventoryItemLocked", "CooldownFrame_SetTimer", "ResetCursor", "CursorHasItem", "GetEquipmentSetInfo", "GetEquipmentSetInfoByName" }) do _G[name] = _G[name] or function () end end
GetInventoryItemCount = GetInventoryItemCount or function () return 0 end
GetInventoryItemCooldown = GetInventoryItemCooldown or function () return 0, 0, 1 end
UnitHasRelicSlot = UnitHasRelicSlot or function () return false end
GetNumEquipmentSets = GetNumEquipmentSets or function () return 0 end
GetNumSkillLines = GetNumSkillLines or function () return 0 end

function CHECK(t)
	local J = Journal
	local PAGES = {}
	for _, top in ipairs(J.TopTabs()) do for _, key in ipairs(top.subs) do if not WAITING[key] and (not ONLY or key == ONLY) then table.insert(PAGES, key) end end end
	local function inside(f, root)
		while f do if f == root then return true end f = rawget(f, "__parent") end
		return false
	end
	-- Everything on the page that a player could tell apart, in the order it was made.
	local function look()
		local out = {}
		for _, f in ipairs(t.frames) do
			if f:IsVisible() and inside(f, J.content) then
				local kind = f.__kind
				if kind == "FontString" and f.__text ~= "" then table.insert(out, "text " .. (f.__text:gsub("%d+[dhms] ?%d*[hms]?", "a time"):gsub("in %d+ days?", "in days"):gsub("%d+ days? left", "days left")))
				elseif kind == "Button" and (rawget(f, "__text") or "") ~= "" then table.insert(out, "button " .. f.__text .. (rawget(f, "__selected") and " (picked)" or ""))
				elseif kind == "CheckButton" then table.insert(out, "check " .. tostring(rawget(f, "__checked")))
				elseif kind == "EditBox" then table.insert(out, "box " .. (f.__text or ""))
				elseif kind == "ScrollFrame" then table.insert(out, "scrolled " .. (rawget(f, "__vscroll") or 0) .. " " .. (rawget(f, "__offset") or 0))
				elseif rawget(f, "__creature") then table.insert(out, "creature " .. tostring(f.__creature)) end
			end
		end
		table.sort(out)
		return out
	end
	local function open(key)
		J.OpenSection(key, false)
		t.tick(2)
		return look()
	end
	local function close() J.frame:Hide() t.tick(0.3) end
	local function differ(a, b)
		local n, out = {}, {}
		for _, s in ipairs(a) do n[s] = (n[s] or 0) + 1 end
		for _, s in ipairs(b) do n[s] = (n[s] or 0) - 1 end
		for s, c in pairs(n) do if c ~= 0 then table.insert(out, (c > 0 and "  missing: " or "  new: ") .. s) end end
		table.sort(out)
		return out
	end
	local function mess(key)
		local said = {}
		for _ = 1, CLICKS do
			if J.view.section ~= key then J.OpenSection(key, false) t.tick(0.5) end
			local can = {}
			for _, f in ipairs(t.frames) do
				local click = (f.__kind == "Button" or f.__kind == "CheckButton") and f.__scripts.OnClick
				if click and not rawget(f, "SetOn") and f.__enabled ~= false and f:IsVisible() and inside(f, J.content) then
					local label, never = f.__text ~= "" and f.__text or type(rawget(f, "label")) == "table" and f.label.__text or "", false
					for _, p in ipairs(NEVER) do never = never or label:find(p) ~= nil end
					if not never then table.insert(can, { f, label }) end
				end
			end
			if #can == 0 then break end
			local f = can[math.random(#can)]
			if f[1].__kind == "CheckButton" then f[1].__checked = not rawget(f[1], "__checked") and 1 or nil end
			table.insert(said, f[2])
			local ok, err = pcall(f[1].__scripts.OnClick, f[1], "LeftButton")
			if not ok and os.getenv("LOUD") then print("  a click failed: " .. tostring(err)) end
			-- A menu that opened: one of its choices.
			local choices = {}
			for _, i in ipairs(t.menu() or {}) do if i.func and not i.disabled and not i.isTitle then table.insert(choices, i) end end
			local choice = choices[1] and choices[math.random(#choices)]
			if choice then pcall(choice.func, choice, choice.arg1, choice.arg2, choice.checked) end
			t.tick(0.2)
		end
		-- A search, a filter, and a scrolled list as well.
		for _, f in ipairs(t.frames) do
			if f:IsVisible() and inside(f, J.content) then
				if f.__kind == "EditBox" and rawget(f, "hint") then f:SetText("ar") elseif f.__kind == "ScrollFrame" then f:SetVerticalScroll(40) end
			end
		end
		for _, c in ipairs(J.FilterOf(J.view.section) or {}) do if math.random(2) == 1 then J.SetFilterShown(J.view.section, c.key, not J.FilterShown(J.view.section, c.key)) end end
		t.tick(1)
		return said
	end

	-- What the pages know comes in first, so that a page is compared with itself and not with "Loading".
	J.SetMasterView("E")
	for _, key in ipairs(PAGES) do open(key) end
	close()
	local fresh = {}
	for _, key in ipairs(PAGES) do fresh[key] = open(key) close() end
	for _, key in ipairs(PAGES) do
		math.randomseed(7)
		t.step("start over: " .. key, function ()
			local again = open(key)
			close()
			local moved = differ(fresh[key], again)
			assert(#moved == 0, key .. " differs by itself:\n" .. table.concat(moved, "\n"))
			for n = 1, TRIES do
				open(key)
				local said = mess(key)
				close()
				local d = differ(fresh[key], open(key))
				close()
				if #d > 0 then failed = true print("LEFT OVER on " .. key .. ", try " .. n .. ", after " .. table.concat(said, " | "):sub(1, 400)) for i = 1, math.min(12, #d) do print(d[i]:sub(1, 200)) end break end
			end
		end)
	end
	t.step("what is kept, and what goes back to its default", function ()
		J.OpenSection("mounts") t.tick(1)
		J.OpenSection("pets") t.tick(1)
		J.SetMasterView("H")
		J.OpenSection("dungeons") t.tick(1)
		J.Show({ page = "instance", instance = 6, boss = 3, tab = "loot" }) t.tick(1)
		J.LookAtPlayers(3)
		JournalCharDB.instanceStage, JournalCharDB.tofuProfessions = "model", { line = { { spell = 1, count = 2 } }, organize = "x" }
		JournalCharDB.stats = { pins = { crit = true }, raid = true }
		JournalDB.mapSolid, JournalDB.mapHidden = true, { boss = true }
		J.frame.__scripts.OnHide(J.frame) -- Alt-Z: the frame is still shown
		assert(J.view.boss == 3 and JournalDB.mapSolid, "started over while only hidden")
		J.frame:Show() close()
		local v = J.view
		assert(v.section == "dungeons" and v.page == "home" and v.tab == "overview" and not v.instance and not v.boss, "the dungeon stayed open")
		assert(v.lastSub.collections == "pets" and JournalCharDB.view.lastSub.collections == "pets", "the last sub-tab of a tab is gone")
		assert(J.MasterView() == "H" and JournalDB.masterView == "H", "Viewing is gone")
		assert(not J.ctx.players and not JournalCharDB.instanceStage and not JournalDB.mapSolid and not JournalDB.mapHidden, "a setting stayed")
		assert(#JournalCharDB.tofuProfessions.line == 1 and JournalCharDB.tofuProfessions.line[1].count == 2 and not JournalCharDB.tofuProfessions.organize, "the queue")
		assert(JournalCharDB.stats.pins.crit and not JournalCharDB.stats.raid, "the pins")
		local back, ahead = J.HistorySteps()
		assert(#back == 0 and #ahead == 0, "Back leads somewhere")
		J.OpenSection("pets") t.tick(1)
		assert(#J.HistorySteps() == 0, "Back leads to a page not seen since")
	end)
	if t.errors() > 0 then failed = true end
end
local chunk = assert(load(source, "smoke"))
chunk()

-- The next login, after a crash with the Journal open, from a version that kept Viewing for each character.
JournalCharDB.filters, JournalCharDB.view = { mounts = { vendor = false } }, { section = "dungeons", boss = 3, lastSub = { collections = "pets" } }
JournalCharDB.tofuProfessions = { queue = { [164] = { { spell = 2, count = 1 } } }, organize = "x" }
JournalCharDB.masterView, JournalDB.masterView = "A", nil
JournalDB.boundKey, JournalDB.cacheKey, JournalCharDB.kept = nil, nil, nil
bindings = {}
function CHECK(t)
	local J = Journal
	t.step("a login drops what a crash left, and moves Viewing", function ()
		assert(not JournalCharDB.filters and not J.view.boss and J.view.section == "dungeons" and J.view.lastSub.collections == "pets", "not dropped, or the tab is gone")
		local p = JournalCharDB.tofuProfessions
		assert((p.queue and p.queue[164][1] or p.line[1]).spell == 2 and not p.organize, "an old queue")
		assert(JournalDB.masterView == "A" and not JournalCharDB.masterView, "Viewing not moved")
		JournalCharDB.masterView = "C"
		J.Fire("LOGIN")
		assert(J.MasterView() == "A", "another character changed Viewing by logging in")
	end)
	if t.errors() > 0 then failed = true end
end
chunk()
print(failed and "start over test FAILED" or "start over test OK")
