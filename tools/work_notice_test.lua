-- The Work in Progress notice of whole top tabs and single sub-tabs (notice in J.TOP_TABS and J.TOFU_TABS, showNotice in Frame.lua), on the smoke test's stand-in for the game: which sub-tabs have it, that Okay closes it, when it comes back, that it lies above everything on the page, and that the Open button of Professions, which has none, shows at once. Runs addon_smoke_test.lua with its own step in place of the others. Run: lua tools/work_notice_test.lua addon/Journal (Lua 5.3 or later); expected: work notice test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local file = assert(io.open("tools/addon_smoke_test.lua"))
local source = file:read("*a")
file:close()
-- One profession of the character's own on Primary, so that the page has its Open button.
do
	local a = assert(source:find('\n\telseif cmd == "PROF" then', 1, true), "addon_smoke_test.lua no longer answers PROF")
	local b = assert(source:find('\n\telseif cmd == "PROFL" then', a, true), "addon_smoke_test.lua no longer answers PROFL")
	source = source:sub(1, a) .. '\telseif cmd == "PROF" then\n\t\tlist("PROF", req, "2:3", { "S,171,1,120,150,Alchemy", "V,171,E,1,3,0,0,0,0" })' .. source:sub(b)
end
-- The login and the opening of the window stay; this test's own steps replace the rest.
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, errors = function () return errors end })
]==]

-- By top tab, or by sub-tab where only one has it.
local NOTICED = { statistics = "Statistics", pve = "Dungeons & Raids", emblems = "Badges and Emblems", profpath = "Leveling Path", charpet = "Pet", companions = "Mounts & Companions", report = "Report an Issue" }

date = os.date

function CHECK(t)
	local errors = t.errors
	local J = Journal
	local function title() return t.find(function (f) return f.__kind == "FontString" and f.__text == "Work in Progress" and f:IsVisible() end) end
	local function okay() return t.find(function (f) return f.__kind == "Button" and f:IsVisible() and f.__text == (OKAY or "Okay") end) end
	local function close() local b = assert(okay(), "no Okay button") b.__scripts.OnClick(b) t.tick(1) end
	local function under(f, host) while f do if f == host then return true end f = f.__parent end end

	t.step("the notice shows on every sub-tab of PvE: Dungeons & Raids, on each page that is not finished, and on no other", function ()
		local seen = 0
		for _, top in ipairs(J.TopTabs()) do
			for _, key in ipairs(top.subs) do
				J.OpenSection(key, true)
				t.tick(1)
				local name = NOTICED[key] or NOTICED[top.key]
				assert(J.NoticeShown() == (name ~= nil), key .. ": notice " .. tostring(J.NoticeShown()))
				if name then
					seen = seen + 1
					assert(title(), key .. ": no title")
					assert(t.find(function (f) return f.__kind == "FontString" and f:IsVisible() and f.__text and (f.__text:find(name .. " is still being built.", 1, true) or f.__text:find(name .. " works, but it still needs one last audit", 1, true)) end), key .. ": wrong text")
					local cover = okay().__parent.__parent
					local above = t.find(function (f) return f.__kind ~= "FontString" and f.__kind ~= "Texture" and f:IsVisible() and under(f, J.content) and not under(f, cover) and f:GetFrameLevel() >= cover:GetFrameLevel() end)
					assert(not above, key .. ": a " .. tostring(above and above.__kind) .. " lies above the notice")
					close()
					assert(not J.NoticeShown() and not title(), key .. ": Okay didn't close it")
				end
			end
		end
		assert(seen == 7, seen .. " sub-tabs have it")
	end)
	t.step("it stays closed while the sub-tab stays open, and comes back at the next opening", function ()
		J.OpenSection("dungeons", true) t.tick(1) close()
		J.OpenSection("dungeons", true) t.tick(1)
		assert(not J.NoticeShown(), "back after a click on the shown sub-tab")
		J.OpenSection("emblems", true) t.tick(1)
		assert(J.NoticeShown(), "not on the next sub-tab") close()
		J.OpenSection("dungeons", true) t.tick(1)
		assert(J.NoticeShown(), "not back on Dungeons & Raids") close()
		J.frame:Hide() J.frame:Show() t.tick(1)
		assert(J.NoticeShown(), "not back when the window opens again") close()
		J.OpenInstance(6) t.tick(1)
		assert(J.view.section == "dungeons" and J.view.page == "instance", "the dungeon's page did not open")
		assert(not J.NoticeShown(), "back on a dungeon's page")
	end)
	t.step("the Stock button of Professions opens the profession shown, and none on Leveling Path", function ()
		local spellInfo = GetSpellInfo
		GetSpellInfo = function (id) if id == 2259 then return "Alchemy", "", "Interface\\Icons\\X" end return spellInfo(id) end
		J.OpenSection("professions", true) t.tick(2)
		local open = assert(JournalTofuStockSpell, "no button over Stock")
		assert(not J.NoticeShown() and open:IsShown() and open.opens == "Alchemy", "Stock on Primary: " .. tostring(open.opens))
		J.OpenSection("profpath", true) t.tick(2)
		assert(J.NoticeShown() and not open:IsShown(), "Stock opens a profession on Leveling Path")
		J.OpenSection("professions", true) t.tick(2)
		assert(not J.NoticeShown() and open:IsShown(), "the notice of Leveling Path stayed on Primary")
		GetSpellInfo = spellInfo
		if errors() == 0 then print("work notice test OK") end
	end)
end

local run = assert(load(source, "smoke"))
run()
