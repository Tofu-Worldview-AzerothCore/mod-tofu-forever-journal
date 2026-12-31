-- The headings, rows, and links of every side panel (CoreRows.lua) on the smoke test's stand-in for the game: what a click does, what stays open, every look on every page, going back to one, and /jlook. Run from the repo's root: lua5.4 tools/panel_rows_test.lua
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local file = assert(io.open("tools/addon_smoke_test.lua"))
local source = file:read("*a")
file:close()
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, errors = function () return errors end })
]==]
date = date or os.date

function CHECK(t)
	local J, tick = Journal, t.tick
	local function eq(got, want) assert(got == want, "got: " .. tostring(got) .. "\nwant: " .. tostring(want)) end
	local function at(b) local out = {} for i = 1, 3 do out[i] = string.format("%.2f", (select(i, b.name:GetTextColor()))) end return table.concat(out, " ") end
	local content = CreateFrame("Frame", nil, UIParent)
	content:SetSize(300, 400)
	local turned, drawn, draw = {}, 0, nil
	local host = { content = content, width = 280 }
	J.CreatePanelRows(host, { page = "test", folds = function () return turned end, redraw = function () drawn = drawn + 1 if draw then draw() end end })
	local function begin() host.Reset() host.y = 0 end
	local function click(b) b.__scripts.OnClick(b, "LeftButton") end

	t.step("a section: open at first, a long one closed, and what was clicked stays", function ()
		local open, long
		draw = function () begin() open = host.Fold("a", "Bosses", "3", nil, 3) long = host.Fold("b", "Loot", "11", nil, J.PANEL_LONG + 1) end
		draw()
		assert(open and not long, "how they start")
		local heads = {}
		t.find(function (f) if rawget(f, "fold") and rawget(f, "__parent") == content then heads[f.fold] = f end return false end)
		click(heads.a)
		click(heads.b)
		assert(not open and long and drawn == 2, "a click doesn't turn them")
		click(heads.a)
		assert(open and next(turned) == "b", "back as it was, nothing is kept")
	end)
	t.step("rows: a link is gold, what only tells is white, locked and dim are gray", function ()
		begin()
		local went = 0
		local link, plain, locked = host.Row({ text = "Link", click = function () went = went + 1 end }), host.Row({ text = "Plain" }), host.Row({ text = "Locked", locked = true, click = function () end })
		eq(at(link), "1.00 0.82 0.00")
		eq(at(plain), "1.00 1.00 1.00")
		assert(at(locked) == string.format("%.2f %.2f %.2f", unpack(J.LOCKED_TEXT_COLOR)) and locked.lock:IsShown() and not link.lock:IsShown(), "a locked one")
		click(link)
		click(plain)
		eq(went, 1)
		assert(host.y >= 3 * 22, "the rows are over each other: " .. host.y)
		begin()
		assert(not host.Row({ text = "Again" }).lock:IsShown(), "a row used again keeps the padlock")
	end)
	t.step("a row that opens: by itself, and only by its arrow when a click leads elsewhere", function ()
		local open
		draw = function () begin() open = host.Opens("x", { text = "Vendors" }) end
		draw()
		assert(not open, "open at first")
		click(host.rows.items[1])
		assert(open, "a click doesn't open it")
		local went
		draw = function () begin() open = host.Opens("y", { text = "Quest", click = function () went = true end }) end
		draw()
		click(host.rows.items[1])
		assert(went and not open, "the row leads somewhere")
		click(host.rows.items[1].arrow)
		assert(open, "its arrow opens it")
		draw = nil
	end)
	t.step("the links lead to the thing's page", function ()
		local function led(where, name, o)
			local was, got = where[name], nil
			where[name] = function (...) got = { ... } end
			begin()
			click(host.Row(o))
			where[name] = was
			return assert(got, name .. " isn't called")
		end
		eq(led(Journal, "OpenQuest", J.QuestRow(167, "Oh Brother..."))[1], 167)
		eq(led(Journal, "OpenAchievement", J.AchievementRow(6))[1], 6)
		eq(led(J, "OpenInstance", J.InstanceRow(41, "The Steamvault", { tab = "map" }))[2].tab, "map")
		eq(led(J, "OpenVendor", J.VendorRow("T", 5, { name = "V", zone = "Dalaran", era = 0 }))[3].name, "V")
		eq(led(J, "OpenItemClick", J.ItemRow(2840))[1], 2840)
	end)
	t.step("one page back to an old look, and every page", function ()
		local function height() begin() host.Row({ text = "Row", icon = "x", click = function () end }) return host.y end
		local new = height()
		J.PANEL_LOOK_OF.test = "tiles"
		assert(J.PanelLook("test") == J.PANEL_LOOKS.tiles and J.PanelLook("other") == J.PANEL_LOOKS.standard and height() > new, "one page")
		J.PANEL_LOOK_OF.test = nil
		J.PANEL_LOOK = "pane"
		assert(J.PanelLook("other") == J.PANEL_LOOKS.pane, "every page")
		begin()
		assert(host.Fold("b", "Loot", "11", nil, 99), "a look without folds hides nothing")
		J.PANEL_LOOK = "standard"
		eq(height(), new)
	end)
	t.step("/jlook: every look on every page, and off", function ()
		for look in pairs(J.PANEL_LOOKS) do
			SlashCmdList.JOURNALLOOK(look)
			assert(J.PanelLook("anything") == J.PANEL_LOOKS[look], look)
			for _, top in ipairs(J.TopTabs()) do for _, key in ipairs(top.subs) do if key ~= "profoverview" then J.OpenSection(key, false) tick(1) end end end
		end
		J.OpenSection("events", false)
		tick(1)
		SlashCmdList.JOURNALLOOK("off")
		SlashCmdList.JOURNALLOOK("ledger here")
		assert(J.PanelLook("events") == J.PANEL_LOOKS.ledger and J.PanelLook("quests") == J.PANEL_LOOKS.standard, "one page only")
		SlashCmdList.JOURNALLOOK("nonsense")
		SlashCmdList.JOURNALLOOK("off")
		assert(J.PanelLook("events") == J.PANEL_LOOKS.standard and not JournalDB.panelLooks, "off")
	end)
	print(t.errors() == 0 and "panel rows test OK" or "panel rows test FAILED")
end
assert(load(source, "addon_smoke_test.lua"))()
