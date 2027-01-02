-- /jlinks (CoreLinkAudit.lua) with a stand-in for the Journal: what each page has is listed, containers are followed, every dead row and Source button is noted with its reason, and a run that was stopped goes on. Run from the module's folder: lua tools/link_audit_test.lua [addon/Journal]
local dir = arg and arg[1] or "addon/Journal"

local said, timers, asked = {}, {}, {}
local function tick(most) local n = 0 while #timers > 0 and n < (most or 10000) do table.remove(timers, 1)() n = n + 1 end end

local click = function () end
-- What the server says of each thing: sources, as J.LoadSourcesNear gives them.
local SOURCES = {
	I1 = { { kind = "G", name = "Giant Clam", zones = { { zone = 999 }, { zone = 997 } } } },
	I2 = { { kind = "I", name = "Box", item = 5 } },
	I5 = { { kind = "D", name = "Nowhere Beast" } },
	S7 = {},
	I8 = { { kind = "D", name = "Fine Beast", click = click, zones = { { zone = 11 } } } },
	I9 = { { kind = "I", name = "Lost Box", item = 6, lost = true } },
	M3 = { { kind = "D", name = "Mount Dropper", zones = { { zone = 998 } } } },
}
local CMPI = { { "I,1,0,0,0,1,0,0,0,0,0,0,0,Pearl" }, { "I,2,0,0,0,1,0,0,0,0,0,0,0,Boxed" }, { "W,C,1,2,1,1*1,5" } }

Journal = {
	HELLO_COLLECTIONS = 1, WORLD_ZONES = { [11] = { name = "Wetlands" } }, KINDS = { mounts = { letter = "M", name = "Mounts" } },
	Print = function (text) table.insert(said, text) end, Number = tostring, Duration = tostring,
	On = function () end, ServerStatus = function () return nil end, Has = function () return true end,
	After = function (s, fn) if s < 20 then table.insert(timers, fn) end end,
	AskServer = function (cmd, fields, handler)
		local rows = { CMPI = CMPI, PROF = { { "S", 186 } }, PROFL = { { "R", 7 }, { "O", 8 } }, GEARC = {} }
		handler({ rows = rows[cmd] })
	end,
	LoadShelves = function (done) done({ leaves = { { item = 9 } } }) end,
	LoadCatalog = function (_, done) done({ list = { { id = 3 }, { id = 4, extra = true } } }) end,
	LoadCollectionLinks = function (done) done() end,
	LoadGearCatalog = function (done) done({ cards = {} }) end,
	LoadSourcesNear = function (letter, id, done) asked[#asked + 1] = letter .. id done(SOURCES[letter .. id] or {}) end,
	LikeliestSource = function () return nil end,
	GroupSources = function (list)
		local rows = {}
		for _, s in ipairs(list) do table.insert(rows, { text = s.name, source = s, click = s.click, box = s.kind == "I" and { item = s.item, lost = s.lost } or nil }) end
		return { { rows = rows } }
	end,
}
J = nil
JournalDB, SlashCmdList = {}, {}

assert(loadfile(dir .. "/CoreLinkAudit.lua"))()

local function run(word) SlashCmdList.JOURNALLINKS(word or "") tick() end
local function lines(reason) local out = {} for _, l in ipairs(JournalDB.linkAudit.bad[reason] or {}) do table.insert(out, l) end return table.concat(out, ";") end

run()
assert(table.concat(asked, " ") == "I1 I2 S7 I8 I9 M3 I5", "asked: " .. table.concat(asked, " "))
assert(lines("no zone it is in has a map") == "Compendium|I1|Giant Clam|zones 999.997;Mounts|M3|Mount Dropper|zones 998", "unmapped: " .. lines("no zone it is in has a map"))
assert(lines("no place on an open map and no dungeon page (kind D)") == "Compendium|I5|Nowhere Beast", "in a box: " .. lines("no place on an open map and no dungeon page (kind D)"))
assert(lines("a container with no known source") == "Library|I9|Lost Box", "lost box")
assert(lines("the Source button does nothing") == "Mounts|M3|Mount Dropper", "button: " .. lines("the Source button does nothing"))
assert(JournalDB.linkAudit.checked == 7 and not JournalDB.linkAudit.running, "checked " .. JournalDB.linkAudit.checked)

-- A second run asks only for what holds a container, and notes nothing twice.
asked = {}
run()
assert(table.concat(asked, " ") == "I2 I9" or table.concat(asked, " ") == "I2", "again: " .. table.concat(asked, " "))
assert(JournalDB.linkAudit.checked == 7 and lines("a container with no known source") == "Library|I9|Lost Box", "noted twice")

run("clear")
assert(JournalDB.linkAudit == nil, "clear")

-- Stopped halfway, it goes on where it was.
asked = {}
SlashCmdList.JOURNALLINKS("")
tick(5)
SlashCmdList.JOURNALLINKS("stop")
tick()
local first = JournalDB.linkAudit.checked
assert(first > 0 and first < 7, "stopped after " .. first)
run()
assert(JournalDB.linkAudit.checked == 7, "resumed: " .. JournalDB.linkAudit.checked)
print("link audit test OK")
