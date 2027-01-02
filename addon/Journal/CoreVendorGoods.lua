-- The Journal's core: what vendors sell, for every page that lists goods by what they cost, by the standing they ask for, or by the event that brings the vendor. Server side: src/JournalTofuVendorGoods.cpp (VND).
--
--   J.LoadGoods(kind, ids, done)       asks for the goods of some ids; kind "T": what costs an item (an emblem), "F": what a standing with a faction buys, or its own coin, "E": what an event's vendors sell. done(list of goods), or done(nil) without an answer
--       a good is what core reads of an entry (era, faction, raceMask, classMask, quality) and { id, item, asked (the id it answers to), name, class, subclass, invType, itemLevel, reqLevel, cost = { { item, count } }, honor, arena, copper, standing = { faction, rank (4 friendly to 7 exalted), free (the races that need none, as raceMask) } or nil, vendors = { vendor } }
--       ends: the progression stage it is gone at, 0 for never; kind "F" also lists what is gone already (J.LeaveState)
--       a vendor is { entry, era, faction, zone, name, title, ends, together = { { faction, rank } }, the standings it asks for all at once, why (0 there now, 1 absent, 2 gone, 3 never placed), talk (this character can talk to it), reason }; one row for vendors nobody can tell apart and in one state; zone "" for one without any place. The list also has .vendors, every seller
--   J.VendorWhy(v), J.VendorTag(v), J.VendorShown(v, page), J.VendorPlaced(v), J.SoldByLine(v)  a vendor's hover sentences, the words on its row, whether the page's view shows it, and "Sold by" in a good's hover
--   J.GoodSlot(good)                   the sidebar's node for where it is worn: one of J.GOOD_SLOTS
--   J.GoodType(good)                   "Head, item level 245"
--   J.OpenVendor(kind, id, vendor, wanted)  opens Exploration where a vendor { entry, name, zone } stands: kind and id as J.LoadGoods takes them, or H, P, and O without an id for honor vendors, arena vendors, and Arena Organizers (P.LoadVendors). wanted(), when given, is asked once the server has answered: false when the player has gone elsewhere meanwhile. Without a map of ours it is flagged on the game's own
--   J.CanAfford(good)                  whether this character carries the items, honor, arena points, and gold it costs
--   J.PriceText(good)                  the price in icons, green when it can be paid, else red
--   J.DrawGoodRow(row, good)           a row of core's list (J.CreateEntryRow)
--   J.GoodRow(good, more)              a good as a row of a side panel (CoreRows.lua)
--   J.BuildGoodDetail(d, page, redraw)  once: what J.DrawGood needs of a detail panel (J.CreateDetailPanel)
--   J.DrawGood(d, good)                the panel of a good: how it looks, its price with what is carried, the standing it needs, and who sells it, each a row that opens Exploration where it stands
--   J.GoodFilters()                    options for J.UseFilter: can be paid, and for this class
--   J.OnPurse(fn)                      fn() a moment after the bags, the currencies, or the gold changed

local J = Journal
local ICONS = "Interface\\Icons\\"

local SIDES = { [1] = "A", [2] = "H" }
local NEUTRAL = 3 -- a rank: hated to exalted, 0 to 7
local INVTYPES = { [0] = "", "HEAD", "NECK", "SHOULDER", "BODY", "CHEST", "WAIST", "LEGS", "FEET", "WRIST", "HAND", "FINGER", "TRINKET", "WEAPON", "SHIELD", "RANGED", "CLOAK", "2HWEAPON", "BAG", "TABARD", "ROBE", "WEAPONMAINHAND", "WEAPONOFFHAND", "HOLDABLE", "AMMO", "THROWN", "RANGEDRIGHT", "QUIVER", "RELIC" }
-- What the player's character can wear or hold for a look at it.
local WORN = {}
for name in ("HEAD SHOULDER BODY CHEST ROBE WAIST LEGS FEET WRIST HAND CLOAK WEAPON 2HWEAPON WEAPONMAINHAND WEAPONOFFHAND HOLDABLE SHIELD RANGED RANGEDRIGHT TABARD"):gmatch("%S+") do WORN[name] = true end

-- Where a good is worn, as rows of a sidebar: name, icon, and the inventory types.
J.GOOD_SLOTS = {}
local slotAt = {}
for i, s in ipairs({
	{ "Head", "INV_Helmet_03", "HEAD" }, { "Neck", "INV_Jewelry_Necklace_01", "NECK" }, { "Shoulders", "INV_Shoulder_02", "SHOULDER" }, { "Back", "INV_Misc_Cape_18", "CLOAK" },
	{ "Chest", "INV_Chest_Chain", "CHEST ROBE" }, { "Wrists", "INV_Bracer_07", "WRIST" }, { "Hands", "INV_Gauntlets_04", "HAND" }, { "Waist", "INV_Belt_03", "WAIST" },
	{ "Legs", "INV_Pants_03", "LEGS" }, { "Feet", "INV_Boots_05", "FEET" }, { "Rings", "INV_Jewelry_Ring_03", "FINGER" }, { "Trinkets", "INV_Jewelry_TrinketPVP_01", "TRINKET" },
	{ "Weapons", "INV_Sword_04", "WEAPON 2HWEAPON WEAPONMAINHAND WEAPONOFFHAND" }, { "Shields and held items", "INV_Shield_04", "SHIELD HOLDABLE" }, { "Ranged and relics", "INV_Weapon_Bow_07", "RANGED THROWN RANGEDRIGHT RELIC" },
	{ "Other goods", "INV_Misc_Bag_08", "" },
}) do
	local node = { id = "s" .. i, order = i, name = s[1], icon = ICONS .. s[2] }
	J.GOOD_SLOTS[i] = node
	for name in s[3]:gmatch("%S+") do slotAt[name] = node end
end

function J.GoodSlot(good)
	return slotAt[INVTYPES[good.invType] or ""] or J.GOOD_SLOTS[#J.GOOD_SLOTS]
end

function J.GoodType(good)
	local slot = INVTYPES[good.invType] or ""
	local _, _, _, _, _, _, kind = GetItemInfo(good.item)
	kind = J.ItemKindText(good.item, kind)
	if good.class == 12 and kind ~= "Currency" then kind = nil end -- the game files its head and shoulder enchants under Quest
	local parts = {}
	if slot ~= "" then table.insert(parts, _G["INVTYPE_" .. slot] or J.GoodSlot(good).name) end
	if kind and kind ~= "" and kind ~= "Miscellaneous" and slot ~= "CLOAK" then table.insert(parts, kind) end
	if slot ~= "" and slot ~= "BAG" and slot ~= "TABARD" and slot ~= "BODY" and good.itemLevel > 1 then table.insert(parts, "item level " .. good.itemLevel) end
	return table.concat(parts, ", ")
end

-----------------------------------------
-- a vendor's state (Vendors::Why): 0 there now, 1 absent for now, 2 gone, 3 never placed

local SIDE_NAMES = { [1] = "Alliance", [2] = "Horde" }
local SUN = { [107] = "Only once Sun's Reach reaches phase 3.", [109] = "Only once Sun's Reach has its anvil.", [114] = "Only once Sun's Reach has its alchemy lab." }

local function heldBy(holder) return SIDE_NAMES[holder] and "The " .. SIDE_NAMES[holder] .. " holds it now." or "Nobody holds it now." end

-- The sentences of a vendor's hover about where and when it is there; empty for one that always is.
function J.VendorWhy(v)
	local out = {}
	local what, a, b = tostring(v.reason or "-"):match("^([^*]*)%*?([^*]*)%*?(.*)$")
	local x, y = tonumber(a) or 0, tonumber(b) or 0
	local side = SIDE_NAMES[x] or "?"
	if what == "vb" then table.insert(out, "Only there while the " .. side .. " holds Venture Bay. " .. heldBy(y))
	elseif what == "wg" then table.insert(out, "Only there while the " .. side .. " holds Wintergrasp. " .. heldBy(y))
	elseif what == "halaa" then table.insert(out, "Only there while the " .. side .. " holds Halaa. " .. heldBy(y))
	elseif what == "wgk" then table.insert(out, "In the Wintergrasp fortress while the " .. side .. " holds it, else at the " .. side .. "'s camp. " .. heldBy(y))
	elseif what == "sun" then table.insert(out, SUN[x])
	elseif what == "on" then table.insert(out, "Only there during " .. J.Unescape(a) .. ".")
	elseif what == "off" then table.insert(out, "Away while " .. J.Unescape(a) .. " runs.")
	elseif what == "season" then table.insert(out, "Arena season " .. x .. (x < y and " is over" or " has not started") .. ". Season " .. y .. " is running.")
	elseif what == "never" then table.insert(out, "Never placed: it was never added to the game.")
	elseif what == "icc" then table.insert(out, "Inside Icecrown Citadel, in " .. (x == 1 and "an Alliance" or "a Horde") .. " raid.")
	elseif what == "av" then table.insert(out, "Inside Alterac Valley.")
	end
	if J.StageLocked(v.era or 0) then table.insert(out, J.LockLine(v.era)) end
	if v.why == 2 and what ~= "season" then table.insert(out, "Gone since progression stage " .. (v.ends or 0) .. ".")
	elseif v.why ~= 2 and J.LeaveState(v.ends) == "leaves" then table.insert(out, "Progression: only before stage " .. v.ends .. "/18.") end
	return out
end

-- The few words on a vendor's row, nil for one that always is where it says.
function J.VendorTag(v)
	if v.why == 3 then return "|cff808080Unreachable|r" end
	if v.why == 2 then return "|cffff5555" .. (tostring(v.reason or ""):find("^season") and "Gone" or "Gone since stage " .. (v.ends or 0)) .. "|r" end
	if v.why == 1 then return "|cffffa500Not there now|r" end
	if J.StageLocked(v.era or 0) then return J.StageTag(v.era) end
	if J.LeaveState(v.ends) == "leaves" then return J.LeaveTag(v.ends) end
	local reason = tostring(v.reason or "-")
	if reason ~= "-" and reason ~= "av" and not reason:find("^icc") then return "|cff9d9d9dThere now|r" end
	return nil
end

-- Whether the map can show where a vendor stands: one never placed has no spot, and Alterac Valley's are summoned inside the battleground.
function J.VendorPlaced(v)
	return v.why ~= 3 and v.reason ~= "av"
end

-- Whether a vendor shows on a page: by the view its view button shows (Account everyone, a faction its own and the neutral, Character those it can talk to), all on a page without that button.
function J.VendorShown(v, page)
	if not page or not J.ViewsOf(page) then return true end
	local view = J.ViewFor(page)
	if view == "C" then return v.talk ~= false end
	return view == "E" or not v.faction or v.faction == view
end

-- "Sold by" in a good's hover, with the vendor's state.
function J.SoldByLine(v)
	local tag = J.VendorTag(v)
	return "Sold by " .. v.name .. (J.NonEmpty(v.zone) and ", " .. v.zone or "") .. (tag and "  " .. tag or "")
end

-----------------------------------------
-- talking to the server

-- Some goods are two items alike in everything: a vendor shows one until the standing is reached and the other, which asks for none, from then on. Listed once, as the second, whose number is the lower.
local function withoutTwins(goods)
	local out, at = {}, {}
	for _, g in ipairs(goods) do
		local key = table.concat({ g.asked, g.name, g.quality, g.class, g.subclass, g.invType, g.itemLevel, g.reqLevel, g.classMask, g.raceMask, g.faction or "-", g.era, g.ends, g.id:match("[^/]*$"), g.honor, g.arena, g.copper, g.standing and g.standing.faction .. "*" .. g.standing.rank or "-", g.sold }, "|")
		local i = at[key]
		if not i then
			table.insert(out, g)
			at[key] = #out
		elseif g.item < out[i].item then
			out[i] = g
		end
	end
	return out
end

local function parse(result, kind)
	local vendors, goods = {}, {}
	for _, r in ipairs(result.rows) do
		if r[1] == "V" then
			vendors[tostring(r[2])] = { entry = tonumber(r[3]) or 0, era = tonumber(r[4]) or 0, faction = SIDES[tonumber(r[5]) or 0], zone = J.Unescape(tostring(r[6])), name = J.Unescape(tostring(r[7])), title = J.NonEmpty(J.Unescape(tostring(r[8] or "-"))), ends = tonumber(r[9]) or 0, together = {}, why = tonumber(r[11]) or 0, talk = tonumber(r[12]) ~= 0, reason = tostring(r[13] or "-") }
			if vendors[tostring(r[2])].zone == "-" then vendors[tostring(r[2])].zone = "" end
			for faction, rank in tostring(r[10] or "-"):gmatch("(%d+)%*(%d+)") do table.insert(vendors[tostring(r[2])].together, { faction = tonumber(faction), rank = tonumber(rank) }) end
		elseif r[1] == "G" then
			local function n(i) return tonumber(r[i]) or 0 end
			local g = {
				kind = kind, item = n(2), asked = n(3), quality = n(4), class = n(5), subclass = n(6), invType = n(7), itemLevel = n(8), reqLevel = n(9), classMask = n(10), classes = n(10), raceMask = n(11), faction = SIDES[n(12)], era = n(13),
				cost = {}, honor = n(15), arena = n(16), copper = n(17), standing = n(18) > 0 and n(19) > NEUTRAL and { faction = n(18), rank = n(19), free = n(21) } or nil, vendors = {}, name = J.Unescape(tostring(r[22])), ends = n(23),
			}
			J.NoteRecipe(g.item, n(24), n(25))
			g.id = g.asked .. "/" .. g.item .. "/" .. tostring(r[14])
			for item, count in tostring(r[14]):gmatch("(%d+)%*(%d+)") do table.insert(g.cost, { item = tonumber(item), count = tonumber(count) }) end
			g.sellers = tostring(r[20])
			g.sold = g.sellers
			table.insert(goods, g)
		end
	end
	for _, g in ipairs(goods) do
		for index in g.sellers:gmatch("%d+") do if vendors[index] then table.insert(g.vendors, vendors[index]) end end
		g.sellers = nil
		-- The player's own side first, then what is open, then by name.
		local own = J.OwnFaction()
		table.sort(g.vendors, function (a, b)
			local x, y = a.faction and a.faction ~= own and 1 or 0, b.faction and b.faction ~= own and 1 or 0
			if a.why ~= b.why then return a.why < b.why end
			if x ~= y then return x < y end
			if a.era ~= b.era then return a.era < b.era end
			if a.name ~= b.name then return a.name < b.name end
			return a.zone < b.zone
		end)
	end
	local out = kind == "F" and withoutTwins(goods) or goods
	-- every seller, also those that no good of the list names
	out.vendors = {}
	for _, v in pairs(vendors) do table.insert(out.vendors, v) end
	return out
end

function J.LoadGoods(kind, ids, done)
	J.Request("VND", { kind, table.concat(ids, ".") }, function (result) done(result and parse(result, kind) or nil) end)
end

local STANDS = "Interface\\GossipFrame\\VendorGossipIcon"
function J.OpenVendor(kind, id, vendor, wanted)
	if not J.VendorPlaced(vendor) then return end
	local fields = id and { kind, tostring(id), tostring(vendor.entry) } or { kind, tostring(vendor.entry) }
	-- The row's zone, for one that stands in several.
	if J.NonEmpty(vendor.zone) and not vendor.zone:find("[:;,|%%]") then table.insert(fields, vendor.zone) end
	J.Request(id and "VNDM" or "PVPV", fields, function (result)
		if wanted and not wanted() then return end
		if not result then J.Print("The server didn't answer. Try again in a moment.") return end
		local m = result.meta
		if tostring(m[1]) ~= "ok" then J.Print(vendor.name .. " can't be found right now.") return end
		local zone = J.WORLD_ZONES[tonumber(m[3]) or 0]
		if zone then
			-- the server sends tenths of a percent
			J.OpenExploreSpot(tonumber(m[3]), { x = tonumber(m[4]) / 1000, y = tonumber(m[5]) / 1000, name = vendor.name, place = zone.name, icon = STANDS })
		else
			J.Print(vendor.name .. ": " .. J.Unescape(tostring(m[2])) .. ". Flagged on your map when you are on the same one.")
		end
	end)
end

-----------------------------------------
-- prices

-- What a price is made of: { icon, name, need, have, text, currency }, currency the item Currencies has it under. Items first, then points, then gold.
local function priceParts(good)
	local out = {}
	for _, c in ipairs(good.cost) do
		local name = GetItemInfo(c.item)
		if not name then J.QueryItem(c.item) end
		table.insert(out, { icon = J.ItemIcon(c.item), name = name or "item " .. c.item, need = c.count, have = GetItemCount(c.item) or 0, currency = J.CurrencyOf(c.item) and c.item })
	end
	if good.honor > 0 then table.insert(out, { icon = "Interface\\PVPFrame\\PVP-Currency-" .. (J.OwnFaction() == "H" and "Horde" or "Alliance"), name = "honor", need = good.honor, have = GetHonorCurrency and GetHonorCurrency() or 0, currency = J.HONOR }) end
	if good.arena > 0 then table.insert(out, { icon = "Interface\\PVPFrame\\PVP-ArenaPoints-Icon", name = "arena points", need = good.arena, have = GetArenaCurrency and GetArenaCurrency() or 0, currency = J.ARENA }) end
	if good.copper > 0 then table.insert(out, { need = good.copper, have = GetMoney() or 0, text = J.Money(good.copper) }) end
	return out
end

local function paid(p) return p.have >= p.need end

function J.CanAfford(good)
	for _, p in ipairs(priceParts(good)) do if not paid(p) then return false end end
	return true
end

function J.PriceText(good)
	local out = {}
	for _, p in ipairs(priceParts(good)) do
		table.insert(out, p.text or (paid(p) and "|cff66ff66" or "|cffff6666") .. J.Number(p.need) .. "|r |T" .. p.icon .. ":13:13:0:-1|t")
	end
	return table.concat(out, "  ")
end

-----------------------------------------
-- a row, and the panel

function J.DrawGoodRow(b, good)
	local r, g, blue = J.QualityColor(good.quality)
	local kind = J.GoodType(good)
	if J.StageLocked(good.era) then kind = kind .. (kind ~= "" and "  " or "") .. J.StageTag(good.era) end
	b:Fill({ icon = J.ItemIcon(good.item), name = GetItemInfo(good.item) or good.name, color = { r, g, blue }, figure = J.PriceText(good), locked = J.StageLocked(good.era), desc = kind, marks = good })
end

-- A good as a row of a side panel (J.CreatePanelRows).
function J.GoodRow(good, more)
	local r, g, blue = J.QualityColor(good.quality)
	local kind, locked = J.GoodType(good), J.StageLocked(good.era)
	if locked then kind = kind .. (kind ~= "" and "  " or "") .. J.StageTag(good.era) end
	return J.ItemRow(good.item, J.Derive({ name = good.name, quality = good.quality, color = { r, g, blue }, figure = J.PriceText(good), locked = locked, desc = J.NonEmpty(kind) }, more or {}))
end

-- page: the sub-tab's key, redraw(): draws the panel again.
function J.BuildGoodDetail(d, page, redraw)
	J.CreatePanelRows(d, { page = page, redraw = redraw })
	d.goodPage = page
	d.goodIcons = d.Pool(function ()
		local b = J.CreateItemButton(d.content, 34)
		b:SetScript("OnEnter", function (self) J.ShowItemTooltip(self, self.good.item) end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		b:SetScript("OnClick", function (self) J.OpenItemClick(self.good.item, self.good.name, self.good.quality) end)
		return b
	end)
end

-- How a good looks: a weapon or shield by itself, armor on the player's character; false for what can't be seen.
local function drawLook(model, good)
	if J.ShowWeapon(model, good.item) then return true end
	model.shownWeapon = nil
	local slot = INVTYPES[good.invType]
	if not WORN[slot] then return false end
	local key = "item:" .. good.item
	-- Drawn again for every change of the bags: the character is only loaded for another item, or after it was hidden.
	if model.playerKey ~= key or not model.mvEntry then
		J.ShowPlayer(model, key, function (m)
			m:Undress()
			m:TryOn(key)
		end, slot == "CLOAK" and 0.5 + math.pi or nil)
	end
	return true
end

local STANDINGS = 7 -- hated to exalted, 0 to 7

-- A city sells its mounts to its own race whatever the standing.
function J.NeedsNoStanding(s)
	return (s.free or 0) > 0 and not J.OtherRace({ raceMask = s.free })
end

function J.DrawGood(d, good)
	if d.model and not drawLook(d.model, good) then d.NoModel() end
	local name = GetItemInfo(good.item) or good.name
	local b, top = d.goodIcons:Get(), d.y
	b.good = good
	b.icon:SetTexture(J.ItemIcon(good.item))
	d.Put(b, 2, 2)
	local r, g, blue = J.QualityColor(good.quality)
	d.Line(name, r, g, blue, "GameFontNormal", 44)
	local kind = J.GoodType(good)
	if kind ~= "" then d.Line(kind, 0.8, 0.8, 0.8, nil, 44) end
	d.y = math.max(d.y, top + 42)
	for _, x in ipairs(J.Restrictions(good)) do d.Line(x.kind == "faction" and J.FactionText(x.id, x.text) or x.text, 0.9, 0.9, 0.9) end
	if good.reqLevel > 1 then d.Line("Requires level " .. good.reqLevel, 0.8, 0.8, 0.8) end
	if J.StageLocked(good.era) then d.Line(J.LockLine(good.era), unpack(J.LOCK_LINE_COLOR)) end

	if d.Fold("price", "Price") then
		for _, p in ipairs(priceParts(good)) do
			local ok = paid(p)
			local says = p.text and (ok and "You have enough." or "You don't have enough gold.") or "You have " .. J.Number(p.have) .. (ok and "." or ", " .. J.Number(p.need - p.have) .. " short.")
			local name = p.text or J.Number(p.need) .. " " .. p.name
			d.Row({ text = name, name = p.name or name, icon = p.icon or "Interface\\Icons\\INV_Misc_Coin_01", item = p.currency, desc = (ok and "|cff66ff66" or "|cffff6666") .. says .. "|r" })
		end
		local s = good.standing
		if s then
			local faction, _, standing = GetFactionInfoByID and GetFactionInfoByID(s.faction)
			local label = _G["FACTION_STANDING_LABEL" .. math.min(s.rank, STANDINGS) + 1] or ""
			local met = J.NeedsNoStanding(s) or standing and standing > s.rank
			local opens = J.IsReputation and J.IsReputation(s.faction)
			d.Row({ text = "Requires " .. label .. (faction and " with " .. faction or ""), done = met and true or false, color = met and { 0.4, 1, 0.4 } or { 1, 0.4, 0.4 }, click = opens and function () Journal.OpenReputation(s.faction) end or nil, tip = opens and "Click to open this faction on Reputations." or nil })
		end
	end
	local sellers = {}
	for _, v in ipairs(good.vendors) do if J.VendorShown(v, d.goodPage) then table.insert(sellers, v) end end
	if d.Fold("sellers", "Vendors", J.Number(#sellers), nil, #sellers) then
		for _, v in ipairs(sellers) do d.Row(J.VendorRow(good.kind, good.asked, v, function () return Journal.IsTabShown(d.goodPage) end)) end
	end
end

function J.GoodFilters()
	local function mine(e) return J.UsableBy(e, select(2, UnitClass("player"))) end
	local out = J.Filters.Choices("Availability", {
		{ "afford", "Can be paid now", function (e) return e.cost ~= nil and J.CanAfford(e) end, nil, "This character carries what it costs." },
		{ "short", "Can't be paid yet", function (e) return e.cost ~= nil and not J.CanAfford(e) end },
	})
	for _, c in ipairs(J.Filters.Choices("Type", {
		{ "mine", "For my class", function (e) return e.cost ~= nil and mine(e) end, nil, "The armor and weapons this class uses at its level, and everything that isn't worn." },
		{ "others", "For other classes", function (e) return e.cost ~= nil and not mine(e) end },
	})) do table.insert(out, c) end
	return out
end

-- The details of an entry together with its goods (Reputations, World Events). asks: functions (got), each asks the server for one thing and calls got(details or nil); the first details that come are the answer. kept: the caller's goods by entry id, asked again when the character's stage has changed. goods(list), optional, makes what is kept of them. done gets the details with .goods, or { failed = true }.
function J.LoadWithGoods(kept, id, kind, ids, asks, done, goods)
	local out, waiting = nil, #asks + 1
	local function got(details)
		out = out or details
		waiting = waiting - 1
		if waiting > 0 then return end
		if out then out.goods = kept[id] end
		done(out or { failed = true })
	end
	for _, ask in ipairs(asks) do ask(got) end
	if kept[id] and kept[id].stage == J.state then got() return end
	J.LoadGoods(kind, ids, function (list)
		if list then
			list = goods and goods(list) or list
			list.stage = J.state
			kept[id] = list
		end
		got()
	end)
end

-----------------------------------------
-- the purse

local listeners = {}
function J.OnPurse(fn) table.insert(listeners, fn) end
do
	local f = CreateFrame("Frame")
	for _, event in ipairs({ "BAG_UPDATE", "CURRENCY_DISPLAY_UPDATE", "HONOR_CURRENCY_UPDATE", "PLAYER_MONEY" }) do f:RegisterEvent(event) end
	f:SetScript("OnEvent", function () J.Debounce("purse", 0.3, function () for _, fn in ipairs(listeners) do fn() end end) end)
end
