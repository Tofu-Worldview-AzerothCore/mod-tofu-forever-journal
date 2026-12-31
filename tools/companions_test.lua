-- The Mounts & Companions page (TofuCompanions.lua) and the Favorite button of Mounts and Pets (Collections.lua) on the smoke test's stand-in for the game: only what is learned can be a favorite, Favorites as a category, the three cards, what each click on an icon does, favorites of other characters, links both ways, Back, and starting over. Run: lua tools/companions_test.lua addon/Journal (Lua 5.3 or later); expected: companions test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local file = assert(io.open("tools/addon_smoke_test.lua"))
local source = file:read("*a")
file:close()
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
local function press(b, button) assert(b, "no such button") b.__scripts.OnClick(b, button or "LeftButton") tick(0.5) end
local function hover(b) tipLines = {} GameTooltip.__text = "" b.__scripts.OnEnter(b) return tostring(GameTooltip.__text) .. "\n" .. table.concat(tipLines, "\n") end
local function icons(id) return findAll(function (f) return f.__kind == "Button" and rawget(f, "on") and rawget(f, "border") and type(rawget(f, "entry")) == "table" and (not id or f.entry.id == id) and f:IsVisible() end) end
local function favoriteRow() return find(function (f) return f.__kind == "Button" and type(rawget(f, "category")) == "table" and f.category.id == "pinned" and f:IsVisible() end) end

step("Favorite is only for what is learned", function ()
	Journal.ShowCollection("mounts", 458)
	tick(1)
	local b = assert(buttonShown("Favorite"), "no Favorite button")
	assert(not buttonShown("Pin") and not b:IsEnabled(), "a mount nobody has can be a favorite")
	assert(hover(b):find("Collect this mount first"), "no reason on the gray button")
	Journal.ShowCollection("mounts", 470)
	tick(1)
	b = buttonShown("Favorite")
	assert(b:IsEnabled(), "a learned mount can't be a favorite")
	local said = hover(b)
	assert(said:find("Mounts & Companions") and said:find("Right%-click"), "the hover doesn't name the page: " .. said)
	assert(not favoriteRow(), "Favorites without any")
	press(b)
	assert(JournalDB.pins.mounts[470] and buttonShown("Unfavorite"), "not a favorite")
	assert(favoriteRow() and favoriteRow().category.name == "Favorites", "no category Favorites")
	-- One kept from before the rule can still be taken out.
	JournalDB.pins.mounts[458] = true
	Journal.ShowCollection("mounts", 458)
	tick(1)
	assert(buttonShown("Unfavorite"):IsEnabled(), "an old pin can't be taken out")
end)

step("the other pages have neither Pin nor Favorite", function ()
	J.OpenSection("curiosities", true)
	tick(1)
	assert(not buttonShown("Pin") and not buttonShown("Favorite"), "Curiosities has one")
end)

step("the page: three cards, the favorites, and what other characters have", function ()
	Journal.ShowCollection("mounts", 470)
	tick(1)
	press(buttonShown("Unfavorite"), "RightButton")
	assert(J.view.section == "companions" and JournalDB.pins.mounts[470], "a right-click on the button didn't open the page alone")
	assert(not J.NoticeShown(), "still under the Work in Progress notice")
	assert(textShown("^Mounts$") and textShown("^Pets$") and #findAll(function (f) return f.__text == "Recent" and f:IsVisible() end) == 2, "the side cards")
	assert(#icons(470) == 1 and #icons(458) == 0, "the favorites")
	assert(textShown("^1 more favorite isn't learned"), "the favorite of another character isn't counted")
	assert(textShown("^No favorites yet"), "nothing said on the empty pets")
	assert(textShown("^Black Stallion$") and buttonShown("Mount") and buttonShown("Unfavorite") and buttonShown("View in Collections"), "the favorite isn't shown in the middle")
end)

step("an icon works as a spell", function ()
	local b = icons(470)[1]
	picked, called = nil, nil
	b.__scripts.OnDragStart(b)
	assert(picked == "MOUNT:1", "a drag: " .. tostring(picked))
	press(b, "RightButton")
	assert(called == "MOUNT:1", "a right-click: " .. tostring(called))
	companions.MOUNT[1][5] = false
	assert(hover(b):find("right%-click to summon"), "the hover")
	called = nil
	press(buttonShown("Mount"))
	assert(called == "MOUNT:1", "the Mount button")
	companions.MOUNT[1][5] = false
end)

step("a new one is under Recent, can be picked and made a favorite, and Back returns", function ()
	tick(6)
	table.insert(companions.CRITTER, { 7380, "Cornish Rex Cat", 10674, "Interface\\Icons\\P", false })
	fire("COMPANION_LEARNED")
	tick(1)
	assert(#icons(10674) == 1, "a new pet isn't under Recent")
	press(icons(10674)[1])
	assert(textShown("^Cornish Rex Cat$") and buttonShown("Summon"), "the pet isn't shown")
	press(buttonShown("Favorite"))
	assert(#icons(10674) == 2, "not under Favorites too")
	press(buttonShown("Unfavorite"))
	assert(#icons(10674) == 1 and textShown("^Cornish Rex Cat$") and buttonShown("Favorite"), "taken out, it should stay in the middle")
	Journal.Back()
	tick(0.5)
	assert(textShown("^Black Stallion$"), "Back")
	press(buttonShown("View in Collections"))
	assert(J.view.section == "mounts" and JournalCharDB.collectionSelected.mounts == 470, "View in Collections")
	J.OpenSection("companions", true)
	tick(1)
	press(findAll(function (f) return f.__text == "Choose Favorites" and f.__kind == "Button" and f:IsVisible() end)[1])
	assert(J.view.section == "mounts" or J.view.section == "pets", "Choose Favorites")
end)

step("many favorites, and a closed section starts over", function ()
	JournalDB.pins.pets = { [10673] = true, [10674] = true }
	J.OpenSection("companions", true)
	tick(1)
	assert(#icons(10673) == 1 and #icons(10674) == 2, "the pets")
	local head = find(function (f) return rawget(f, "fold") == "favorites" and f:IsVisible() end)
	press(head)
	local closed = #icons()
	press(icons(10674)[1])
	JournalFrame:Hide()
	JournalFrame:Show()
	J.OpenSection("companions", true)
	tick(1)
	assert(#icons() > closed, "a closed section stayed closed")
	assert(textShown("^Black Stallion$"), "the pick stayed")
end)
print(errors == 0 and "companions test OK" or errors .. " error(s)")
]==]
assert(load(source, "@companions_test"))()
