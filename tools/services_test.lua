-- Character Services' Identity view (TofuServices.lua) on the smoke test's stand-in for the game: the four cards, Change Character, and Restore Character with its list; then My Characters with the shelf. Runs addon_smoke_test.lua with its own server answers and its own steps in place of the others. Run: lua tools/services_test.lua addon/Journal (Lua 5.3 or later); expected: services test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local function swap(find, with)
	local a, b = source:find(find, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. find)
	source = source:sub(1, a - 1) .. with .. source:sub(b + 1)
end
swap('	elseif cmd == "SVCS" then', [==[
	elseif cmd == "SVCL" then
		list("SVCL", req, tostring(#DELETED), DELETED)
	elseif cmd == "SVCC" then
		list("SVCC", req, tostring(#ROSTER), ROSTER)
	elseif cmd == "CHF" then
		list("CHF", req, tostring(#FIGURES), FIGURES)
	elseif cmd == "SVCS" and STATE then
		list("SVCS", req, #STATE .. ":1", STATE)
	elseif cmd == "SVCS" then]==])
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, sent = sent, errors = function () return errors end, tips = function () return tipLines end, popup = function () return popup end, clear = function () popup = nil tipLines = {} GameTooltip.__text = "" end })
]==]

DELETED, ROSTER, FIGURES = {}, {}, {}
date = date or os.date
function CHECK(t)
	local J = Journal
	local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
	local function shows(what) return t.find(function (f) return f.__kind == "FontString" and f:IsVisible() and plain(f.__text):find(what, 1, true) ~= nil end) end
	local function button(label) return t.find(function (f) return f.__kind == "Button" and f:IsVisible() and f:GetText() == label end) end
	local function click(label) local b = assert(button(label), "no button " .. label) assert(b:IsEnabled(), label .. " is gray") b.__scripts.OnClick(b) t.tick(1) end
	local function lastSent(p) for i = #t.sent, 1, -1 do if t.sent[i]:find(p) then return true end end end
	local function hover(label) t.clear() local b = assert(button(label), "no button " .. label) b.__scripts.OnEnter(b) return plain(table.concat(t.tips(), " / ")) end
	local function open(rows)
		STATE = { "account,TEST", "unstuck,0", "migrate,1", "changeCost,0", "factionCost,0", "xp,-1", "xpMax,20" }
		for _, r in ipairs(rows) do table.insert(STATE, r) end
		J.OpenSection("dungeons", true) t.tick(0.5) J.OpenSection("services") t.tick(1.5)
	end

	local function view(name)
		local text = assert(t.find(function (f) return f.__kind == "FontString" and f:IsVisible() and plain(f.__text) == name end), "no view " .. name)
		local b = text.__parent
		b.__scripts.OnClick(b) t.tick(1)
	end

	t.step("the four cards", function ()
		open({ "pending,-", "restore,1", "restoreDays,3", "restoreCount,2" })
		for _, title in ipairs({ "Change Character", "Restore Character", "Move to Another Account" }) do assert(shows(title), "no card " .. title) end
		assert(shows("Join the "), "no faction card")
		assert(not button("Change Name") and not button("Change Race"), "an old button is still there")
		assert(shows("in the last 3 days") and shows("2 can be restored"), "the restore card's text")
		local tip = hover("Change Character")
		for _, what in ipairs({ "Name", "Race", "Gender", "hair" }) do assert(tip:find(what), "Change Character's hover lacks " .. what .. ": " .. tip) end
		tip = hover("Restore Character")
		for _, what in ipairs({ "guild", "arena teams", "calendar", "GM tickets", "invite" }) do assert(tip:find(what), "Restore Character's hover lacks " .. what .. ": " .. tip) end
	end)
	t.step("Change Character", function ()
		click("Change Character")
		t.popup().data.run() t.tick(0.5)
		assert(lastSent("^SVCX:%d+:change$"), "change not sent")
		open({ "pending,change", "restore,1", "restoreDays,3", "restoreCount,1" })
		assert(shows("Waiting.") and button("Cancel Change"), "a waiting change doesn't show")
		assert(not button("Change Faction"):IsEnabled(), "two changes at once")
		assert(button("Restore Character"):IsEnabled(), "a waiting change blocks restoring")
	end)
	t.step("Restore Character", function ()
		DELETED = { "77,Zhaal,62,2,0,1,187200,0", "78,Bankalt,1,1,1,8,32400,1", "79,Ghost,5,1,0,8,0,0" }
		open({ "pending,-", "restore,1", "restoreDays,3", "restoreCount,3" })
		click("Restore Character")
		assert(shows("Zhaal") and shows("Level 62 Orc"), "no character in the list")
		assert(shows("2 days 4 hours left") and shows("9 hours left"), "time left")
		assert(shows("Name taken"), "a taken name isn't marked")
		click("Restore")
		t.popup().data.run() t.tick(0.5)
		assert(lastSent("^SVCX:%d+:restore:77$"), "restore not sent")
		click("Back")
		assert(not shows("Zhaal"), "Back doesn't close the list")
	end)
	t.step("nothing to restore, and turned off", function ()
		DELETED = {}
		open({ "pending,-", "restore,1", "restoreDays,3", "restoreCount,0" })
		assert(shows("None to restore") and not button("Restore Character"):IsEnabled(), "lit with nothing to restore")
		open({ "pending,-", "restore,0" })
		assert(shows("Not offered now") and not button("Restore Character"):IsEnabled(), "lit while off")
		assert(hover("Restore Character"):find("turned off"), "the hover doesn't say why")
	end)
	t.step("My Characters", function ()
		ROSTER = { "1,Collector,80,6,0,11,0,1,0,0", "2,Emberlyn,80,10,1,8,0,0,0,0", "3,Oldwick,71,5,0,5,1,0,0,0", "4,Newborn,1,2,0,1,1,0,0,1" }
		FIGURES = { "2,1180,1876,3204", "3,655,1213,1480" }
		J.GearScore = function () return 5120, 232.4, true end
		GetTotalAchievementPoints = function () return 4315 end
		open({ "pending,-", "shelf,1", "maxActive,9" })
		view("My Characters")
		assert(lastSent("^CHF:%d+$"), "figures not asked for")
		assert(shows("80 Collector (you)") and shows("80 Emberlyn") and shows("71 Oldwick"), "level, then name")
		assert(shows("4,315   iLvl 232.4   GS 5,120"), "the client's own figures")
		assert(shows("1,180   iLvl 187.6   GS 3,204") and shows("655   iLvl 121.3   GS 1,480"), "the server's figures")
		assert(shows("1 Newborn   Dead (Oathfallen)"), "a dead one isn't marked")
		for _, word in ipairs({ "Level 71", "Level 1 ", "Blood Elf Mage" }) do assert(not shows(word), "still says " .. word) end
		assert(shows("Changes show at the next character screen.") and shows("Stored, not deleted."), "footers")
		click("Take")
		assert(lastSent("^SVCX:%d+:take:3$"), "take not sent")
	end)
	t.step("a full list", function ()
		open({ "pending,-", "shelf,1", "maxActive,2" })
		view("My Characters")
		assert(shows("Your list is full, so swap one in."), "the full footer")
		click("Swap")
		assert(shows("Swap Oldwick with:") and button("Cancel"), "no pick for the swap")
	end)
	if t.errors() == 0 then print("services test OK") else os.exit(1) end
end
assert(load(source, "@addon_smoke_test.lua"))()
