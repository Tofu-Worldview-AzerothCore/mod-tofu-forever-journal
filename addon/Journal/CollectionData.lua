-- Collections data: the server's catalog of mounts, pets, toys and (Tofu) consumables and tabards
-- and shirts, where each comes from, and which ones this character has. The catalog is kept across
-- sessions until the server's data stamp changes; sources for the session. Mounts and pets the
-- character knows come from the client (GetCompanionInfo); where the account's toys are, and the
-- consumables this character has used, from the server. Tofu (C8): toys and the wardrobe are
-- collected while their item sits in its trophy slot (the account's, JournalTofuCollectTrophy.cpp).

local J = Journal

local Unescape = J.Unescape

J.KINDS = {
	mounts = { letter = "M", companion = "MOUNT", name = "Mounts", noun = "mount" },
	pets = { letter = "P", companion = "CRITTER", name = "Pets", noun = "pet" },
	-- held (Tofu): the server says where the account holds one (J.ToyState).
	toys = { letter = "T", name = "Toys", noun = "toy", item = true, trophy = true, held = true },
	-- Tofu: collected once one is in its trophy slot and one was used (Chris, 2026-12-28).
	consumables = { letter = "K", name = "Consumables", noun = "consumable", item = true, consumable = true, trophy = true },
	-- Tofu (C8): clothes some source gives, collected in its trophy slot.
	appearance = { letter = "A", name = "Wardrobe", recent = "Recent clothing", noun = "clothing", item = true, trophy = true },
	-- Tofu (C15): gear worn for an odd effect or its look, and the consumables taken for theirs (used up: collected once used). Then what is kept for its story: fishing trophies, coins, keys.
	curiosities = { letter = "U", name = "Curiosities", noun = "curiosity", item = true, trophy = true, held = true },
	fish = { letter = "F", name = "Treasures", noun = "treasure", item = true, trophy = true, held = true },
}

-- Catalog row flags (EntryFlags in JournalCollections.cpp).
J.ENTRY = { ALLIANCE = 0x01, HORDE = 0x02, FLYING = 0x04, CLASS = 0x08, UNOBTAINABLE = 0x10, SCALING = 0x20, HAD = 0x80, TEMPORARY = 0x100, PART_ENDS = 0x200, SHAPESHIFT = 0x400, FORM = 0x800 }

-- Tofu: a mount that is an item for a time (e.temporary; TEMPORARY_MOUNTS in src/JournalCollections.cpp): used from the bags, never learned, and collected once a character of the account has ridden it (Chris, 2026-12-31).
J.TEMPORARY_TAG = "|cffffd200Temporary|r"
J.TEMPORARY_NOTE = "Temporary mount: you ride it by using its item, which is gone 14 days after you got it. It counts as collected for good once one of your characters has ridden it."

-- Tofu: a mount the player turns into (e.shapeshift), and among them a class's own form (e.form; CLASS_FORMS in src/JournalCollections.cpp), which is a spell of the spellbook and no companion of the client's (Chris, 2026-12-31).
J.SHAPESHIFT_TAG = "|cffffd200Shapeshift|r"
J.SHAPESHIFT_NOTE = "Shapeshift: you turn into it instead of riding it."

-- Source bits (SourceBits), with their names, in the order the sidebar and the Filter list them.
J.SOURCE = {
	{ bit = 0x004, name = "Quest" },
	{ bit = 0x2000, name = "Reputation" },
	{ bit = 0x001, name = "Vendor" },
	{ bit = 0x4000, name = "PvP" },
	{ bit = 0x002, name = "Drop" },
	{ bit = 0x040, name = "Container" },
	{ bit = 0x008, name = "Achievement" },
	{ bit = 0x010, name = "Profession" },
	{ bit = 0x100, name = "World Event" },
	{ bit = 0x080, name = "Fishing" },
	{ bit = 0x020, name = "Trainer" },
	{ bit = 0x400, name = "Coin Shop" },
	{ bit = 0x800, name = "Black Market" },
	{ bit = 0x1000, name = "Guild Vendor" },
	{ bit = 0x8000, name = "Auction House" },
	{ bit = 0x200, name = "Other" },
}

-- mod-boss-coins' coin (Tarnished Undermine Real): what the launcher's shop takes.
J.BOSS_COIN = 90410

local band = bit.band

-----------------------------------------
-- the catalog

local catalogs = {}
local inflight = {}

-- Tofu: headings = { list = { { theme, sub, group, name }, ... }, ["<theme>-<sub>"] = the same }, the server's names for where entries are listed (CollectionTree.lua), in its order. Empty from a server without them.
-- An entry is also a core entry (CoreEntries.lua, Account-wide display): faction, classMask (0 unless the row is limited to classes), and era.
local function buildCatalog(rows)
	local list, byId, byItem, sourceBits, headings = {}, {}, {}, {}, { list = {} }
	local others = {} -- the further items of a mount or pet: [item] = its entry's ID
	local rides, abilities = false, {} -- Tofu: the special abilities of mounts: { { bit, icon, name }, ... } in the server's order
	for _, r in ipairs(rows) do
		if r[1] == "N" then
			local theme, sub = tostring(r[2]):match("^(%d+)%-(%d+)$")
			if theme then
				local h = { theme = tonumber(theme), sub = tonumber(sub), group = tonumber(r[3]) or 0, name = Unescape(tostring(r[4] or "-")) }
				table.insert(headings.list, h)
				if h.name ~= "" then headings[r[2]] = h end
			end
			local other = tonumber(tostring(r[2]):match("^item%-(%d+)$"))
			if other then others[other] = tonumber(r[3]) end
			local ability = tonumber(tostring(r[2]):match("^ability%-(%d+)$"))
			if ability then table.insert(abilities, { bit = 2 ^ (ability - 1), icon = Unescape(tostring(r[3])), name = Unescape(tostring(r[4])) }) end
		else
			local e = { id = r[1], creature = r[2], item = r[3], quality = r[4] or 1, flags = r[5] or 0, classMask = r[6] or 0,
				sources = r[7] or 0, reqState = r[8] or 0, category = r[9], home = r[10], ends = tonumber(r[11]), ride = r[12] and J.ParseRide(r[12]) or nil }
			rides = rides or e.ride ~= nil
			e.temporary, e.partEnds = band(e.flags, J.ENTRY.TEMPORARY) ~= 0 or nil, band(e.flags, J.ENTRY.PART_ENDS) ~= 0 or nil
			e.shapeshift, e.form = band(e.flags, J.ENTRY.SHAPESHIFT) ~= 0 or nil, band(e.flags, J.ENTRY.FORM) ~= 0 or nil
			local a, h = band(e.flags, J.ENTRY.ALLIANCE) ~= 0, band(e.flags, J.ENTRY.HORDE) ~= 0
			e.faction = a and not h and "A" or h and not a and "H" or nil
			if band(e.flags, J.ENTRY.CLASS) == 0 then e.classMask = 0 end
			e.era = e.reqState
			for _, src in ipairs(J.SOURCE) do if band(e.sources, src.bit) ~= 0 then sourceBits[src.bit] = true end end
			table.insert(list, e)
			byId[e.id] = e
			if (e.item or 0) > 0 then byItem[e.item] = e end
		end
	end
	for item, id in pairs(others) do byItem[item] = byItem[item] or byId[id] end
	return { list = list, byId = byId, byItem = byItem, sourceBits = sourceBits, headings = headings, rides = rides, abilities = abilities }
end

-- Calls done(catalog) with { list = { entry, ... }, byId = { [id] = entry }, byItem = { [item] = entry } }, or nil.
function J.LoadCatalog(kind, done)
	if catalogs[kind] then done(catalogs[kind]) return end
	local cache = J.Cache()
	cache.collections = cache.collections or {}
	if cache.collections[kind] then
		catalogs[kind] = buildCatalog(cache.collections[kind])
		done(catalogs[kind])
		return
	end
	if inflight[kind] then table.insert(inflight[kind], done) return end
	inflight[kind] = { done }
	J.Request("C", { J.KINDS[kind].letter, "2" }, function (result)
		local waiting = inflight[kind] or {}
		inflight[kind] = nil
		if result then
			-- Kept as the server's rows: a SavedVariable of plain arrays.
			J.Cache().collections = J.Cache().collections or {}
			J.Cache().collections[kind] = result.rows
			catalogs[kind] = buildCatalog(result.rows)
		end
		for _, fn in ipairs(waiting) do fn(catalogs[kind]) end
	end)
end

J.On("CACHE_RESET", function () catalogs = {} end)

-- Tofu: whether the server says how fast the mounts are (CollectionRides.lua). False until their catalog is here.
function J.HasRides()
	return catalogs.mounts ~= nil and catalogs.mounts.rides == true
end

-----------------------------------------
-- Tofu: from an item to its Collections page (Chris, 2026-12-26), for pages that show items, such as an achievement's rewards.

-- Asks for every catalog J.CollectionLink looks in; each is asked for once and kept. done(), when given, is called once all of them are here or have failed, at once when nothing is missing. A page that lists items calls it when it is shown, so that the hovers know their pages.
function J.LoadCollectionLinks(done)
	local open = 1
	local function one()
		open = open - 1
		if open == 0 and done then done() end
	end
	if not J.ServerStatus() and J.Has(J.HELLO_COLLECTIONS) then
		for kind in pairs(J.KINDS) do
			open = open + 1
			J.LoadCatalog(kind, one)
		end
	end
	one()
end

-- What an item teaches, for pages that are told so with their items: a recipe opens in Professions.
local recipes = {}
function J.NoteRecipe(item, skill, spell)
	if (skill or 0) > 0 and (spell or 0) > 0 then recipes[item] = { skill = skill, spell = spell } end
end

-- An item that is a toy and of the Wardrobe opens in Toys.
local LINKED = { "mounts", "pets", "toys", "consumables", "curiosities", "fish", "appearance" }

-- The page an item is on: { kind, id, tip = "Click to open it in Mounts.", open = fn }; any item that teaches a mount or pet, a recipe J.NoteRecipe was told of, else the item itself. nil when no page has it, or its catalog isn't loaded yet, so ask at the hover or the click and not when drawing.
function J.CollectionLink(item)
	if J.CurrencyOf(item) then return { kind = "currency", id = item, tip = "Click to open it in Currencies.", open = function () return J.OpenCurrency(item) end } end
	local r = recipes[item]
	if r and Journal.OpenRecipe then return { kind = "recipe", id = r.spell, tip = "Click to open its recipe in Professions.", open = function () return Journal.OpenRecipe(r.skill, r.spell) end } end
	if J.ServerStatus() or not J.Has(J.HELLO_COLLECTIONS) then return nil end
	for _, kind in ipairs(LINKED) do
		local info, e = J.KINDS[kind], catalogs[kind] and catalogs[kind].byItem[item]
		if e then return { kind = kind, id = e.id, entry = e, tip = "Click to open it in " .. info.name .. ".", open = function () return Journal.ShowCollection(kind, e.id) end } end
	end
end

-- What J.AccountHas needs: the links, and who of the account has which mount and pet. done() once, when both are here.
function J.LoadCollected(done)
	local open = 3
	local function one()
		open = open - 1
		if open == 0 and done then done() end
	end
	J.LoadCollectionLinks(one)
	J.RefreshOwners("mounts", one)
	J.RefreshOwners("pets", one)
end

-- Whether the account has what an item gives: true or false, and nil for what no Collections page counts or isn't known yet.
function J.AccountHas(item)
	local link = J.CollectionLink(item)
	if not link or not link.entry then return nil end
	return J.OwnedIn(link.kind, link.entry, "E") and true or false
end

-- A click on an item that has a page: Shift links it in chat and Ctrl tries it on, as everywhere; else its page opens, after a moment when the catalogs still have to come.
local lastClick = 0
function J.OpenItemClick(item, name, quality)
	lastClick = lastClick + 1
	if J.HandleItemClick(item, name, quality) then return true end
	local link = J.CollectionLink(item)
	if link then return link.open() end
	local mine, waited = lastClick, false
	J.LoadCollectionLinks(function ()
		link = waited and mine == lastClick and J.frame and J.frame:IsVisible() and J.CollectionLink(item)
		if link then link.open() end
	end)
	waited = true
	return false
end

-- The same for a currency alone, on pages whose other items open nothing.
function J.CurrencyClick(item, name, quality)
	if J.HandleItemClick(item, name, quality) then return true end
	return J.CurrencyOf(item) ~= nil and J.OpenCurrency(item)
end
-- how: also what decides whether it drops, such as who holds Wintergrasp.
function J.AddCurrencyLine(tip, item, how)
	local c = J.CurrencyOf(item)
	if not c then return end
	if how and c.how then tip:AddLine(c.how, 0.8, 0.8, 0.8, true) end
	J.AddCollectionLine(tip, item)
end

-- What an item is, for a line under its name. kind is GetItemInfo's seventh value: the client's own name of the item's subclass, which for the currencies is "Money(OBSOLETE)" and which the game itself shows nowhere.
function J.ItemKindText(item, kind)
	if J.CurrencyOf(item) or kind and kind:find("^Money") then return "Currency" end
	return kind and (kind:gsub("%(OBSOLETE%)", "")) or nil
end

-- The hover's line for it, under the item's own tooltip.
function J.AddCollectionLine(tip, item)
	local link = J.CollectionLink(item)
	if link then tip:AddLine(link.tip, 0.1, 1, 0.1) end
	return link ~= nil
end

-----------------------------------------
-- names and icons: mounts and pets from their spell, toys from their item

function J.EntryName(kind, e)
	if J.KINDS[kind] and J.KINDS[kind].item then
		local name = GetItemInfo(e.id)
		if not name then J.QueryItem(e.id) end
		return name
	end
	return (GetSpellInfo(e.id))
end

function J.EntryIcon(kind, e)
	if J.KINDS[kind] and J.KINDS[kind].item then return J.ItemIcon(e.id) end
	local _, _, icon = GetSpellInfo(e.id)
	return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-----------------------------------------
-- what this character has

local owned = { mounts = {}, pets = {}, toys = {}, consumables = {} } -- toys: of every held kind
-- Tofu (C15): the used-up curiosities one of the account's characters has used, and the keys one has had, by item.
local usedUp = {}
-- Tofu (C8): the account's trophy slots, item -> { by = name, byGuid = guid, at = unix time, mine = put in by this character, inside = the only place it can be taken out in, or nil, left = the letter of the page it was on, for an item that no page lists any more }.
local trophies = {}
-- Tofu: the character holding a toy this one doesn't (state 2 below).
local toyOwners = {}
local ownedToysAt = nil
-- Dates what is owned (below, with the Newest / Oldest sort).
local stampOwned

-- Mounts and pets: spell -> companion index (and creature), read from the client.
local function readCompanions()
	for kind, info in pairs(J.KINDS) do
		if info.companion and GetNumCompanions then
			local have = {}
			for i = 1, GetNumCompanions(info.companion) do
				local creature, _, spell, _, active = GetCompanionInfo(info.companion, i)
				if spell then have[spell] = { index = i, active = active and true or false, creature = creature } end
			end
			owned[kind] = have
		end
	end
end

-- Tofu: the client has one text for both, "You have added the pet %s to your collection.", with the name of the creature. A mount's says mount.
if ChatFrame_AddMessageEventFilter and ERR_LEARN_COMPANION_S and ERR_LEARN_COMPANION_S:find("%%s") then
	local before, after = ERR_LEARN_COMPANION_S:match("^(.-)%%s(.*)$")
	ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", function (_, _, text, ...)
		if type(text) ~= "string" or #text <= #before + #after or text:sub(1, #before) ~= before or (after ~= "" and text:sub(-#after) ~= after) then return false end
		local name = text:sub(#before + 1, #text - #after)
		for i = 1, GetNumCompanions("MOUNT") do
			local _, creature = GetCompanionInfo("MOUNT", i)
			if creature == name then return false, (before:gsub("%f[%a]pet%f[%A]", "mount")) .. name .. after, ... end
		end
		return false
	end)
end

function J.Owned(kind, e)
	if kind == "consumables" then return trophies[e.id] ~= nil and owned.consumables[e.id] ~= nil end
	if J.KINDS[kind] and J.KINDS[kind].trophy then return trophies[e.id] ~= nil or usedUp[e.id] == true end
	if e.form then return IsSpellKnown(e.id) and true or false end
	return owned[kind][e.id] ~= nil
end

-- Tofu: where a form is in this character's spellbook; nil when it isn't there, as Flight Form once Swift Flight Form is learned.
function J.FormSlot(e)
	if not (e and e.form and J.Owned("mounts", e)) then return nil end
	for slot = 1, 1024 do
		if not GetSpellName(slot, BOOKTYPE_SPELL) then return nil end
		if (GetSpellLink(slot, BOOKTYPE_SPELL) or ""):match("spell:(%d+)") == tostring(e.id) then return slot end
	end
end

-- Tofu (C1): who of the account has each mount, pet, and used consumable: id -> 1 this character, 2 a Horde one, 4 an Alliance one, added up (OWN, src/JournalTofuCounts.cpp). nil until the server answered, or for good from one without it.
local owners, ownersAt = {}, {}
local collectedOn = {} -- of mounts and pets from the same answer: id -> when the account first had it
local riding -- this character's riding skill, from the same answer for mounts; nil when the server doesn't say
function J.RidingSkill() return riding end
local OWNER_KINDS = { mounts = true, pets = true, consumables = true }

-- Calls done() once they are here, asked at most every few seconds.
function J.RefreshOwners(kind, done)
	if not OWNER_KINDS[kind] or not J.Has(J.HELLO_COLLECTIONS) or (ownersAt[kind] and GetTime() - ownersAt[kind] < 5) then if done then done() end return end
	ownersAt[kind] = GetTime()
	J.Request("OWN", { J.KINDS[kind].letter }, function (result)
		if J.IsKept() then ownersAt[kind] = nil end
		if result then
			local list, dates = {}, {}
			for _, r in ipairs(result.rows) do
				if r[1] == "R" then riding = tonumber(r[2])
				elseif tonumber(r[1]) then
					local id, at = tonumber(r[1]), tonumber(r[3]) or 0
					list[id] = tonumber(r[2]) or 0
					if at > 0 then dates[id] = at end -- 1: had before the server kept count
				end
			end
			owners[kind], collectedOn[kind] = list, dates
			J.Fire("COLLECTION_OWNED", kind)
		end
		if done then done() end
	end)
end
J.On("CACHE_RESET", function () owners, ownersAt, collectedOn = {}, {}, {} end)

-- Had by any character of the account, of a faction, or by this one (mine).
local function hadIn(kind, e, view, mine)
	if mine and (view == "C" or view == "E" or view == J.OwnFaction()) or not OWNER_KINDS[kind] then return mine end
	local who = view ~= "C" and owners[kind] and owners[kind][e.id] or 0
	if view == "E" then return who > 0 end
	return band(who, view == "H" and 2 or view == "A" and 4 or 0) ~= 0
end

-- Tofu: whether a consumable was used in a view, whatever is in its slot.
function J.UsedIn(e, view) return hadIn("consumables", e, view, owned.consumables[e.id] ~= nil) end

-- Collected in a view. The trophy slots are the account's, so both factions'.
function J.OwnedIn(kind, e, view)
	if kind == "consumables" then return trophies[e.id] ~= nil and J.UsedIn(e, view) end
	-- Never in the client's own list, so this character's is the server's answer too.
	if e.temporary then
		local who = owners[kind] and owners[kind][e.id] or 0
		if view == "E" then return who > 0 end
		return band(who, view == "C" and 1 or view == "H" and 2 or 4) ~= 0
	end
	return hadIn(kind, e, view, J.Owned(kind, e))
end

-- Tofu: a key or a fishing book: collected once one of the account's characters has had it, and it has no trophy slot.
function J.HadKind(e)
	return band(e.flags or 0, J.ENTRY.HAD) ~= 0
end

function J.Companion(kind, e)
	return owned[kind][e.id]
end

-- The companion as the client lists it right now: its index and whether it's out. The client
-- renumbers the list without warning (a creature name arriving re-sorts it), so a summon
-- takes this, not the index read earlier, and the stored one is refreshed on the way.
function J.CompanionNow(kind, e)
	local info = J.KINDS[kind]
	if not (info and info.companion and GetNumCompanions) then return J.Companion(kind, e) end
	for i = 1, GetNumCompanions(info.companion) do
		local creature, _, spell, _, active = GetCompanionInfo(info.companion, i)
		if spell == e.id then
			local c = { index = i, active = active and true or false, creature = creature }
			owned[kind][e.id] = c
			return c
		end
	end
	owned[kind][e.id] = nil
	return nil
end

-- Tofu (Chris, 2026-12-26): summons this one, whatever is out. Gets off the mount or sends the pet away first and waits for the client to notice, because it refuses a mount while mounted and would only send away a pet that is out. Not in the air, where getting off means a fall.
local summoner = CreateFrame("Frame")
summoner:Hide()
local function busy(kind)
	if kind == "mounts" then return IsMounted() and true or false end
	for i = 1, GetNumCompanions("CRITTER") do
		if select(5, GetCompanionInfo("CRITTER", i)) then return true end
	end
	return false
end
local function call(kind, e)
	local c = J.CompanionNow(kind, e)
	if c then CallCompanion(J.KINDS[kind].companion, c.index) end
	J.Debounce("collection-companions", 0.5, function () J.Fire("COMPANIONS") end)
end
summoner:SetScript("OnUpdate", function (self, elapsed)
	self.left = self.left - elapsed
	if self.left > 0 and busy(self.kind) then return end
	self:Hide()
	if self.left > 0 then call(self.kind, self.entry) end
end)
function J.SummonCompanion(kind, e)
	if not (e and J.CompanionNow(kind, e)) then return end
	if kind == "mounts" and IsFlying and IsFlying() then
		UIErrorsFrame:AddMessage("Land before you change mounts.", 1, 0.1, 0.1)
		return
	end
	if not busy(kind) then call(kind, e) return end
	if kind == "mounts" then Dismount() else DismissCompanion("CRITTER") end
	summoner.kind, summoner.entry, summoner.left = kind, e, 2
	summoner:Show()
end

-- Onto the cursor, for an action bar, as the stock companion buttons do: one this character has, by the index the client lists it at right now. A form comes from the spellbook.
function J.PickupCompanion(kind, e)
	local slot = J.FormSlot(e)
	if slot then PickupSpell(slot, BOOKTYPE_SPELL) return end
	local c = e and J.CompanionNow(kind, e)
	if c then PickupCompanion(J.KINDS[kind].companion, c.index) end
end

-- What a click on a mount or pet does wherever one is listed: a right-click summons it, Shift links it in chat. False for a plain click, which is the page's own.
function J.CompanionClick(kind, e, button)
	if button == "RightButton" then
		J.SummonCompanion(kind, e)
		return true
	elseif IsModifiedClick("CHATLINK") then
		J.LinkInChat(GetSpellLink and GetSpellLink(e.id))
		return true
	end
	return false
end

-- Tofu: the newest of a kind this character has, newest first, count at most. What it had before the Journal kept count (0) is left out.
function J.RecentEntries(kind, catalog, count)
	local list = {}
	for _, from in ipairs({ catalog.list, catalog.extras or {} }) do
		for _, e in pairs(from) do if J.Owned(kind, e) then table.insert(list, e) end end
	end
	return J.Newest(list, count, function (e) return J.AcquiredAt(kind, e) end)
end

-- A toy in the bags (or worn) can be used; one only in the bank, on another character or used up
-- is collected but can't.
function J.ToyInBags(e)
	return owned.toys[e.id] == 1
end

-- Tofu: how a toy is held: 1 in the bags, 0 in the bank, 2 on another of the account's characters
-- (and which), 3 used before and held by none now; nil when not collected.
function J.ToyState(e)
	return owned.toys[e.id], toyOwners[e.id]
end

-- Tofu: an item kind's entry can be used from the bags right now (a toy held here, a consumable
-- carried).
function J.ItemInBags(kind, e)
	if J.KINDS[kind].held and not J.HadKind(e) then return J.ToyInBags(e) end
	return (GetItemCount and GetItemCount(e.id) or 0) > 0
end

-----------------------------------------
-- Tofu (C8): trophy slots

-- The entry's trophy (who put it in, when), or nil while its slot is empty.
function J.Trophy(e)
	return trophies[e.id]
end

-- What to say of an item that is bound to a place, for its slot; nil for one that isn't.
function J.OnlyInside(place)
	return place and "Only inside " .. place .. " can this be taken out." or nil
end

local trophiesAt = nil
-- Asks the server for the account's slots, at most every few seconds unless forced.
function J.RefreshTrophies(done, force)
	if not J.Has(J.HELLO_COLLECTIONS) then if done then done() end return end
	if not force and trophiesAt and GetTime() - trophiesAt < 3 then if done then done() end return end
	trophiesAt = GetTime()
	J.Request("TRPL", nil, function (result)
		if J.IsKept() then trophiesAt = nil end
		if result then
			local list = {}
			-- "<item>,<depositor guid>,<name>,<time>,<mine>,<inside>,<left>"; an older server sends the first five
			for _, r in ipairs(result.rows) do
				local item = tonumber(r[1])
				if item then
					list[item] = { byGuid = tonumber(r[2]), by = Unescape(tostring(r[3] or "")), at = tonumber(r[4]) or 0, mine = tonumber(r[5]) == 1,
						inside = J.NonEmpty(Unescape(tostring(r[6] or "-"))), left = J.NonEmpty(Unescape(tostring(r[7] or "-"))) }
				end
			end
			trophies = list
			for kind, info in pairs(J.KINDS) do if info.trophy then J.Fire("COLLECTION_OWNED", kind) end end
		end
		if done then done() end
	end)
end

-- Where the item on the cursor was picked up from: { where, bag, slot } for the server
-- (JournalTofuCollectTrophy.cpp, TRPD), or { guild = true, tab, slot } for the guild bank.
local cursorFrom
local function pickedUp(from)
	cursorFrom = from
end
if hooksecurefunc then
	hooksecurefunc("PickupContainerItem", function (bag, slot)
		if bag == -1 then pickedUp({ "K", 0, slot })
		elseif bag and bag >= 5 then pickedUp({ "N", bag, slot })
		elseif bag and bag >= 0 then pickedUp({ "P", bag, slot })
		else pickedUp(nil) end
	end)
	hooksecurefunc("PickupInventoryItem", function (slot)
		-- Inventory slots 1 to 19 are worn; above that the client numbers bags and the bank.
		if slot and slot >= 1 and slot <= 19 then pickedUp({ "E", 0, slot }) else pickedUp(nil) end
	end)
	if PickupGuildBankItem then
		hooksecurefunc("PickupGuildBankItem", function (tab, slot) pickedUp({ guild = true, tab = tab, slot = slot }) end)
	end
end

-- The item on the cursor, if any: its id.
function J.CursorItem()
	local what, id = GetCursorInfo()
	if what == "item" then return tonumber(id) end
	return nil
end

-- A bag slot (client numbering) holding the item, or nil.
function J.FindInBags(item)
	for bag = 0, NUM_BAG_SLOTS do
		for slot = 1, GetContainerNumSlots(bag) do
			local link = GetContainerItemLink(bag, slot)
			if link and tonumber(link:match("item:(%d+)")) == item then return bag, slot end
		end
	end
	return nil
end

local function sendDeposit(item, from, done)
	J.Request("TRPD", { tostring(item), from[1], tostring(from[2]), tostring(from[3]) }, function (result, err)
		local ok = result and result.meta[2] == "ok"
		local message = result and Unescape(result.meta[3] or "") or nil
		if not ok then
			UIErrorsFrame:AddMessage(message and message ~= "" and message or ("Couldn't put it in" .. (err and (" (" .. err .. ")") or "") .. "."), 1, 0.1, 0.1)
		else
			PlaySound("igBackPackCoinSelect")
		end
		J.RefreshTrophies(function () if done then done(ok) end end, true)
		J.Fire("BAGS")
	end)
end

-- Takes the item off the cursor and tells the place it was picked up from, as TRPD wants it: done({ where, bag, slot }). One from the guild bank goes to the bags first. Says why when there is no such place.
function J.CursorPlace(item, done)
	local from = cursorFrom
	if not from then
		UIErrorsFrame:AddMessage("Drag it from your bags, bank, character, or guild bank.", 1, 0.1, 0.1)
		ClearCursor()
		return
	end
	ClearCursor()
	if not from.guild then
		done(from)
		return
	end
	-- The guild bank: the stock withdrawal into the bags first (rank permissions, daily limits and
	-- the guild bank log apply), then from the bags.
	if not AutoStoreGuildBankItem or not (GuildBankFrame and GuildBankFrame:IsShown()) then
		UIErrorsFrame:AddMessage("Open the guild bank first.", 1, 0.1, 0.1)
		return
	end
	AutoStoreGuildBankItem(from.tab, from.slot)
	local tries = 0
	local function look()
		tries = tries + 1
		local bag, slot = J.FindInBags(item)
		if bag then
			done({ "P", bag, slot })
		elseif tries < 10 then
			J.After(0.5, look)
		else
			UIErrorsFrame:AddMessage("It didn't come out of the guild bank (permissions, today's limit, or full bags).", 1, 0.1, 0.1)
		end
	end
	J.After(0.5, look)
end

-- Puts the item on the cursor in the entry's slot, from the place it was picked up.
function J.TrophyDeposit(kind, e)
	local item = J.CursorItem()
	if not item then return end
	if item ~= e.id then
		UIErrorsFrame:AddMessage("That slot only takes " .. (J.EntryName(kind, e) or "its own item") .. ".", 1, 0.1, 0.1)
		ClearCursor()
		return
	end
	if J.HadKind(e) then
		UIErrorsFrame:AddMessage("Having had one is enough. It has no trophy slot.", 1, 0.1, 0.1)
		ClearCursor()
		return
	end
	if trophies[e.id] then
		UIErrorsFrame:AddMessage("Its slot already holds one.", 1, 0.1, 0.1)
		ClearCursor()
		return
	end
	J.CursorPlace(e.id, function (from) sendDeposit(e.id, from) end)
end

-- Takes the entry's item out of its slot into this character's bags.
function J.TrophyWithdraw(kind, e)
	if not trophies[e.id] then return end
	J.Request("TRPW", { tostring(e.id) }, function (result, err)
		local ok = result and result.meta[2] == "ok"
		local message = result and Unescape(result.meta[3] or "") or nil
		if not ok then
			UIErrorsFrame:AddMessage(message and message ~= "" and message or ("Couldn't take it out" .. (err and (" (" .. err .. ")") or "") .. "."), 1, 0.1, 0.1)
		else
			PlaySound("igBackPackCoinSelect")
		end
		J.RefreshTrophies(nil, true)
		J.Fire("BAGS")
	end)
end

-- Asks the server which toys the account holds or has used, and which consumables this character
-- has used, at most every few seconds.
function J.RefreshToys(done)
	if not J.Has(J.HELLO_COLLECTIONS) then if done then done() end return end
	if ownedToysAt and GetTime() - ownedToysAt < 3 then if done then done() end return end
	ownedToysAt = GetTime()
	J.Request("O", nil, function (result)
		if J.IsKept() then ownedToysAt = nil end
		if result then
			local have, used, owners, gone = {}, {}, {}, {}
			-- "<item>,<state>[,<character>]" (HandleOwnedToys in JournalCollections.cpp); a server
			-- without the second field only counted the bags and bank.
			for _, r in ipairs(result.rows) do
				local state = r[2] == nil and 1 or r[2]
				if state == 4 then
					used[r[1]] = true
				elseif state == 5 then
					gone[r[1]] = true
				else
					have[r[1]] = state
					if state == 2 and r[3] then owners[r[1]] = Unescape(tostring(r[3])) end
				end
			end
			owned.toys, owned.consumables, toyOwners, usedUp = have, used, owners, gone
			stampOwned("toys")
			stampOwned("consumables")
			for kind, info in pairs(J.KINDS) do if info.held or info.consumable then J.Fire("COLLECTION_OWNED", kind) end end
		end
		if done then done() end
	end)
end

-----------------------------------------
-- when each one was first had, for the Newest / Oldest sort

-- Neither the client nor the server keeps a date (accountwide_mounts is account and spell, a toy is
-- an item in the bags), so the journal notes the first time it sees each one: os time, or 0 for
-- one that was there before it kept count. Mounts and pets are the account's (the realm shares
-- them), so per realm in JournalDB; toys sit in one character's bags, so per character.
local function stamps(kind)
	local root
	if J.KINDS[kind] and J.KINDS[kind].item then
		JournalCharDB.acquired = JournalCharDB.acquired or {}
		root = JournalCharDB.acquired
	else
		JournalDB.acquired = JournalDB.acquired or {}
		local realm = GetRealmName() or "?"
		JournalDB.acquired[realm] = JournalDB.acquired[realm] or {}
		root = JournalDB.acquired[realm]
	end
	local s = root[kind]
	if not s then
		s = { at = {}, characters = {} }
		root[kind] = s
	end
	return s
end

-- The first-acquired time of one this character has, or nil when the journal hasn't noted it yet.
-- Tofu (C8): for a trophy kind, when its item was put in its slot; for a consumable, or used, whichever came last.
function J.AcquiredAt(kind, e)
	if J.KINDS[kind] and J.KINDS[kind].trophy then
		local t = trophies[e.id]
		if t and kind == "consumables" then return math.max(t.at, stamps(kind).at[e.id] or 0) end
		return t and t.at or nil
	end
	local at = collectedOn[kind] and collectedOn[kind][e.id]
	if at then return at > 1 and at or 0 end
	return stamps(kind).at[e.id]
end

-- Until a few seconds after login the companion list can still be filling in, and a pass over a
-- short list would date the rest as new.
local stampsReady = false

-- Notes a time for each one owned that has none. A character's first pass dates what it has as 0,
-- as LearnedAlert's first scan does: so an alt with two mounts, the first to log in, can't leave
-- the main's fifty to be dated today. Anything the character turns up later is new, even one it
-- was gifted while logged out.
stampOwned = function (kind, ids)
	local s = stamps(kind)
	local me = UnitName("player") or "?"
	local first = not s.characters[me]
	local now = time()
	for id in pairs(ids or owned[kind]) do
		if s.at[id] == nil then s.at[id] = first and 0 or now end
	end
	s.characters[me] = true
end

-- A toy that lands in the bags is dated on the spot, without asking the server: the bags against
-- the toy catalog (kept across sessions). Only once the server's list has given this character its
-- first pass, or every toy it carries today would be dated now.
local function stampToysInBags()
	local s = stamps("toys")
	if not s.characters[UnitName("player") or "?"] or not GetContainerItemID then return end
	J.LoadCatalog("toys", function (catalog)
		if not catalog then return end
		local found
		for bag = 0, NUM_BAG_SLOTS do
			for slot = 1, GetContainerNumSlots(bag) do
				local item = GetContainerItemID(bag, slot)
				if item and catalog.byId[item] and s.at[item] == nil then
					found = found or {}
					found[item] = true
				end
			end
		end
		if found then stampOwned("toys", found) end
	end)
end

J.On("LOGIN", function ()
	J.After(5, function ()
		stampsReady = true
		readCompanions()
		stampOwned("mounts")
		stampOwned("pets")
	end)
end)

J.On("COMPANIONS", function ()
	readCompanions()
	if stampsReady then
		stampOwned("mounts")
		stampOwned("pets")
	end
	J.Fire("COLLECTION_OWNED", "mounts")
	J.Fire("COLLECTION_OWNED", "pets")
end)

J.On("BAGS", function ()
	ownedToysAt = nil
	if J.frame:IsShown() and J.KINDS[J.view.section] and J.KINDS[J.view.section].item then J.RefreshToys() end
	if J.Has(J.HELLO_COLLECTIONS) then stampToysInBags() end
end)

-----------------------------------------
-- views, filters, and the order, by kind

-- The views decide whose entries are listed and whose collection counts (J.OwnedIn; claude/cj/core.md, Decisions).
local function flagged(e, flag) return band(e.flags, flag) ~= 0 end
for kind, info in pairs(J.KINDS) do
	J.RegisterViews(kind, { E = true, H = true, A = true, C = true })
	local function mine(e) return J.OwnedIn(kind, e, J.ViewFor(kind)) and true or false end
	local sources = {}
	for _, src in ipairs(J.SOURCE) do
		table.insert(sources, { "source" .. src.bit, src.name, function (e) return band(e.sources, src.bit) ~= 0 end, function () return catalogs[kind] ~= nil and catalogs[kind].sourceBits[src.bit] == true end })
	end
	J.UseFilter(kind, {
		J.Filters.Progress(mine, { "collected", info.have or "Collected" }, { "missing", info.missing or "Not collected" },
			info.consumable and { "started", "Only stored or only used", function (e, view) return not mine(e) and (J.Trophy(e) ~= nil or J.UsedIn(e, view)) end } or nil),
		J.Filters.Locked(mine, { test = function (e) return J.EntryLocked(e) and not mine(e) end }),
		J.Filters.Leaves(mine),
		J.Filters.Unobtainable(mine, function (e) return flagged(e, J.ENTRY.UNOBTAINABLE) end),
		J.Filters.Choices("Mount type", kind == "mounts" and {
			{ "flying", "Flying", function (e) return J.MountFunction(e) == "flying" end },
			{ "ground", "Ground", function (e) return J.MountFunction(e) == "ground" end },
			{ "swimming", "Swimming", function (e) return J.MountFunction(e) == "swimming" end, J.HasRides },
			{ "shapeshift", "Vanity: Shapeshifts", function (e) return J.MountFunction(e) == "shapeshift" end, J.HasRides },
			{ "vanity", "Vanity: Slow Mounts", function (e) return J.MountFunction(e) == "vanity" end, J.HasRides },
			{ "temporary", "Temporary", function (e) return J.MountFunction(e) == "temporary" end, J.HasRides },
		} or {}, true),
		J.Filters.Choices("Source", sources, true),
	})
end

-- The order the column heads over the list ask for: nil by name, "za" by name backwards, "newest" or "oldest" by when first had. Kept per character.
function J.CollectionSort(kind)
	return JournalCharDB.collectionSort and JournalCharDB.collectionSort[kind]
end

-- "newest" or "oldest", nil while the list goes by name.
function J.CollectionDated(kind)
	local sort = J.CollectionSort(kind)
	return (sort == "newest" or sort == "oldest") and sort or nil
end

function J.SetCollectionSort(kind, sort)
	JournalCharDB.collectionSort = JournalCharDB.collectionSort or {}
	JournalCharDB.collectionSort[kind] = sort
	J.Fire("COLLECTION_SORT", kind)
end

J.On("LOGIN", function () JournalCharDB.collectionFilters = nil end) -- the choices of the pages' old Filter button

-- Whether this character could use it: its faction and class.
function J.Usable(e)
	local faction = UnitFactionGroup("player")
	if band(e.flags, J.ENTRY.ALLIANCE) ~= 0 and faction == "Horde" then return false end
	if band(e.flags, J.ENTRY.HORDE) ~= 0 and faction == "Alliance" then return false end
	if band(e.flags, J.ENTRY.CLASS) ~= 0 and e.classMask ~= 0 then
		local id = J.PlayerClass()
		if id == 0 or band(e.classMask, 2 ^ (id - 1)) == 0 then return false end
	end
	return true
end

function J.EntryLocked(e)
	return J.StageLocked(e.reqState)
end

-- Mounts and pets the character has that the catalog leaves out (nothing on the realm gives
-- them: a promotion like Gurky, with Journal.Collections.ShowUnobtainable off) are listed all the
-- same, marked unobtainable: whatever the character owns shows. So is what left an item page with its item still in the slot (e.removed), until it is taken out.
local function withOwned(kind, catalog)
	local have, known = owned[kind], "extras"
	if J.KINDS[kind].trophy then
		have, known = {}, "removed"
		for item, t in pairs(trophies) do if t.left == J.KINDS[kind].letter then have[item] = t end end
	end
	if not have or not next(have) then return catalog.list end
	catalog[known] = catalog[known] or {}
	local list
	for id, c in pairs(have) do
		if known == "removed" or not catalog.byId[id] then
			local e = catalog[known][id]
			if not e then
				e = { id = id, creature = type(c) == "table" and c.creature or 0, item = 0, quality = 1, flags = known == "extras" and J.ENTRY.UNOBTAINABLE or 0,
					classMask = 0, sources = 0, reqState = 0, era = 0, extra = true, removed = known == "removed" or nil }
				catalog[known][id] = e
			end
			if e.removed then e.quality = select(3, GetItemInfo(id)) or e.quality end
			if not list then
				list = {}
				for i, x in ipairs(catalog.list) do list[i] = x end
			end
			table.insert(list, e)
		end
	end
	return list or catalog.list
end

-- Whether an entry is on the page, before the filters and the search, whether it is collected, and whether it counts: what nothing gives counts once it is had, and what left the page never.
local function onPage(kind, e, view, showUnobtainable)
	if e.removed then return true, true, false end
	local mine = J.OwnedIn(kind, e, view)
	local counts = mine or band(e.flags, J.ENTRY.UNOBTAINABLE) == 0
	if not counts and not showUnobtainable then return false, mine, false end
	-- What this character has shows in its own view even when its faction or class can't use it.
	return J.InView(e, view) or (view == "C" and mine), mine, counts
end

-- Tofu: runs fn(entry, mine, counts) for every entry of the view (the page's own unless given), whatever the filters hide, without asking the client for the item names.
function J.EachListed(kind, catalog, fn, view)
	view = view or J.ViewFor(kind)
	local showUnobtainable = J.FilterShown(kind, "unobtainable")
	for _, e in ipairs(withOwned(kind, catalog)) do
		local listed, mine, counts = onPage(kind, e, view, showUnobtainable)
		if listed and (J.KINDS[kind].item or J.EntryName(kind, e)) then fn(e, mine, counts) end
	end
end

-- Collected and total as J.FilteredEntries counts them.
function J.CollectionCount(kind, catalog, view)
	local have, total = 0, 0
	J.EachListed(kind, catalog, function (_, mine, counts)
		if counts then total = total + 1 end
		if mine then have = have + 1 end
	end, view)
	return have, total
end

-- The catalog's entries the view, the filters, and the search text let through, collected ones first,
-- then by name (or by when they were first had, as the list's column heads ask). Entries the
-- client can't name (spells it doesn't have) are left out. category (Tofu): only that one's (a row of
-- J.CollectionTree); the counts are always of the whole view.
function J.FilteredEntries(kind, catalog, text, category)
	local view, passes = J.ViewFor(kind), J.FilterTest(kind)
	local showUnobtainable = J.FilterShown(kind, "unobtainable")
	local sort = J.CollectionSort(kind)
	local out, total, have = {}, 0, 0
	text = text and text ~= "" and text:lower() or nil
	for _, e in ipairs(withOwned(kind, catalog)) do
		local name = J.EntryName(kind, e)
		local listed, mine, counts = onPage(kind, e, view, showUnobtainable)
		if (name or J.KINDS[kind].item) and listed then
			if counts then total = total + 1 end
			if mine then have = have + 1 end
			local ok = passes(e) and J.InCategory(kind, category, e)
			-- A pet's own name (mod-companion-auras) is searched too, and is what it's listed by.
			local custom = kind == "pets" and J.CompanionCustomName and J.CompanionCustomName(e)
			if ok and text and not (name or ""):lower():find(text, 1, true)
				and not (custom and custom:lower():find(text, 1, true)) then ok = false end
			if ok then
				e.sortName = (custom or name or ("item " .. e.id)):lower()
				e.mine = mine
				e.here = J.Owned(kind, e) and true or false -- this character's own, which it can summon
				table.insert(out, e)
			end
		end
	end
	-- Newest / Oldest: the collected ones by when they were first had, the rest by name after them.
	-- One owned but not dated yet (the first seconds after login) counts as newest; the ones from
	-- before the journal kept count (0) are the oldest, by name among themselves.
	local function byName(a, b)
		if a.sortName ~= b.sortName then return a.sortName < b.sortName end
		return a.id < b.id
	end
	-- Tofu (C1): one that only another character has was never dated here: with the oldest.
	J.SortByDate(out, sort, function (e) return e.mine end, function (e) return J.AcquiredAt(kind, e) or e.here and math.huge or 0 end, byName)
	return out, have, total
end

-----------------------------------------
-- where one comes from

local sources = {}

-- Tofu: what an entry's row says beyond upstream's fields (the header of JournalCollections.cpp); each is nil when it says nothing.
local function more(s, ppm, only, untilState, holiday)
	s.ppm = tonumber(ppm)
	only = tonumber(only) or 0
	s.hard, s.onQuest = only % 2 == 1 or nil, only >= 2 or nil
	s.untilState = (tonumber(untilState) or 0) > 0 and tonumber(untilState) or nil
	s.holiday = holiday and Unescape(tostring(holiday)) or nil
	if s.holiday == "" then s.holiday = nil end
end
local function standing(s, faction, rank)
	s.standing = faction and Unescape(tostring(faction)) or nil
	if s.standing == "" then s.standing = nil end
	s.standingRank = tonumber(rank)
end

-- The WD rows of a W request as sources; every tab may use it (claude/cj/collections.md, Interfaces).
local function buildSources(rows)
	local list = {}
	for _, r in ipairs(rows) do
		local kind = r[1]
		local s = { kind = kind, index = r[2] }
		if kind == "V" then
			s.npc, s.copper, s.honor, s.arena, s.items, s.reqState, s.placed = r[3], r[4], r[5], r[6], r[7], r[8], r[9] == 1
			s.name, s.where, s.event = Unescape(tostring(r[10])), Unescape(tostring(r[11] or "-")), Unescape(tostring(r[12] or "-"))
			standing(s, r[13], r[14])
			s.pvpRank, s.rating, s.team = r[15] ~= 0 and r[15] or nil, r[16] ~= 0 and r[16] or nil, r[18] ~= 0 and r[18] or nil
			more(s, nil, nil, r[17])
		elseif kind == "D" then
			s.creature, s.chance, s.instance, s.boss, s.reqState, s.placed, s.rare = r[3], r[4], r[5], r[6], r[7], r[8] == 1, r[9] == 1
			s.name, s.where = Unescape(tostring(r[10])), Unescape(tostring(r[11] or "-"))
			s.variant, s.tabs = r[12] ~= 255 and r[12] or nil, Unescape(tostring(r[13] or "-"))
			s.base = r[14]
			more(s, r[15], r[16], r[17], r[18])
			s.inside = r[19]
		elseif kind == "G" then
			s.object, s.chance, s.instance, s.boss, s.reqState, s.placed = r[3], r[4], r[5], r[6], r[7], r[8] == 1
			s.name, s.where = Unescape(tostring(r[9])), Unescape(tostring(r[10] or "-"))
			s.variant, s.tabs = r[11] ~= 255 and r[11] or nil, Unescape(tostring(r[12] or "-"))
			more(s, r[13], r[14], r[15], r[16])
			s.school = r[17] == 1 or nil
			s.gather = (r[17] or 0) > 1 and r[17] or nil -- 2 a vein, 3 a herb
			s.inside = r[18]
		elseif kind == "P" then
			s.creature, s.chance, s.reqState, s.placed = r[3], r[4], r[5], r[6] == 1
			s.name, s.where, s.base = Unescape(tostring(r[7])), Unescape(tostring(r[8] or "-")), r[9]
			more(s, r[10], nil, r[11], r[12])
			s.inside = r[13]
		elseif kind == "K" then -- gathered from its corpse, by a profession
			s.creature, s.chance, s.reqState, s.placed = r[3], r[4], r[5], r[6] == 1
			s.name, s.where, s.base = Unescape(tostring(r[7])), Unescape(tostring(r[8] or "-")), r[9]
			more(s, r[10], nil, r[11], r[12])
			s.skill, s.inside = r[13], r[14]
		elseif kind == "F" then
			s.area, s.chance, s.reqState, s.name = r[3], r[4], r[5], Unescape(tostring(r[6]))
			more(s, r[7], nil, nil, r[8])
		elseif kind == "I" then
			-- how: 0 opened, 1 used to make it, 2 becomes it when its time runs out.
			s.item, s.chance, s.how = r[3], r[4], r[6] or 0
			more(s, r[5], nil, nil, r[7])
			s.boxName = r[8] and Unescape(tostring(r[8])) or nil
			if s.boxName == "" or s.boxName == "-" then s.boxName = nil end
			s.lost = r[9] == 0 -- nothing gives it
		elseif kind == "R" then
			-- mod-companion-auras' world drop: 1 in this many kills of any creature (0: a loot table).
			s.oneIn = tonumber(r[3]) or 0
			-- Else so many creatures drop it, most of them of these levels, each too seldom to be named; alone: no other creature does.
			s.others, s.low, s.high, s.alone = r[4] or 0, r[5], r[6], r[7] == 1
		elseif kind == "Q" then
			s.quest, s.level, s.reqState, s.placed, s.faction = r[3], r[4], r[5], r[6] == 1, r[7]
			s.name, s.giver, s.where = Unescape(tostring(r[8])), Unescape(tostring(r[9] or "-")), Unescape(tostring(r[10] or "-"))
			-- how: 0 its reward, 1 mailed after it, 2 the Dungeon Finder's reward, 3 given at its start.
			s.how, s.repeats = r[11] or 0, r[17] ~= 0 and r[17] or nil
			more(s, r[12], nil, r[15], r[16])
			standing(s, r[13], r[14])
			s.races, s.classes = r[18] or 0, r[19] or 0
		elseif kind == "A" then
			s.achievement = r[3]
		elseif kind == "C" then
			s.spell, s.skill, s.rank, s.name = r[3], r[4], r[5], Unescape(tostring(r[6]))
			s.recipe, s.reqSpell, s.reqState = r[7] ~= 0 and r[7] or nil, r[8] ~= 0 and r[8] or nil, r[9]
		elseif kind == "T" then
			s.class, s.level, s.copper, s.reqState, s.placed, s.trainers = r[3], r[4], r[5], r[6], r[7] == 1, r[8]
			s.name, s.where = Unescape(tostring(r[9])), Unescape(tostring(r[10] or "-"))
		elseif kind == "S" then
			s.offer, s.coins, s.reqState = r[3], r[4], r[5]
		elseif kind == "B" then
			s.template, s.copper, s.reqState, s.placed = r[3], r[4], r[5], r[6] == 1
			s.name, s.where, s.seller = Unescape(tostring(r[7])), Unescape(tostring(r[8] or "-")), Unescape(tostring(r[9] or "-"))
		elseif kind == "U" then
			s.guildLevel, s.rank, s.copper, s.faction, s.reqState, s.placed, s.vendors = r[3], r[4], r[5], r[6], r[7], r[8] == 1, r[9]
			s.name, s.where = Unescape(tostring(r[10])), Unescape(tostring(r[11] or "-"))
		elseif kind == "N" then
			s.text = Unescape(tostring(r[3]))
		elseif kind == "+" then
			s.of, s.more = r[3], r[4]
		end
		s.reqState = s.reqState or 0
		table.insert(list, s)
	end
	return list
end

J.ParseSources = buildSources

-- One quest with a version per race or faction (Luci's "Welcome!") is one line: the version this
-- character's faction can take (its giver and map flag), with no faction named when both have one.
local function mergeQuestVersions(list)
	local mine = UnitFactionGroup("player") == "Horde" and 2 or 1
	local out, at = {}, {}
	for _, s in ipairs(list) do
		local key = s.kind == "Q" and (tostring(s.name) .. "|" .. tostring(s.level) .. "|" .. tostring(s.how))
		local i = key and at[key]
		if not i then
			if key then
				at[key] = #out + 1
				s.factions = { [s.faction or 0] = true }
			end
			table.insert(out, s)
		else
			local first = out[i]
			first.factions[s.faction or 0] = true
			if s.faction == mine and first.faction ~= mine then
				s.factions = first.factions
				out[i] = s
			end
		end
	end
	for _, s in ipairs(out) do
		local f = s.factions
		if f and (f[0] or (f[1] and f[2])) then s.faction = 0 end
		if s.kind == "Q" then s.factions = nil end
	end
	return out
end

J.MergeQuestVersions = mergeQuestVersions

-- Calls done(sources) with the entry's sources, in the server's order.
function J.LoadSources(kind, e, done)
	-- One the catalog left out has nothing for the server to tell.
	if e.extra then done({}) return end
	if kind == "item" then J.LoadItemSources(e.id, done) return end -- an item that is no entry
	local key = kind .. ":" .. e.id
	if sources[key] then done(sources[key]) return end
	J.Request("W", { J.KINDS[kind].letter, tostring(e.id) }, function (result)
		if result then sources[key] = mergeQuestVersions(buildSources(result.rows)) end
		done(sources[key])
	end)
end

-- The sources of an item a server tab's provider added (kind I), such as one that starts a quest; done(nil) when it fails.
function J.LoadItemSources(item, done)
	local key = "item:" .. item
	if sources[key] then done(sources[key]) return end
	J.Request("W", { "I", tostring(item) }, function (result, err)
		if result then sources[key] = mergeQuestVersions(buildSources(result.rows)) elseif err == "none" then sources[key] = {} end
		done(sources[key])
	end)
end

-- Tofu: where the containers of a list of sources come from: sets s.from, the first source of each (and its own, two deep), and calls done() for each that arrives. The server looks up the containers of what the Collections pages list.
function J.LoadOrigins(list, done, depth)
	for _, s in ipairs(list) do
		if s.kind == "I" and not s.from then
			J.LoadItemSources(s.item, function (origins)
				local first = origins and origins[1]
				if not first or s.from == first then return end
				s.from = first
				done()
				if first.kind == "I" and (depth or 0) < 2 and first.item ~= s.item then J.LoadOrigins({ first }, done, (depth or 0) + 1) end
			end)
		end
	end
end

-- What changes by the minute for an entry sold in the coin shop or at the Black Market: done(live)
-- with { coins = wallet (nil without a shop), bags = coins in the bags, bid = copper, bids,
-- left = seconds } (bid nil when it isn't up for bid), or done(nil). Never cached.
function J.LoadLive(kind, e, done)
	if not J.Has(J.HELLO_LIVE) or e.extra or kind == "item" then done(nil) return end
	J.Request("T", { J.KINDS[kind].letter, tostring(e.id) }, function (result)
		if not result then done(nil) return end
		local coins, bid = tonumber(result[1]) or -1, tonumber(result[3]) or 0
		done({
			coins = coins >= 0 and coins or nil,
			bags = tonumber(result[2]) or 0,
			bid = bid > 0 and bid or nil,
			bids = tonumber(result[4]) or 0,
			left = tonumber(result[5]) or 0,
		})
	end)
end

J.On("CACHE_RESET", function () sources = {} end)

-----------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("COMPANION_LEARNED")
events:RegisterEvent("COMPANION_UPDATE")
events:RegisterEvent("BAG_UPDATE")
events:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
events:SetScript("OnEvent", function (self, event)
	if event == "BAG_UPDATE" or event == "PLAYERBANKSLOTS_CHANGED" then
		J.Debounce("collection-bags", 1.0, function () J.Fire("BAGS") end)
	elseif event == "COMPANION_UPDATE" and not (J.frame and J.frame:IsShown()) then
		-- Fires constantly in cities (anyone's pet or mount); the tabs read the companions
		-- again when they're opened, so there's nothing to do while the journal is closed.
		return
	else
		if event == "COMPANION_LEARNED" then
			-- One just learned has its date on the server.
			ownersAt.mounts, ownersAt.pets = nil, nil
			if J.frame and J.frame:IsShown() then J.Debounce("collection-dates", 1.0, function () J.RefreshOwners("mounts") J.RefreshOwners("pets") end) end
		end
		J.Debounce("collection-companions", 0.3, function () J.Fire("COMPANIONS") end)
	end
end)
