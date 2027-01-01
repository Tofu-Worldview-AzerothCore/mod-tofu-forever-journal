-- Equipment's Titles view (TofuTitleView.lua) on the smoke test's stand-in for the game: the switch, the five newest over the favorites, one title worn at a time, a title opened to its source, favorites made and taken out, and Back. Run: lua tools/title_view_test.lua addon/Journal. Expected: title view test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local file = assert(io.open("tools/addon_smoke_test.lua"))
local source = file:read("*a")
file:close()
local function put(old, new)
	local a, b = source:find(old, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. old)
	source = source:sub(1, a - 1) .. new .. source:sub(b + 1)
end
put('\telseif cmd:find("^CST") then', '\telseif cmd == "CSTI" then\n\t\tlist(cmd, req, "0", {})\n\telseif cmd:find("^CST") then')
-- id, bit, known, kind, source, ..., this character's date
local function row(id, known, kind, src, name, date) return ('"%d,%d,%d,%s,%d,0,-,%s,Level 10,0,%s,0,Q,0,0,%d,0,%d,0,10,1,0"'):format(id, id, known, kind, src, name, known == 1 and "1" or "2", date, known == 1 and date or 0) end
local a = assert(source:find('list("TTL", req, "5:120", {', 1, true))
local z = select(2, source:find("\n\t\t})", a, true))
local DAY = 86400
source = source:sub(1, a - 1) .. 'list("TTL", req, "5:120", {' .. table.concat({
	row(1, 1, "A", 6, "Private %25s", 1766016000), row(2, 1, "A", 6, "Corporal %25s", 1766016000 + DAY), row(3, 1, "A", 6, "Sergeant %25s", 1766016000 + 2 * DAY),
	row(4, 1, "A", 6, "%25s the Explorer", 1766016000 + 3 * DAY), row(5, 1, "A", 6, "%25s the Diplomat", 1766016000 + 4 * DAY), row(6, 1, "A", 6, "Salty %25s", 1766016000 + 5 * DAY),
	row(7, 1, "Q", 167, "%25s of the Shattered Sun", 0), row(8, 0, "A", 6, "Loremaster %25s", 1766016000),
}, ", ") .. "})" .. source:sub(z + 1)
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
date = date or os.date
EQUIPMENT_SET_IGNORED_SLOT = 1
for _, name in ipairs({ "GetInventoryItemLink", "GetInventoryItemTexture", "GetInventoryItemBroken", "IsInventoryItemLocked", "CooldownFrame_SetTimer", "ResetCursor", "CursorHasItem", "GetEquipmentSetInfo", "GetEquipmentSetInfoByName" }) do _G[name] = function () end end
GetInventoryItemCount = function () return 0 end
GetInventoryItemCooldown = function () return 0, 0, 1 end
UnitHasRelicSlot = function () return false end
GetNumEquipmentSets = function () return 0 end
local J = Journal
local worn = -1
function GetCurrentTitle() return worn end
function SetCurrentTitle(bit) worn = bit end
local function rows(section)
	local out = {}
	find(function (f) if f.__kind == "Button" and rawget(f, "wear") and rawget(f, "key") and f:IsVisible() and (not section or f.key:find("^" .. section .. "/")) then table.insert(out, f) end end)
	return out
end
local function names(section) local out = {} for _, r in ipairs(rows(section)) do table.insert(out, r.entry.short) end return table.concat(out, ", ") end
local function row(section, short) for _, r in ipairs(rows(section)) do if r.entry.short == short then return r end end end
local function press(f) assert(f, "nothing to press").__scripts.OnClick(f) tick(1) end
local function part(key) return find(function (f) return f.__kind == "Button" and rawget(f, "key") == key and rawget(f, "tip") and f:IsVisible() end) end
local function open() J.OpenSection("trygear", true) tick(1) if J.EquipmentView() ~= "titles" then press(part("titles")) end end

step("the switch shows the titles, and Back leads to the numbers", function ()
	J.OpenSection("trygear", true) tick(1)
	assert(#rows() == 0 and J.EquipmentView() == "stats", "it opened on the titles")
	press(part("titles"))
	assert(names("recent") == "Salty, the Diplomat, the Explorer, Sergeant, Corporal", "the newest: " .. names("recent"))
	assert(names("favorites") == "" and textShown("^No favorites yet"), "favorites at first")
	assert(textShown("^Tester the Diplomat$") and textShown("^Salty Tester$"), "the character's name with the title")
	press(part("currencies"))
	assert(#rows() == 0 and J.CurrenciesShown(), "the currencies")
	Journal.Back() tick(1)
	assert(#rows() == 5, "Back to the titles")
	Journal.Back() tick(1)
	assert(#rows() == 0 and J.EquipmentView() == "stats", "Back to the numbers")
	Journal.Forward() tick(1)
	assert(#rows() == 5, "Forward")
end)
step("one title at a time", function ()
	open()
	press(row("recent", "Salty").wear)
	assert(worn == 6 and row("recent", "Salty").worn:IsShown() and row("recent", "Salty").wear:GetChecked(), "on")
	press(row("recent", "Sergeant").wear)
	assert(worn == 3 and not row("recent", "Salty").worn:IsShown() and not row("recent", "Salty").wear:GetChecked() and row("recent", "Sergeant").worn:IsShown(), "the other one")
	press(row("recent", "Sergeant").wear)
	assert(worn == -1 and not row("recent", "Sergeant").worn:IsShown(), "off")
	-- put on elsewhere, and in neither list: a row of its own on top
	worn = 1
	tick(4)
	fire("UNIT_NAME_UPDATE", "player") tick(1)
	assert(names("worn") == "Private" and textShown("^Equipped$") and row("worn", "Private").worn:IsShown(), "the one in use on top")
	worn = -1
	fire("UNIT_NAME_UPDATE", "player") tick(1)
	assert(#rows("worn") == 0 and not textShown("^Equipped$"), "nothing in use")
end)
step("a title opens to its source and the favorite button", function ()
	open()
	press(row("recent", "Salty"))
	assert(textShown("^Sources$") and buttonShown("Favorite"), "opened")
	press(buttonShown("Favorite"))
	assert(names("favorites") == "Salty" and JournalDB.pins.titles[6] and buttonShown("Unfavorite"), "a favorite")
	JournalDB.pins.titles[7], JournalDB.pins.titles[8] = true, true
	J.Fire("COLLECTION_PINS", "titles") tick(1)
	assert(names("favorites") == "of the Shattered Sun, Salty", "by name: " .. names("favorites"))
	assert(textShown("^1 more favorite isn't earned by this character%.$") and not textShown("Loremaster"), "one this character lacks")
	assert(row("favorites", "of the Shattered Sun").earned.__text:find("-", 1, true), "no date")
	press(buttonShown("Unfavorite"))
	assert(names("favorites") == "of the Shattered Sun", "taken out")
	local link = find(function (f) return f.__kind == "Button" and type(rawget(f, "line")) == "table" and f.line.click and f:IsVisible() end)
	press(link)
	assert(J.view.section == "achievements", "the achievement")
	Journal.Back() tick(1)
	assert(J.view.section == "trygear" and textShown("^Sources$") and buttonShown("Favorite"), "Back to the open title")
	press(row("recent", "Salty"))
	press(row("favorites", "of the Shattered Sun"))
	press(find(function (f) return f.__kind == "Button" and type(rawget(f, "line")) == "table" and f.line.click and f:IsVisible() end))
	assert(J.view.section == "quests", "the quest: " .. tostring(J.view.section))
	open()
	press(buttonShown("Choose Favorites"))
	assert(J.view.section == "titles", "Choose Favorites")
	Journal.Back() tick(1)
	assert(J.view.section == "trygear" and #rows() > 0, "Back from there")
end)
step("a section closes, and everything starts over with the Journal", function ()
	open()
	press(find(function (f) return f.__kind == "Button" and rawget(f, "key") == "recent" and f:IsVisible() end))
	assert(#rows("recent") == 0 and #rows("favorites") == 1, "closed")
	J.frame:Hide() J.frame:Show()
	J.OpenSection("trygear", true) tick(1)
	assert(J.EquipmentView() == "stats", "the view")
	open()
	assert(#rows("recent") == 5 and not textShown("^Sources$"), "what was open and closed")
end)
print(errors == 0 and "title view test OK" or errors .. " error(s)")
]==]
assert(load(source, "@title_view_test"))()
