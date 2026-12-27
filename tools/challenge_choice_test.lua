-- A new character's first question on the board (TofuChallenges.lua, A.ChallengeChoice) on the smoke test's stand-in for the game: the page opens by itself and comes back, "never" asks twice, "yes" leads to the board, and one Take is the answer. Runs addon_smoke_test.lua with its own server answers and its own steps in place of the others. Run: lua tools/challenge_choice_test.lua addon/Journal (Lua 5.3 or later); expected: challenge choice test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local function swap(find, with)
	local a, b = source:find(find, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. find)
	source = source:sub(1, a - 1) .. with .. source:sub(b + 1)
end
swap('	elseif cmd == "CHL" then', [==[
	elseif cmd == "CHLQ" then
		reply("CHLQR:" .. req .. ":0:" .. (UNDECIDED and 1 or 0)) reply("CHLQE:" .. req)
	elseif cmd == "CHLA" then
		ANSWER = args[3]
		UNDECIDED = false
		reply("CHLAR:" .. req .. ":ok:-") reply("CHLAE:" .. req)
	elseif cmd == "CHL" and UNDECIDED ~= nil then
		list("CHL", req, "4:1:60005:0:Rhonin:" .. (UNDECIDED and 2 or 0), {
			"C,0,80,7,0,60000,-1,Hardcore,%25s the Unfallen", "R,0,If you die it is over.", "C,14,80,1,0,60006,-1,Exiled,-", "C,10,0,0,0,0,-1,Progression,-",
			"S,1,Tester,0,1,1,0,0,0,0,-1", "T,0,Classic start,Molten Core", "T,18,Ruby Sanctum cleared,nothing",
		})
	elseif cmd == "CHL" then]==])
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, textShown = textShown, buttonShown = buttonShown, errors = function () return errors end })
]==]

function CHECK(t)
	local J, tick = Journal, t.tick
	local function press(name) local b = assert(t.buttonShown(name), "no button " .. name) b.__scripts.OnClick(b) tick(1) end
	local level, visible = UnitLevel, UIParent.IsVisible
	UnitLevel = function (unit) return unit == "player" and 1 or level(unit) end
	UIParent.IsVisible = function () return true end
	local function start() UNDECIDED, ANSWER = true, nil J.Fire("READY") tick(4) end
	t.step("the page opens by itself and comes back", function ()
		start()
		assert(J.frame:IsShown() and J.view.section == "challenges" and t.textShown("^Does Tester take challenges%?$"), "not asked")
		J.frame:Hide() tick(3)
		assert(J.frame:IsShown() and t.textShown("^Does Tester take challenges%?$"), "closed for good")
		J.OpenSection("mounts", true) tick(3)
		assert(J.view.section == "challenges", "another page kept it away")
	end)
	t.step("never asks twice", function ()
		press("No, I never want any")
		assert(not ANSWER and t.textShown("^No challenges, ever%?$"), "not asked again")
		press("Back")
		assert(t.textShown("^Does Tester take challenges%?$"), "Back")
		press("No, I never want any") press("Yes, never") tick(2)
		assert(ANSWER == "none" and not t.textShown("take challenges%?$") and not t.buttonShown("Take none"), "never: " .. tostring(ANSWER))
		J.frame:Hide() tick(3)
		assert(not J.frame:IsShown(), "it still comes back")
	end)
	t.step("yes leads to the board, and one Take is the answer", function ()
		start()
		press("Yes, I want challenges")
		assert(not ANSWER and t.buttonShown("Take none") and not t.textShown("take challenges%?$"), "the board")
		press("Take none")
		assert(t.textShown("^No challenges, ever%?$"), "Take none")
		press("Back") press("Yes, I want challenges")
		for _, name in ipairs({ "Hardcore", "Progression" }) do
			local card = assert(t.find(function (f) return f.__kind == "Button" and rawget(f, "pick") and f.pick.name == name and f:IsVisible() end), "no card " .. name)
			card.__scripts.OnClick(card)
		end
		press("Take 2")
		assert(t.textShown("What you leave out can't be taken later%.$"), "the warning")
		local ask = t.find(function (f) return rawget(f, "accept") and rawget(f, "cancel") and f:IsVisible() end)
		ask.accept.__scripts.OnClick(ask.accept) tick(2)
		assert(ANSWER == "0.10" and not t.buttonShown("Take none") and not t.buttonShown("Take"), "the answer: " .. tostring(ANSWER))
	end)
	t.step("past level 1 it stops", function ()
		start()
		UnitLevel = level
		J.frame:Hide() tick(3)
		assert(not J.frame:IsShown() and not Journal.Accomplish.ChallengeChoice.open, "it still comes back")
	end)
	UIParent.IsVisible = visible
	assert(t.errors() == 0, "errors in the steps above")
	print("challenge choice test OK")
end

assert(load(source, "addon_smoke_test.lua"))()
