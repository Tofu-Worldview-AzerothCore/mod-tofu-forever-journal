-- The Skills card (TofuSkills.lua) on the smoke test's stand-in for the game: every heading of the game's own Skills window with something under it is a group, folded headings are opened once, armor and languages have no number, a bonus stands in parentheses, a profession opens its page, the card folds, and a change draws it again. Run: lua tools/skills_test.lua addon/Journal (Lua 5.3 or later); expected: skills test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. "\nCHECK({ step = step, tick = tick, find = find, fire = fire, tips = function () return tipLines end, clear = function () tipLines = {} end, errors = function () return errors end })\n"
date = date or os.date

function CHECK(t)
	local J, step = Journal, t.step
	-- heading, open, then its skills: name, rank, points added for now, bonus, most, description
	local ALL = {
		{ "Professions", true, { "Mining", 412, 0, 0, 450, "Allows a miner to find ore." } },
		{ "Secondary Skills", false, { "Riding", 300, 0, 0, 300, "" }, { "Cooking", 210, 0, 0, 300, "" }, { "Fishing", 100, 5, 0, 150, "" }, { "First Aid", 1, 0, 0, 75, "" } },
		{ "Weapon Skills", true, { "Swords", 400, 0, 0, 400, "" }, { "Defense", 400, 0, 20, 400, "" }, { "Maces", 390, 0, -5, 400, "" } },
		{ "Armor Proficiencies", true, { "Mail", 1, 0, 0, 1, "Allows the wearing of mail armor." } },
		{ "Languages", true, { "Common", 300, 0, 0, 300, "" } },
		{ "Class Skills", true },
	}
	local opened = 0
	local function lines()
		local out = {}
		for _, h in ipairs(ALL) do
			table.insert(out, { h[1], 1, h[2] and 1 or nil, group = h })
			for i = 3, h[2] and #h or 0 do local s = h[i] table.insert(out, { s[1], nil, nil, s[2], s[3], s[4], s[5], nil, nil, nil, nil, nil, s[6] }) end
		end
		return out
	end
	GetNumSkillLines = function () return #lines() end
	GetSkillLineInfo = function (i) return table.unpack(lines()[i], 1, 13) end
	ExpandSkillHeader = function (i) opened = opened + 1 lines()[i].group[2] = true t.fire("SKILL_LINES_CHANGED") end

	local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
	local host = CreateFrame("Frame", nil, UIParent)
	host:SetSize(900, 600)
	host:Show()
	local drawn, card, height = 0, nil, nil
	local function draw() drawn = drawn + 1 height = card:Draw(900, 100) end
	card = J.CreateSkillsCard(host, draw)
	local function cell(name) return t.find(function (f) return f.skill and f:IsVisible() and f.name:GetText() == name end) end
	local function amount(name) return plain(assert(cell(name), "no skill " .. name).amount:GetText()) end
	local function written(what) return t.find(function (f) return f.__kind == "FontString" and f:IsVisible() and f.__text == what end) end

	step("every heading with something under it, folded ones opened once", function ()
		draw()
		t.tick(1) t.tick(1)
		assert(opened == 1 and drawn == 2, "opened " .. opened .. ", drawn " .. drawn) -- the second one is the client's answer to the opening
		for _, h in ipairs({ "Professions", "Secondary Skills", "Weapon Skills", "Armor Proficiencies", "Languages" }) do assert(written(h), "no group " .. h) end
		assert(not written("Class Skills"), "an empty heading")
		assert(height > 200 and card:GetHeight() == height)
	end)
	step("numbers, bonuses, and skills without a number", function ()
		assert(amount("Mining") == "412 / 450" and amount("Riding") == "300 / 300" and amount("Fishing") == "105 / 150", amount("Fishing"))
		assert(amount("Defense") == "400 (+20) / 400" and amount("Maces") == "390 (-5) / 400", amount("Defense"))
		assert(amount("Mail") == "" and amount("Common") == "" and not cell("Common").bar:IsShown() and cell("Riding").bar:IsShown())
	end)
	step("the hover, and a click on a profession", function ()
		t.clear()
		cell("Mail").__scripts.OnEnter(cell("Mail"))
		assert(table.concat(t.tips(), "\n"):find("Allows the wearing of mail armor.", 1, true))
		local open, asked = Journal.OpenRecipe, nil
		Journal.OpenRecipe = function (skill) asked = skill end
		cell("Riding").__scripts.OnClick(cell("Riding"))
		assert(asked == nil, "riding has no page")
		cell("Mining").__scripts.OnClick(cell("Mining"))
		Journal.OpenRecipe = open
		assert(asked == 186)
	end)
	step("a skill goes up, and the card folds", function ()
		ALL[1][3][2] = 413
		t.fire("SKILL_LINES_CHANGED") t.tick(1)
		assert(amount("Mining") == "413 / 450")
		local head = t.find(function (f) return f.title and f.caret and f.title:GetText() == "All Skills" end)
		head.__scripts.OnClick(head)
		assert(height == 36 and not cell("Mining") and JournalCharDB.skills.folded)
		head.__scripts.OnClick(head)
		assert(cell("Mining") and not JournalCharDB.skills.folded)
		local group = t.find(function (f) return rawget(f, "group") == "Professions" and rawget(f, "figure") and f:IsVisible() end)
		assert(group and tonumber(group.figure:GetText()) >= 1, "the bar of a group")
		group.__scripts.OnClick(group)
		assert(not cell("Mining"), "a closed group keeps its skills")
		group.__scripts.OnClick(group)
		assert(cell("Mining"), "a group opened again")
	end)
	step("the header: a count, a search, and every group at once", function ()
		local all = 0
		for _, group in ipairs(J.ReadSkills()) do all = all + #group.skills end
		assert(written(all .. " of " .. all), "no count")
		card.search:SetText("mini") card.search.__scripts.OnTextChanged(card.search) t.tick(1)
		assert(cell("Mining") and not cell("Riding") and written("1 of " .. all), "the search")
		card.search:SetText("") card.search.__scripts.OnTextChanged(card.search) t.tick(1)
		assert(cell("Riding"), "the search stays")
		local function press(label) local b = assert(t.find(function (f) return f.__kind == "Button" and f:IsVisible() and f:GetText() == label end), "no " .. label) b.__scripts.OnClick(b) end
		press("   Collapse all")
		assert(not cell("Mining") and written("Professions") and written("Languages"), "Collapse all")
		press("   Expand all")
		assert(cell("Mining") and cell("Common"), "Expand all")
	end)
	print(t.errors() == 0 and "skills test OK" or t.errors() .. " error(s)")
end
assert(load(source, "smoke"))()
