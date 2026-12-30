-- The sub-tabs of every top tab in one row (fitSubs in Frame.lua), with the widths they have in the game: at small counts, at two digits, and with everything complete, whichever sub-tab is shown; that the shown one gives up its percentages only when the row would be too long, that a second row is still there for a row nothing else fits, and that a narrow screen gets the window smaller. On the smoke test's stand-in for the game, with its own steps in place of the others. Run: lua tools/tab_row_test.lua addon/Journal (Lua 5.3 or later); expected: tab row test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, methods = methods, find = find, errors = function () return errors end })
]==]

-- The letters of the tabs' font, from tools/layout_geometry.lua.
local WIDTHS = {}
for n in assert(read("tools/layout_geometry.lua"):match("local WIDTHS = { (.-) }")):gmatch("%d+") do table.insert(WIDTHS, tonumber(n)) end
local function plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
-- TabButtonTemplate: two ends of 16, the text (size 10, 16% wider on the screen), and the 4 that J.CreateTab adds.
local WIDER = 1
local function tabWidth(text)
	local sum = 0
	for i = 1, #text do sum = sum + WIDTHS[text:byte(i) - 31] end
	return 36 + sum * 0.01 * 1.16 * WIDER
end

date = os.date

function CHECK(t)
	local J = Journal
	local stock = t.methods.GetWidth
	t.methods.GetWidth = function (self)
		if self.__kind == "Button" and rawget(self, "__parent") == J.subBar then return tabWidth(plain(self:GetText() or "")) end
		return stock(self)
	end
	local oneRow = J.subBar:GetHeight()
	-- Counts of every sub-tab that has them (none on Character and Server) at a share of its total; quests are the longest shared numbers there are.
	local function fill(share)
		for _, top in ipairs(J.TopTabs()) do
			for _, key in ipairs(top.key ~= "character" and top.key ~= "info" and top.subs or {}) do
				local total = key == "quests" and 5952 or key == "achievements" and 2888 or key == "mounts" and 1575 or key == "pets" and 1575 or 188
				local c = { math.floor(total * share), total }
				Journal.SetTabProgress(key, c[1], c[2], "", { H = { done = c[1], total = c[2] }, A = { done = c[1], total = c[2] } })
			end
		end
	end
	local function shownLabel()
		local tab = t.find(function (f) return f.__kind == "Button" and rawget(f, "__parent") == J.subBar and f:IsVisible() and f.__selected == true end)
		return tab and plain(tab:GetText()) or "none"
	end
	for _, share in ipairs({ 0.01, 0.55, 1 }) do
		t.step("one row whichever sub-tab is shown, at " .. share * 100 .. "%", function ()
			J.SetMasterView("E")
			for _, top in ipairs(J.TopTabs()) do
				for _, key in ipairs(top.subs) do
					J.OpenSection(key, true)
					fill(share)
					assert(J.subBar:GetHeight() == oneRow, key .. ": a second row")
				end
			end
		end)
	end
	t.step("the shown sub-tab keeps its percentages while the row fits, and gives them up when it doesn't", function ()
		J.OpenSection("pvpbg", true)
		fill(0.01)
		assert(shownLabel() == "Battlegrounds (1/188, 0% | 1/188, 0%)", shownLabel())
		fill(1)
		assert(shownLabel() == "Battlegrounds (188/188 | 188/188)", shownLabel())
		fill(0.01)
		assert(shownLabel() == "Battlegrounds (1/188, 0% | 1/188, 0%)", "they don't come back: " .. shownLabel())
	end)
	t.step("a row that nothing else fits still goes on in a second one", function ()
		WIDER = 2
		fill(1)
		assert(J.subBar:GetHeight() > oneRow, "no second row")
		WIDER = 1
		fill(1)
		assert(J.subBar:GetHeight() == oneRow, "the second row stays")
	end)
	t.step("a screen narrower than the window gets it smaller, a wider one doesn't", function ()
		local scale
		J.frame.SetScale = function (_, s) scale = s end
		local width = UIParent.GetWidth
		for wide, want in pairs({ [1024] = 1024 / 1220, [1229] = 1, [1365] = 1 }) do
			UIParent.GetWidth = function () return wide end
			J.frame:Hide()
			J.OpenSection("pvpbg", true)
			assert(math.abs(scale - want) < 0.001, wide .. ": " .. tostring(scale))
		end
		UIParent.GetWidth = width
	end)
	t.methods.GetWidth = stock
	if t.errors() > 0 then error(t.errors() .. " error(s)", 0) end
	print("tab row test OK")
end

assert(load(source, "=tools/addon_smoke_test.lua"))()
