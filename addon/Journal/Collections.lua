-- The Mounts and Pets tabs, and what every Collections page shares: what a source row says and opens, and the Source button. Tofu: at the left a search box, the Organize button, and core's sidebar with the page's categories (CollectionTree.lua); in the middle the category's list with its count and order; at the right the selected one's model, a Summon button, and Source. The item pages (Toys, Consumables, Wardrobe, Curiosities, Treasures) are in TofuCabinet.lua. Data from CollectionData.lua.

local J = Journal
local setShown = J.SetShown
local band = bit.band

local RAIL_WIDTH = J.RAIL_WIDE
local LIST_WIDTH = 256
local ROW_HEIGHT = 40
-- With DragonUI: its Mounts window's 46px row plate (the height the art is cut at).
local DUI_ROW_HEIGHT = 46
local DUI_ROW_ICON = 38
local DUI_INFO_ICON = 40

local SOURCE_ICONS = {
	V = "Interface\\GossipFrame\\VendorGossipIcon",
	D = "Interface\\Icons\\INV_Misc_Bag_07",
	G = "Interface\\Icons\\INV_Box_02",
	P = "Interface\\Icons\\INV_Misc_Bag_11",
	F = "Interface\\Icons\\Trade_Fishing",
	R = "Interface\\Icons\\INV_Misc_Map02",
	Q = "Interface\\GossipFrame\\AvailableQuestIcon",
	A = "Interface\\AchievementFrame\\UI-Achievement-TinyShield",
	T = "Interface\\GossipFrame\\TrainerGossipIcon",
	N = "Interface\\GossipFrame\\GossipGossipIcon",
	S = "Interface\\Icons\\INV_Misc_Coin_16",
	B = "Interface\\Icons\\INV_Misc_Coin_02",
	U = "Interface\\GossipFrame\\TabardGossipIcon",
	H = "Interface\\Icons\\INV_Hammer_23",
}
local BOSS_ICON = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
local MORE_NAMES = { V = "vendors", D = "creatures", G = "chests", P = "pockets", F = "fishing spots", I = "containers",
	Q = "quests", A = "achievements", C = "recipes", T = "trainers", S = "shop offers", B = "Black Market listings",
	U = "guild rewards" }
-- Guild reputation ranks (mod-guild-levels uses the standing ranks, 7 = Exalted).
local RANK_NAMES = { [0] = "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }

-- The pet that comes out on its own, kept by the realm's pet loot module (mod-pet-loot) under its
-- own prefix: "G" asks, "S:<spell>" picks (0 = off); it answers "A:<spell>" or "OFF". J.autoSummon
-- stays nil until it answers, so a realm without it never shows the box.
local AUTO_PREFIX = "PETLOOT"

local function sendAutoSummon(msg)
	SendAddonMessage(AUTO_PREFIX, msg, "WHISPER", UnitName("player"))
end

local autoEvents = CreateFrame("Frame")
autoEvents:RegisterEvent("CHAT_MSG_ADDON")
autoEvents:SetScript("OnEvent", function (_, _, prefix, message, _, sender)
	if prefix ~= AUTO_PREFIX or sender ~= UnitName("player") then return end
	local spell = message:match("^A:(%d+)$")
	if spell then
		J.autoSummon = tonumber(spell)
	elseif message == "OFF" then
		J.autoSummon = nil
	else
		return
	end
	J.Fire("AUTO_SUMMON")
end)
J.On("LOGIN", function () J.After(3, function () sendAutoSummon("G") end) end)

-- "12 [icon] 2 [icon]" for an extended cost's "id*count/id*count".
local function itemCosts(text)
	if not text or text == "-" or text == "" then return nil end
	local parts = {}
	for idText, count in tostring(text):gmatch("(%d+)%*(%d+)") do
		local id = tonumber(idText)
		local icon = J.ItemIcon(id)
		if not GetItemInfo(id) then J.QueryItem(id) end
		table.insert(parts, count .. " |T" .. icon .. ":14:14:0:0|t")
	end
	return #parts > 0 and table.concat(parts, " ") or nil
end

local function costText(s)
	local parts = {}
	if s.copper and s.copper > 0 then table.insert(parts, J.Money(s.copper)) end
	if s.honor and s.honor > 0 then
		local faction = UnitFactionGroup and UnitFactionGroup("player") or "Alliance"
		table.insert(parts, J.Number(s.honor) .. " |TInterface\\PVPFrame\\PVP-Currency-" .. faction .. ":14:14:0:0|t")
	end
	if s.arena and s.arena > 0 then
		table.insert(parts, J.Number(s.arena) .. " |TInterface\\PVPFrame\\PVP-ArenaPoints-Icon:14:14:0:0|t")
	end
	local items = itemCosts(s.items)
	if items then table.insert(parts, items) end
	return #parts > 0 and table.concat(parts, "  ") or nil
end

-- Tofu: "2% (about 1 in 50 kills)", from the exact chance when the server sends it.
local function chanceOf(s, per)
	if s.ppm then
		if s.ppm < 100 then return "under 0.01%" end
		return J.ChanceText(s.ppm / 100, per)
	end
	return s.chance and s.chance > 0 and J.ChanceText(s.chance, per) or nil
end

-- Tofu: what else a source asks for, or when it is there; each is a part of the row's second line. told: the holiday is in the line already.
local function addLimits(bits, s, told)
	if s.standing then table.insert(bits, (RANK_NAMES[s.standingRank] or "in good standing") .. " with " .. s.standing) end
	if s.pvpRank then table.insert(bits, "PvP rank " .. s.pvpRank) end
	if s.rating then table.insert(bits, "arena rating " .. J.Number(s.rating)) end
	if s.team then table.insert(bits, s.team == 1 and J.FactionText("A", "Alliance") or J.FactionText("H", "Horde")) end
	if s.hard then table.insert(bits, "|cffff8020only on the hard version of the fight|r") end
	if s.onQuest then table.insert(bits, "only while you are on its quest") end
	if s.holiday and not told then table.insert(bits, "|cff66ccffDuring " .. s.holiday .. "|r") end
	if s.untilState then
		local gone = J.Has(J.HELLO_PROGRESSION) and (J.state or 18) >= s.untilState
		table.insert(bits, (gone and "|cffff5555" or "|cffc299ff") .. "only before progression stage " .. s.untilState .. "|r")
	end
end

local function joined(...)
	local bits = {}
	for i = 1, select("#", ...) do
		local bit = select(i, ...)
		if bit and bit ~= "" then table.insert(bits, bit) end
	end
	return bits
end

-- The title, the line under it and the icon of a source row. Tofu: a container's has a second line once J.LoadOrigins knows where it comes from. live: J.LoadLive's answer, once it
-- is in, for the coin shop and Black Market rows.
local describe
function describe(s, live)
	local title, detail, icon = "", nil, SOURCE_ICONS[s.kind]
	local PER = { D = "kills", G = "chests", P = "pockets", F = "catches", I = "" }
	local chance = chanceOf(s, s.school and "catches" or PER[s.kind])
	if s.kind == "V" then
		title = "Vendor: " .. s.name
		local bits = {}
		if s.where ~= "" then table.insert(bits, s.where) end
		local cost = costText(s)
		if cost then table.insert(bits, cost) end
		if s.event ~= "" then table.insert(bits, "|cff66ccffDuring " .. s.event .. "|r") end
		addLimits(bits, s, true)
		detail = table.concat(bits, " - ")
	elseif s.kind == "D" then
		title = (s.instance and s.instance > 0 and s.boss and s.boss > 0 and "Boss: " or "Drop: ") .. s.name
			.. (s.rare and " |cffc0c0c0(Rare)|r" or "")
		if s.instance and s.instance > 0 then icon = BOSS_ICON end
		local bits = joined(s.where, s.tabs and s.tabs ~= "" and "|cffffd200" .. s.tabs .. "|r", chance)
		addLimits(bits, s)
		detail = table.concat(bits, " - ")
	elseif s.kind == "G" then
		title = (s.school and "Fishing: " or "Chest: ") .. s.name
		if s.school then icon = SOURCE_ICONS.F end
		local bits = joined(s.where, s.tabs and s.tabs ~= "" and "|cffffd200" .. s.tabs .. "|r", chance)
		addLimits(bits, s)
		detail = table.concat(bits, " - ")
	elseif s.kind == "P" then
		title = "Pickpocket: " .. s.name
		local bits = joined(s.where, chance)
		addLimits(bits, s)
		detail = table.concat(bits, " - ")
	elseif s.kind == "F" then
		title = "Fishing: " .. s.name
		local bits = joined(chance)
		addLimits(bits, s)
		detail = table.concat(bits, " - ")
	elseif s.kind == "I" then
		local name = GetItemInfo(s.item)
		if not name then J.QueryItem(s.item) end
		title = (s.how == 1 and "Made with: " or s.how == 2 and "From: " or "Contained in: ") .. (name or ("item " .. s.item))
		local bits = joined(s.how == 1 and "use it to get one" or s.how == 2 and "when its time runs out" or chance, s.how == 1 and s.ppm and s.ppm < 1000000 and chance or nil)
		addLimits(bits, s)
		detail = table.concat(bits, " - ")
		if s.from then
			local from, how = describe(s.from)
			detail = detail .. "\n|cffc0c0c0To get that:|r " .. from .. (how and how ~= "" and " - " .. how:gsub("\n", " ") or "")
		end
		icon = J.ItemIcon(s.item)
	elseif s.kind == "R" and (s.oneIn or 0) > 0 then
		title = "World drop (very rare)"
		detail = "Any creature can drop it, about 1 in " .. J.Number(s.oneIn) .. " kills"
	elseif s.kind == "R" then
		title = "World drop"
		detail = "Drops from many creatures around the world"
	elseif s.kind == "Q" then
		title = (s.how == 1 and "By mail after: " or s.how == 3 and "Given at the start of: " or "Quest: ") .. s.name
		local bits = {}
		if s.repeats then table.insert(bits, s.repeats == 1 and "daily" or "weekly") end
		if s.giver ~= "" then table.insert(bits, "from " .. s.giver) end
		if s.where ~= "" then table.insert(bits, s.where) end
		if s.level and s.level > 0 then table.insert(bits, "level " .. s.level) end
		if s.faction == 1 then table.insert(bits, J.FactionText("A", "Alliance")) elseif s.faction == 2 then table.insert(bits, J.FactionText("H", "Horde")) end
		if s.how == 1 and s.ppm and s.ppm < 1000000 then table.insert(bits, chanceOf(s)) end
		if s.how == 2 then
			local boss = s.name:match("^World Event Dungeon %- (.+)$")
			title = "Dungeon Finder: " .. (boss or s.name)
			bits = { "once a day" }
		end
		addLimits(bits, s)
		detail = table.concat(bits, ", ")
	elseif s.kind == "A" then
		local ok, _, name, points, _, _, _, _, description, _, achIcon = pcall(GetAchievementInfo, s.achievement)
		title = "Achievement: " .. (ok and name or ("#" .. s.achievement))
		detail = ok and description or nil
		if ok and points and points > 0 then detail = (detail and (detail .. " ") or "") .. "(" .. points .. " points)" end
		if ok and achIcon then icon = achIcon end
	elseif s.kind == "C" then
		local recipe, _, spellIcon = GetSpellInfo(s.spell)
		title = "Profession: " .. s.name .. (s.rank and s.rank > 0 and (" (" .. s.rank .. ")") or "")
		local bits = { recipe }
		if s.recipe then
			local name = GetItemInfo(s.recipe)
			if not name then J.QueryItem(s.recipe) end
			table.insert(bits, "from " .. (name or "a recipe"))
		elseif recipe then
			table.insert(bits, "from a trainer")
		end
		if s.reqSpell then
			local spec = GetSpellInfo(s.reqSpell)
			if spec then table.insert(bits, "|cffff8020needs " .. spec .. "|r") end
		end
		detail = table.concat(bits, " - ")
		icon = spellIcon or "Interface\\Icons\\Trade_Engineering"
	elseif s.kind == "T" then
		local cls = J.ClassName(s.class)
		title = "Trainer: " .. (cls and (cls .. " trainers") or s.name)
		local bits = {}
		if s.level and s.level > 0 then table.insert(bits, "level " .. s.level) end
		if s.copper and s.copper > 0 then table.insert(bits, J.Money(s.copper)) end
		if s.name ~= "" then table.insert(bits, s.name .. (s.where ~= "" and (", " .. s.where) or "")) end
		if s.trainers and s.trainers > 1 then table.insert(bits, "and " .. (s.trainers - 1) .. " more") end
		detail = table.concat(bits, " - ")
	elseif s.kind == "S" then
		title = "Coin Shop: " .. J.Number(s.coins) .. " |T" .. J.ItemIcon(J.BOSS_COIN) .. ":14:14:0:0|t coins"
		icon = J.ItemIcon(J.BOSS_COIN)
		local bits = { "In the launcher's Shop tab" }
		if live and live.coins then
			-- The shop spends the wallet only: coins in the bags go in at Pix Xizzix first.
			local text = "you have " .. J.Number(live.coins) .. (live.bags and live.bags > 0 and (" (+" .. J.Number(live.bags) .. " in your bags)") or "")
			table.insert(bits, (live.coins >= s.coins and "|cff66ff66" or "|cffffd200") .. text .. "|r")
			if live.coins < s.coins and live.coins + (live.bags or 0) >= s.coins then
				table.insert(bits, "put your bag coins in your wallet with Pix Xizzix in Booty Bay")
			end
		else
			table.insert(bits, "coins come from dungeon and raid bosses")
		end
		detail = table.concat(bits, " - ")
	elseif s.kind == "B" then
		title = "Black Market: " .. s.name
		local bits = {}
		if s.where ~= "" then table.insert(bits, s.where) end
		if live and live.bid then
			table.insert(bits, "|cff66ff66Up for bid now: " .. J.Money(live.bid) .. (live.bids > 0 and "" or " to start")
				.. ", " .. J.Duration(live.left) .. " left|r")
		else
			table.insert(bits, "bids from " .. J.Money(s.copper) .. " on the days it's up for auction")
		end
		detail = table.concat(bits, " - ")
	elseif s.kind == "U" then
		title = "Guild Vendor: " .. s.name .. (s.vendors and s.vendors > 1 and " |cffc0c0c0(every capital)|r" or "")
		local bits = {}
		if s.where ~= "" then table.insert(bits, s.where) end
		table.insert(bits, "guild level " .. s.guildLevel .. ", " .. (RANK_NAMES[s.rank] or ("rank " .. s.rank)) .. " with your guild")
		if s.copper and s.copper > 0 then table.insert(bits, J.Money(s.copper)) end
		if s.faction == 1 then table.insert(bits, J.FactionText("A", "Alliance")) elseif s.faction == 2 then table.insert(bits, J.FactionText("H", "Horde")) end
		detail = table.concat(bits, " - ")
	elseif s.kind == "H" then
		title = "Auction House"
		detail = "Someone puts one up for auction now and then"
	elseif s.kind == "N" then
		title = s.text
	elseif s.kind == "+" then
		title = "|cff9d9d9d...and " .. s.more .. " more " .. (MORE_NAMES[s.of] or "sources") .. "|r"
		icon = nil
	end
	if J.StageLocked(s.reqState) then
		-- The shop opens an offer once any character of the account gets there.
		detail = (detail and detail ~= "" and (detail .. " - ") or "") .. J.StageTag(s.reqState)
			.. (s.kind == "S" and "|cffff5555 on any of your characters|r" or "")
	end
	return title, detail, icon
end

J.DescribeSource = describe

-- Tofu: what a click on a source does, as the hover's last line, or nil when it does nothing (the auction house, a world drop); and what does it.
local function opens(s, name)
	if (s.kind == "D" or s.kind == "G") and s.instance and s.instance > 0 then return "Click to open it in the dungeon journal." end
	if s.kind == "A" then return "Click to open the achievement." end
	if s.kind == "I" then
		local link = J.CollectionLink(s.item)
		if link then return link.tip end
		return s.from and opens(s.from, name)
	end
	if s.placed then return "Click to flag " .. (name and s.name and s.name ~= "" and s.name or "it") .. " on your map." end
end

-- Where a click goes: the source most likely to give it that a click can show, with the hover's line for it. One that always gives it (a vendor, a quest, an achievement) comes before a drop, a drop by its chance, and one the realm hasn't opened yet last.
function J.LikeliestSource(list)
	local best, bestScore, does
	for _, s in ipairs(list) do
		local line = opens(s, true)
		if line then
			local chance = s.ppm and s.ppm / 10000 or s.chance and s.chance > 0 and s.chance / 100 or 100
			local score = chance - (s.untilState and (J.state or 18) >= s.untilState and 1000 or 0) - (J.StageLocked(s.reqState) and 1000 or 0)
			if not best or score > bestScore then best, bestScore, does = s, score, line end
		end
	end
	return best, does
end

-- Opens a source of an entry: its achievement, its boss in the dungeon journal, the page or the source of its box, or a flag on the map. say(text) is told where the flag went; the chat is when there's none.
function J.OpenSource(kind, e, s, say)
	if not s then return end
	if (s.kind == "D" or s.kind == "G") and s.instance and s.instance > 0 then
		J.OpenInstance(s.instance, { boss = s.boss and s.boss > 0 and s.boss or nil, tab = "loot", variant = s.variant })
	elseif s.kind == "A" then
		if Journal.OpenAchievement and Journal.OpenAchievement(s.achievement) then return end
		if not AchievementFrame and AchievementFrame_LoadUI then AchievementFrame_LoadUI() end
		if AchievementFrame and AchievementFrame_SelectAchievement then
			ShowUIPanel(AchievementFrame)
			AchievementFrame_SelectAchievement(s.achievement)
		end
	elseif s.kind == "I" then
		local link = J.CollectionLink(s.item)
		if link then link.open() elseif s.from then J.OpenSource("item", { id = s.item }, s.from, say) end
	elseif s.placed then
		J.ShowSourceOnMap(kind, e, s, function (where)
			local text = where and ("|cff66ff66Flagged on your map:|r " .. where) or "|cff9d9d9dNot on any map the Journal knows|r"
			if say then say(text) else J.Print(text) end
		end)
	end
end

-- Tofu: the Source button of a Collections page: the hover lists every source, and a click goes to the likeliest one. b:SetEntry(entry) asks for its sources, once an entry. kind "item": for items that are no entries, { id = item, title = what the hover says at its top, none = what it says without a source }.
function J.CreateSourceButton(parent, kind)
	local b = J.CreateButton(parent, "Source", 80, 24)
	local of = {} -- { entry =, list =, live = }, list nil until the answer is in and false when there was none
	b:SetScript("OnClick", function () if of.list then J.OpenSource(kind, of.entry, (J.LikeliestSource(of.list))) end end)
	J.SetTooltip(b, function (tip)
		tip:SetText(of.entry and of.entry.title or "Where to get it", 1, 1, 1)
		local list = of.list
		if not list or #list == 0 then
			tip:AddLine(list and (of.entry.none or "Nothing on this realm gives it.") or list == nil and "Loading..." or "Couldn't ask the server.", 0.6, 0.6, 0.6, true)
			return
		end
		for _, s in ipairs(list) do
			local t, detail, icon = describe(s, of.live)
			tip:AddLine((icon and "|T" .. icon .. ":16:16:0:0|t " or "") .. (t or ""), 1, 0.82, 0, true)
			-- The percentage is enough here.
			if detail and detail ~= "" then tip:AddLine((detail:gsub(" %(about 1 in [^)]*%)", "")), 1, 1, 1, true) end
		end
		local _, does = J.LikeliestSource(list)
		if does then
			tip:AddLine(" ")
			tip:AddLine(does, 0.1, 1, 0.1, true)
		end
	end, "ANCHOR_TOP")
	-- An answer that comes in while the button is hovered shows at once.
	local function changed() if GameTooltip:IsOwned(b) then b:GetScript("OnEnter")(b) end end
	function b:SetEntry(e)
		if of.entry == e then return end
		local mine = { entry = e }
		of = mine
		changed()
		if not e then return end
		J.LoadSources(kind, e, function (list)
			mine.list = list or false
			local function answered() if of == mine then changed() end end
			answered()
			if not list then return end
			J.LoadOrigins(list, answered)
			for _, s in ipairs(list) do
				if s.kind == "S" or s.kind == "B" then
					J.LoadLive(kind, e, function (live) mine.live = live or mine.live answered() end)
					break
				end
			end
		end)
	end
	return b
end

-- Tofu: the Pin button of a Collections page: keeps the one shown in the sidebar's row Pinned, for the whole account. b:SetEntry(id).
function J.CreatePinButton(parent, kind)
	local b = J.CreateButton(parent, "Pin", 54, 24)
	b:SetScript("OnClick", function (self) if self.id then J.TogglePin(kind, self.id) end end)
	J.SetTooltip(b, function (tip)
		local pinned = b.id and J.IsPinned(kind, b.id)
		tip:SetText(pinned and "Unpin" or "Pin", 1, 1, 1)
		tip:AddLine(pinned and "Takes it out of Pinned." or "Keeps it in Pinned, the first category of this page, for all your characters.", 1, 0.82, 0, true)
	end, "ANCHOR_TOP")
	function b:SetEntry(id)
		self.id = id
		self:SetText(J.IsPinned(kind, id) and "Unpin" or "Pin")
	end
	return b
end

-- DragonUI's Mounts and Pets window, when it's there: its art for the rows and the selected one,
-- and its favourites, so a star set here shows there and the other way round.
local function dragonCollections()
	if not J.Dragon() then return nil end
	local CO = _G.DragonUI and _G.DragonUI.Collections
	if CO and CO.TEX and CO.ROW_COORDS and CO.FAV_COORD and CO.MODEL_BG_COORD and CO.IsFavorite and CO.ToggleFavorite then
		return CO
	end
end

-----------------------------------------
-- one tab

-- Tofu: the sub-tab's label. The trophy kinds are the account's: a filled slot counts for both factions, unless the item is one faction's.
function J.ReportCollection(kind, have, total)
	local info = J.KINDS[kind]
	J.ReportProgress(kind, J.ViewFor(kind), have, total, (info.have or "Collected") .. (info.trophy and " on the account: in their trophy slots" .. (kind == "consumables" and ", and used once" or kind == "curiosities" and ", or used up" or kind == "fish" and "; a key once one of you has had it" or "") .. ". Both factions share the slots." or " by the characters of the view shown."))
end

-- The same without the page: the catalog, then what is owned.
local function provideProgress(kind)
	local info = J.KINDS[kind]
	J.ProvideProgress(kind, function (fresh)
		if not J.Has(J.HELLO_COLLECTIONS) then return end
		J.LoadCatalog(kind, function (catalog)
			if not catalog then return end
			local function count()
				local have, total
				if info.item then have, total = J.PlaceCount(kind, catalog) else have, total = J.CollectionCount(kind, catalog) end
				J.ReportCollection(kind, have, total)
			end
			if not fresh then count() return end
			if info.consumable then
				J.RefreshToys(function () J.RefreshOwners(kind, function () J.RefreshTrophies(count) end) end)
			elseif info.trophy then
				-- Tofu (C15): used-up curiosities and keys come with where the toys are.
				if info.held and kind ~= "toys" then J.RefreshToys(function () J.RefreshTrophies(count) end) else J.RefreshTrophies(count) end
			elseif info.item then J.RefreshToys(function () J.RefreshOwners(kind, count) end)
			else
				if kind == "mounts" then J.Fire("COMPANIONS") end
				J.RefreshOwners(kind, count)
			end
		end)
	end)
end

-- Mounts, and Pets.
local function buildTab(kind, panel)
	local info = J.KINDS[kind]
	local state = { selected = nil, entries = {}, catalog = nil }
	local CO = dragonCollections()
	-- Favourites are DragonUI's, per companion kind.
	local favKind = CO and info.companion
	local rowHeight = CO and DUI_ROW_HEIGHT or ROW_HEIGHT

	-- Keyed by the creature the client lists the companion with, as DragonUI's window does; only
	-- one you own can be a favourite.
	local function favoriteId(e)
		local c = favKind and J.Companion(kind, e)
		return c and c.creature
	end
	local function isFavorite(e)
		local id = favoriteId(e)
		return id ~= nil and CO.IsFavorite(favKind, id)
	end

	local shell = J.CreatePageBody(panel)
	local body = shell.body

	-- left: search, Organize, categories (the Filter button is in the title bar), and for mounts the button of the best ones over them

	local side = J.CreateSide(body, RAIL_WIDTH)

	local render, pickCategory
	local choice = J.CollectionChoice(kind)

	local search = J.CreateSearch(side, RAIL_WIDTH - 110, { hint = "Search " .. info.name:lower() })
	local top = kind == "mounts" and 28 or 0
	search:SetPoint("TOPLEFT", side, "TOPLEFT", 8, -4 - top)

	local organize = J.CreateOrganize(side, 96, {
		orders = function () return J.CollectionOrders(kind) end,
		current = function () return J.CollectionOrder(kind) end,
		pick = function (key)
			choice.order = key
			pickCategory(choice[key])
		end,
	})
	organize:SetPoint("TOPRIGHT", side, "TOPRIGHT", 0, -3 - top)

	local rail = J.CreateRail(side, function (id) pickCategory(id) end, { top = 30 + top, width = RAIL_WIDTH, folders = true })

	-- middle: count, order, list

	local left = CreateFrame("Frame", nil, body)
	left:SetPoint("TOPLEFT", side, "TOPRIGHT", 6, 0)
	left:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT", 6, 0)
	left:SetWidth(LIST_WIDTH)

	-- Every page has the newest five over its list (core's J.CreateListHead), with the column heads; a click summons a mount or a pet, and shows anything else.
	local randomRow = favKind and CO.SummonRandomFavorite
	local head = J.CreateListHead(left, {
		key = kind, title = info.recent or "Recent " .. info.name:lower(), gap = randomRow and 22 or 0,
		tip = "By when you first had it. The Journal starts counting the first time it sees your collection: what you had before then is the oldest, in name order.",
		newest = function (n) return J.RecentEntries(kind, state.catalog, n) end,
		icon = function (e) return J.EntryIcon(kind, e) end,
		click = function (e) J.SummonCompanion(kind, e) end,
		tooltip = function (tip, e)
			tip:SetHyperlink("spell:" .. e.id)
			tip:AddLine("Collected on " .. J.FormatDate(J.AcquiredAt(kind, e)) .. ".", 1, 1, 1)
			tip:AddLine("Click to summon it.", 0.6, 0.8, 1)
		end,
	})

	-- DragonUI's Random Favorite, from its window's top band: the same picker, and dragged it is
	-- the same macro.
	if randomRow then
		local random = CreateFrame("Button", nil, left)
		random:SetSize(20, 20)
		random:SetPoint("TOPRIGHT", left, "TOPRIGHT", -6, -29)
		local icon = random:CreateTexture(nil, "ARTWORK")
		icon:SetAllPoints(random)
		icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		icon:SetTexture(CO.RandomIcon and CO.RandomIcon[favKind] or "Interface\\Icons\\INV_Misc_Dice_01")
		random:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
		random:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
		local caption = left:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		caption:SetPoint("RIGHT", random, "LEFT", -5, 0)
		caption:SetText("Random favorite")
		random:SetScript("OnClick", function ()
			CO.SummonRandomFavorite(favKind)
			J.Debounce("collection-companions", 0.5, function () J.Fire("COMPANIONS") end)
		end)
		if CO.EnsureRandomMacro then
			random:RegisterForDrag("LeftButton")
			random:SetScript("OnDragStart", function ()
				local index = CO.EnsureRandomMacro(favKind)
				if index then PickupMacro(index) end
			end)
		end
		J.SetTooltip(random, function (tip)
			tip:SetText(kind == "mounts" and "Summon Random Favorite Mount" or "Summon Random Favorite Pet", 1, 1, 1)
			tip:AddLine(kind == "mounts" and "Summons and dismisses a favorite mount that is usable in the current area."
				or "Summons and dismisses a favorite pet.", 1, 0.82, 0, true)
			tip:AddLine("With no favorites it picks from your whole collection.", 1, 0.82, 0, true)
			if CO.EnsureRandomMacro then tip:AddLine("Drag to place it on an action bar.", 0.6, 0.8, 1, true) end
		end, "ANCHOR_LEFT")
	end

	local listInset = J.CreateInset(left)
	listInset:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -head.height)
	listInset:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", 0, 0)

	-- Dragged onto an action bar like the stock companion buttons: one you own, by the index the client lists it at right now.
	local function pickup(e)
		local c = e and e.here and J.CompanionNow(kind, e)
		if c then PickupCompanion(info.companion, c.index) end
	end

	-- One the catalog leaves out but the character has sits in its extras (CollectionData.lua).
	local function entryById(id)
		local c = state.catalog
		return c and (c.byId[id] or (c.extras and c.extras[id])) or nil
	end

	local function select(e)
		state.selected = e
		JournalCharDB.collectionSelected = JournalCharDB.collectionSelected or {}
		JournalCharDB.collectionSelected[kind] = e and e.id or nil
		render()
	end

	local function makeRow(b)
		if CO then
			-- DragonUI's row: plate, gold selected plate over the icon, its hover, a favourite star on
			-- the icon's corner.
			local function plate(layer, coords, sublevel)
				local t = b:CreateTexture(nil, layer, nil, sublevel)
				t:SetTexture(CO.TEX.rows)
				t:SetTexCoord(unpack(coords))
				t:SetAllPoints(b)
				return t
			end
			plate("BACKGROUND", CO.ROW_COORDS.background)
			b.selectedBg = plate("ARTWORK", CO.ROW_COORDS.selected, 1)
			plate("HIGHLIGHT", CO.ROW_COORDS.highlight)
			b.icon = b:CreateTexture(nil, "BORDER")
			b.icon:SetSize(DUI_ROW_ICON, DUI_ROW_ICON)
			b.icon:SetPoint("LEFT", b, "LEFT", 8, 0)
			b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			b.star = b:CreateTexture(nil, "OVERLAY")
			b.star:SetSize(20, 20)
			b.star:SetPoint("TOPLEFT", b.icon, "TOPLEFT", -7, 7)
			b.star:SetTexture(CO.TEX.favorite)
			b.star:SetTexCoord(unpack(CO.FAV_COORD))
			b.star:Hide()
		else
			b.icon = b:CreateTexture(nil, "ARTWORK")
			b.icon:SetSize(32, 32)
			b.icon:SetPoint("LEFT", b, "LEFT", 2, 0)
		end
		b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", CO and 10 or 8, CO and -4 or -2)
		-- What it is limited to, left of the padlock.
		b.marks = J.CreateMarks(b, 16)
		b.marks:SetPoint("RIGHT", b, "RIGHT", CO and -32 or -20, 0)
		b.name:SetPoint("RIGHT", b.marks, "LEFT", -2, 0)
		b.name:SetJustifyH("LEFT")
		b.name:SetHeight(14) -- one line, ending in dots when it does not fit
		b.sub = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.sub:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -2)
		b.sub:SetPoint("RIGHT", b.marks, "LEFT", -2, 0)
		b.sub:SetJustifyH("LEFT")
		b.sub:SetHeight(12)
		b.lock = J.CreateLock(b, 16)
		b.lock:SetPoint("RIGHT", b, "RIGHT", CO and -14 or -2, 0)
		if not CO then
			b.selectedBg = J.CreateSelected(b)
			J.CreateHighlight(b)
		end
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		b:SetScript("OnClick", function (self, button)
			local e = self.entry
			if not e then return end
			-- Tofu: a right-click summons it.
			if button == "RightButton" then
				J.SummonCompanion(kind, e)
				return
			end
			if IsModifiedClick("CHATLINK") then
				local link = GetSpellLink and GetSpellLink(e.id)
				if link and not ChatEdit_InsertLink(link) then ChatFrame_OpenChat(link) end
				return
			end
			select(e)
		end)
		b:RegisterForDrag("LeftButton")
		b:SetScript("OnDragStart", function (self) pickup(self.entry) end)
		b:SetScript("OnEnter", function (self)
			local e = self.entry
			if not e then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetHyperlink("spell:" .. e.id)
			if J.LeaveNote(e.ends) then
				local c = J.PROGRESSION_COLOR
				GameTooltip:AddLine(J.LeaveNote(e.ends), c[1], c[2], c[3], true)
			end
			if e.here then GameTooltip:AddLine("Right-click to summon it.", 0.6, 0.8, 1) end
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
	end

	-- Tofu: under a row's name, what it is listed under by source.
	local function summary(e)
		if band(e.flags, J.ENTRY.UNOBTAINABLE) ~= 0 then return "|cff9d9d9dUnobtainable|r" end
		local tag, home = J.LeaveTag(e.ends, e.mine), J.HomeText(state.catalog, e)
		return tag and (tag .. (home and home ~= "" and ("  " .. home) or "")) or home
	end

	local function drawRow(b, e)
		b.entry = e
		b.icon:SetTexture(J.EntryIcon(kind, e))
		b.icon:SetDesaturated(not e.mine)
		if CO then b.icon:SetAlpha(e.mine and 1 or 0.35) end
		-- A pet's own name (mod-companion-auras); the row's tooltip still names the pet.
		b.name:SetText((kind == "pets" and J.CompanionCustomName(e)) or J.EntryName(kind, e) or ("item " .. e.id))
		if e.mine then
			local r, g, bl = J.QualityColor(e.quality)
			b.name:SetTextColor(r, g, bl)
		else
			b.name:SetTextColor(0.6, 0.6, 0.6)
		end
		local locked = J.EntryLocked(e)
		b.sub:SetText(locked and J.StageTag(e.reqState) or summary(e))
		setShown(b.lock, locked)
		setShown(b.selectedBg, state.selected == e)
		if b.star then setShown(b.star, isFavorite(e)) end
		b.marks:SetEntry(e)
		b:Show()
	end

	local list
	local function renderList()
		local rowCount, offset = list.Begin()
		for i = 1, rowCount do
			local b = list.rows[i]
			local e = state.entries[offset + i]
			b.entry = e
			if e then drawRow(b, e) else b:Hide() end
		end
		list.Update(#state.entries, #state.entries == 0 and state.none or nil)
	end
	list = J.CreateList(listInset, rowHeight, makeRow, renderList)

	-- Tofu: Best Mounts (Chris, 2026-12-28), in place of the categories and the list: two cards that open and close, sections in them that do too, and the list's own rows (CollectionRides.lua)

	local bestButton, bestPane, bestList
	local closed = {} -- what the player closed, until logout, by a card's or a section's key
	local function renderBest()
		local rowCount, offset = bestList.Begin()
		for i = 1, rowCount do
			local b, r = bestList.rows[i], state.best[offset + i]
			b.entry = nil
			if not r then
				b:Hide()
			elseif r.entry then
				b.fold:Hide()
				drawRow(b, r.entry)
			else
				local f = b.fold
				f.key = r.key
				f:SetPoint("TOPLEFT", b, "TOPLEFT", r.card and 0 or 12, -1)
				if r.card then f.bg:SetTexture(0.27, 0.19, 0.07, 1) else f.bg:SetTexture(0.13, 0.11, 0.08, 1) end
				J.SetCaret(f.caret, not closed[r.key])
				f.icon:SetTexture(r.icon)
				setShown(f.icon, r.icon ~= nil)
				f.label:SetPoint("LEFT", f, "LEFT", r.icon and 52 or 26, 0)
				f.label:SetFontObject(r.card and GameFontNormalLarge or GameFontNormal)
				f.label:SetText(r.name)
				f.value:SetText(r.value or "")
				for _, part in ipairs({ b.lock, b.selectedBg, b.marks, b.star }) do part:Hide() end
				b.name:SetText("")
				b.sub:SetText("")
				f:Show()
				b:Show()
			end
		end
		bestList.Update(#state.best)
	end
	if kind == "mounts" then
		bestButton = J.CreateButton(side, "Best Mounts", RAIL_WIDTH, 24)
		bestButton:SetPoint("TOPLEFT", side, "TOPLEFT", 0, 0)
		bestButton:SetScript("OnClick", function ()
			state.showBest = not state.showBest
			bestList.Top()
			render()
		end)
		J.SetTooltip(bestButton, function (tip)
			tip:SetText("Best Mounts", 1, 0.82, 0)
			tip:AddLine("The fastest mounts on the ground, in the air, and in the water, the ones with a special ability, and the ones any character can learn without riding skill. A mount can be in several places. On your character, the best it has; on the other views, the best there are. The Filter counts here too.", 1, 1, 1, true)
			tip:AddLine(state.showBest and "Click for the categories and the list." or "Click to show them.", 0.6, 0.8, 1)
		end)
		bestPane = J.CreateInset(body)
		bestPane:SetPoint("TOPLEFT", side, "TOPLEFT", 0, -30 - top)
		bestPane:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", 0, 0)
		bestPane:Hide()
		bestList = J.CreateList(bestPane, rowHeight, function (b)
			makeRow(b)
			local f = CreateFrame("Button", nil, b)
			f:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 1)
			f.bg = f:CreateTexture(nil, "BACKGROUND")
			f.bg:SetAllPoints(f)
			J.CreateHighlight(f)
			f.caret = f:CreateTexture(nil, "ARTWORK")
			f.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
			f.caret:SetPoint("LEFT", f, "LEFT", 8, 0)
			f.icon = f:CreateTexture(nil, "ARTWORK")
			f.icon:SetSize(20, 20)
			f.icon:SetPoint("LEFT", f, "LEFT", 26, 0)
			f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			f.value = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			f.value:SetPoint("RIGHT", f, "RIGHT", -10, 0)
			f.value:SetJustifyH("RIGHT")
			f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
			f.label:SetPoint("RIGHT", f.value, "LEFT", -6, 0)
			f.label:SetJustifyH("LEFT")
			f.label:SetHeight(16)
			f:SetScript("OnClick", function (self)
				closed[self.key] = not closed[self.key] or nil
				render()
			end)
			b.fold = f
		end, renderBest)
	end

	-- The page's rows, and its mounts in the order listed.
	local function bestRows(entries)
		local view = J.ViewFor(kind)
		local spec = { riding = view == "C" and J.RidingSkill() or nil, abilities = state.catalog.abilities }
		if view == "C" then
			for _, e in ipairs(state.catalog.list) do spec.fast = spec.fast or J.AlwaysFastest(e) and J.Owned(kind, e) end
			-- This character's best, unless the Filter hides what it has.
			if J.FilterShown(kind, "collected") then
				local own = {}
				for _, e in ipairs(entries) do if e.mine then table.insert(own, e) end end
				entries = own
			end
		end
		local rows, mounts = {}, {}
		for _, card in ipairs(J.BestMounts(entries, spec)) do
			table.insert(rows, { card = true, key = card.key, name = card.name })
			for _, s in ipairs(card.sections) do
				local count = #s.list == 0 and (view == "C" and "None yet" or "None") or view == "C" and tostring(#s.list) or J.Count(s.have, s.total)
				if not closed[card.key] then
					table.insert(rows, { key = card.key .. "-" .. s.key, name = s.name, icon = s.icon, value = (s.speed and "|cffffd200+" .. s.speed .. "%|r   " or "") .. count })
				end
				for _, e in ipairs(s.list) do
					table.insert(mounts, e)
					if not closed[card.key] and not closed[card.key .. "-" .. s.key] then table.insert(rows, { entry = e }) end
				end
			end
		end
		return rows, mounts
	end

	-- right: the selected one

	local right = J.CreateInset(body)
	right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
	right:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)

	local bigIcon = right:CreateTexture(nil, "ARTWORK")
	bigIcon:SetSize(40, 40)
	local title = right:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetJustifyH("LEFT")
	local star
	if CO then
		-- DragonUI's pane: the red and gold backdrop behind all of it, the icon in its gold ornament
		-- (where DragonUI pins it: 6px in, the icon hung off the ornament's opening) and the star.
		local backdrop = right:CreateTexture(nil, "BACKGROUND", nil, -4)
		backdrop:SetPoint("TOPLEFT", right, "TOPLEFT", 4, -4)
		backdrop:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -4, 4)
		backdrop:SetTexture(CO.TEX.modelBg)
		backdrop:SetTexCoord(unpack(CO.MODEL_BG_COORD))
		bigIcon:SetPoint("TOPLEFT", right, "TOPLEFT", 24, -21)
		bigIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		local layout = _G.DragonUI.LayoutGoldIconFrame
		if layout and _G.DragonUI.GOLD_ICON_FRAME then
			layout(right:CreateTexture(nil, "OVERLAY"), bigIcon, DUI_INFO_ICON)
		end
		title:SetPoint("LEFT", bigIcon, "RIGHT", 14, 8)
		if favKind then
			star = CreateFrame("Button", nil, right)
			star:SetSize(24, 24)
			star:SetPoint("TOPRIGHT", right, "TOPRIGHT", -14, -14)
			star.tex = star:CreateTexture(nil, "ARTWORK")
			star.tex:SetAllPoints(star)
			star.tex:SetTexture(CO.TEX.favorite)
			star.tex:SetTexCoord(unpack(CO.FAV_COORD))
			local glow = star:CreateTexture(nil, "HIGHLIGHT")
			glow:SetAllPoints(star)
			glow:SetTexture(CO.TEX.favorite)
			glow:SetTexCoord(unpack(CO.FAV_COORD))
			glow:SetBlendMode("ADD")
			glow:SetAlpha(0.4)
			J.SetTooltip(star, function (tip)
				tip:SetText("Favorite", 1, 0.82, 0)
				tip:AddLine("Keeps it at the top of the list, here and in DragonUI's window.", 1, 1, 1, true)
			end, "ANCHOR_LEFT")
			title:SetPoint("RIGHT", star, "LEFT", -8, 0)
			star:SetScript("OnClick", function ()
				local id = state.selected and favoriteId(state.selected)
				if not id then return end
				CO.ToggleFavorite(favKind, id)
				PlaySound("igMainMenuOptionCheckBoxOn")
				render()
			end)
		else
			title:SetPoint("RIGHT", right, "RIGHT", -12, 0)
		end
	else
		bigIcon:SetPoint("TOPLEFT", right, "TOPLEFT", 12, -12)
		title:SetPoint("TOPLEFT", bigIcon, "TOPRIGHT", 10, -2)
		title:SetPoint("RIGHT", right, "RIGHT", -12, 0)
	end
	-- The big icon drags onto an action bar too, as the list's rows do.
	local iconDrag = CreateFrame("Button", nil, right)
	iconDrag:SetAllPoints(bigIcon)
	iconDrag:RegisterForDrag("LeftButton")
	iconDrag:SetScript("OnDragStart", function () pickup(state.selected) end)
	J.SetTooltip(iconDrag, function (tip)
		local e = state.selected
		if not e then return end
		tip:SetHyperlink("spell:" .. e.id)
		if e.here then tip:AddLine("Drag to place it on an action bar.", 0.6, 0.8, 1, true) end
	end, "ANCHOR_RIGHT")
	local subtitle = right:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
	subtitle:SetPoint("RIGHT", right, "RIGHT", -12, 0)
	subtitle:SetJustifyH("LEFT")

	-- Pets (mod-companion-auras): the aura it gives while it's out, one line under the subtitle.
	-- Hover for the spell's tooltip.
	local auraLine
	if kind == "pets" then
		auraLine = CreateFrame("Button", nil, right)
		auraLine:SetHeight(16)
		auraLine:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 0, -4)
		auraLine:SetPoint("RIGHT", right, "RIGHT", -12, 0)
		auraLine.icon = auraLine:CreateTexture(nil, "ARTWORK")
		auraLine.icon:SetSize(14, 14)
		auraLine.icon:SetPoint("LEFT", auraLine, "LEFT", 0, 0)
		auraLine.text = auraLine:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		auraLine.text:SetPoint("LEFT", auraLine.icon, "RIGHT", 4, 0)
		auraLine.text:SetPoint("RIGHT", auraLine, "RIGHT", 0, 0)
		auraLine.text:SetJustifyH("LEFT")
		auraLine:SetScript("OnEnter", function (self)
			if not self.spell then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetHyperlink("spell:" .. self.spell)
			GameTooltip:AddLine("While this companion is out." .. (self.rare and " A rare companion's is a little stronger." or ""),
				0.6, 0.8, 1, true)
			GameTooltip:Show()
		end)
		auraLine:SetScript("OnLeave", function () GameTooltip:Hide() end)
		auraLine:Hide()
	end

	-- The space under the heading, which the model fills.
	local stage = CreateFrame("Frame", nil, right)
	-- Below the gold ornament's flourishes with DragonUI (and below the pets' aura line).
	stage:SetPoint("TOPLEFT", right, "TOPLEFT", 8, CO and -86 or (kind == "pets" and -76 or -60))
	stage:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -8, 8)

	-- DragonUI's backdrop already runs behind the whole pane.
	local model = J.CreateModelView(right, J.Derive(J.MODEL_KINDS.item, { backdrop = not CO }))
	model:SetAllPoints(stage)

	local sourceButton = J.CreateSourceButton(right, kind)

	local action = J.CreateButton(right, kind == "mounts" and "Mount" or "Summon", 110, 24)
	action:SetPoint("BOTTOMRIGHT", stage, "BOTTOMRIGHT", -6, 6)
	-- The model takes the mouse (drag to turn) and in the client it ends up above this button,
	-- a sibling made after it: clicks on Summon turned the model instead. So the button sits a
	-- level above the model, re-pinned on every render in case the window is re-levelled.
	local auto
	local function raiseAction()
		action:SetFrameLevel(model:GetFrameLevel() + 1)
		if auto then auto:SetFrameLevel(model:GetFrameLevel() + 1) end
	end
	raiseAction()
	action:SetScript("OnClick", function ()
		-- Tofu: always summons; one that is out makes way.
		J.SummonCompanion(kind, state.selected)
	end)

	-- One not collected yet: make it the character's goal, and the tracker (GoalTracker.lua) shows
	-- where to go for it while they play. Where Summon is for one they have.
	local goalButton = J.CreateButton(right, "Set as goal", 110, 24)
	goalButton:SetPoint("BOTTOMRIGHT", stage, "BOTTOMRIGHT", -6, 6)
	goalButton:SetScript("OnClick", function ()
		local e = state.selected
		if not e then return end
		J.SetGoal(kind, not J.GoalIs(kind, e) and e or nil)
	end)
	J.SetTooltip(goalButton, function (tip)
		local e = state.selected
		if e and J.GoalIs(kind, e) then
			tip:SetText("Stop tracking", 1, 1, 1)
			tip:AddLine("Takes it off your screen.", 1, 0.82, 0, true)
		else
			tip:SetText("Set as goal", 1, 1, 1)
			tip:AddLine("Shows it on your screen while you play: where to get it next, and how close you are. "
				.. "Click the tracker to come back here.", 1, 0.82, 0, true)
		end
	end, "ANCHOR_TOP")
	local function syncGoal()
		local e = state.selected
		goalButton:SetFrameLevel(model:GetFrameLevel() + 1)
		sourceButton:SetFrameLevel(model:GetFrameLevel() + 1)
		local can = e and not e.here and band(e.flags, J.ENTRY.UNOBTAINABLE) == 0 and J.Usable(e)
		setShown(goalButton, can)
		if can then goalButton:SetText(J.GoalIs(kind, e) and "Stop tracking" or "Set as goal") end
		-- In the corner when neither button is there.
		sourceButton:ClearAllPoints()
		if can or action:IsShown() then sourceButton:SetPoint("RIGHT", action, "LEFT", -4, 0) else sourceButton:SetPoint("BOTTOMRIGHT", stage, "BOTTOMRIGHT", -6, 6) end
	end

	-- Tofu: what is pinned stands in the sidebar's first row. DragonUI's window has its star for that.
	local pin = not CO and J.CreatePinButton(right, kind) or nil
	if pin then
		pin:SetPoint("TOPRIGHT", right, "TOPRIGHT", -10, -10)
		title:SetPoint("RIGHT", pin, "LEFT", -8, 0)
	end

	-- Pets (mod-companion-auras): name one you have, or give it its normal name back.
	local rename, resetName
	local function syncRename()
		if not rename then return end
		local e = state.selected
		local can = e and e.here and J.CompanionAura(e) ~= nil
		rename:SetFrameLevel(model:GetFrameLevel() + 1)
		resetName:SetFrameLevel(model:GetFrameLevel() + 1)
		setShown(rename, can)
		setShown(resetName, can and J.CompanionCustomName(e) ~= nil)
	end
	if kind == "pets" then
		rename = J.CreateButton(right, "Rename", 80, 22)
		-- Top left of the model: the bottom holds the turn and zoom buttons, Source, and Summon.
		rename:SetPoint("TOPLEFT", stage, "TOPLEFT", 6, -6)
		rename:SetScript("OnClick", function ()
			local e = state.selected
			if e then StaticPopup_Show("JOURNAL_RENAME_COMPANION", J.EntryName(kind, e) or "", nil, e) end
		end)
		J.SetTooltip(rename, function (tip)
			tip:SetText("Rename", 1, 1, 1)
			tip:AddLine("Give this companion its own name: one word, letters only, up to 12. "
				.. "Everyone nearby sees it. (.petname does the same for the one you have out.)", 1, 0.82, 0, true)
		end, "ANCHOR_TOP")
		resetName = J.CreateButton(right, "Reset name", 90, 22)
		resetName:SetPoint("LEFT", rename, "RIGHT", 4, 0)
		resetName:SetScript("OnClick", function ()
			if state.selected then J.RenameCompanion(state.selected, nil) end
		end)
		J.SetTooltip(resetName, function (tip)
			tip:SetText("Reset name", 1, 1, 1)
			tip:AddLine("Gives it its normal name back.", 1, 0.82, 0, true)
		end, "ANCHOR_TOP")
		rename:Hide()
		resetName:Hide()
	end

	-- Pets: pick the one that comes out on its own, top right of the model.
	if kind == "pets" then
		auto = J.CreateCheck(right, "Auto-summon")
		auto:SetPoint("TOPRIGHT", stage, "TOPRIGHT", -(auto.label:GetStringWidth() + 12), -4)
		auto:SetScript("OnClick", function (self)
			local e = state.selected
			if not e then return end
			sendAutoSummon("S:" .. (self:GetChecked() and e.id or 0))
		end)
		J.SetTooltip(auto, function (tip)
			tip:SetText("Auto-summon", 1, 1, 1)
			tip:AddLine("Comes out on its own whenever you have no pet: after logging in, zoning, dying, or a flight. "
				.. "Dismiss it and it stays away until you summon a pet again.", 1, 0.82, 0, true)
		end, "ANCHOR_TOP")
		raiseAction()
	end

	-- Tofu (C1): the names of the view's characters that have an entry, asked once; nil until they are here, and then the page is drawn again.
	local held = {}
	J.On("COLLECTION_OWNED", function (k) if k == kind then held = {} end end)
	local function holders(e)
		local view = J.ViewFor(kind)
		local key = view .. e.id
		if held[key] == nil then
			held[key] = false
			J.Account.Who("S", e.id, function (list)
				local names = {}
				for i, w in ipairs(list or {}) do if i <= 3 and w.name then table.insert(names, w.name) end end
				if #names == 0 then return end
				held[key] = table.concat(names, ", ") .. (#list > 3 and (", and " .. (#list - 3) .. " more") or "")
				if state.selected == e and panel:IsVisible() then render() end
			end, view)
		end
		return held[key] or nil
	end

	local function renderDetail()
		local e = state.selected
		setShown(right, e ~= nil)
		if not e then return end
		local name = J.EntryName(kind, e) or ("item " .. e.id)
		local custom = kind == "pets" and J.CompanionCustomName(e)
		bigIcon:SetTexture(J.EntryIcon(kind, e))
		title:SetText(custom or name)
		local r, g, b = J.QualityColor(e.quality)
		title:SetTextColor(r, g, b)
		local bits = {}
		if custom then table.insert(bits, name) end
		if kind == "mounts" then
			for _, f in ipairs(J.MOUNT_FUNCTIONS) do if f.key == J.MountFunction(e) then table.insert(bits, f.name .. " mount") end end
		end
		if band(e.flags, J.ENTRY.ALLIANCE) ~= 0 then table.insert(bits, J.FactionText("A", "Alliance only")) end
		if band(e.flags, J.ENTRY.HORDE) ~= 0 then table.insert(bits, J.FactionText("H", "Horde only")) end
		if band(e.flags, J.ENTRY.CLASS) ~= 0 and e.classMask ~= 0 then
			local names = {}
			for id = 1, 11 do
				if band(e.classMask, 2 ^ (id - 1)) ~= 0 and J.ClassName(id) then table.insert(names, J.ClassName(id)) end
			end
			if #names > 0 then table.insert(bits, table.concat(names, ", ") .. " only") end
		end
		-- Tofu (C1): by whom, when it isn't this character.
		local who = e.mine and not e.here and holders(e)
		table.insert(bits, e.mine and ("|cff66ff66Collected|r" .. (who and (" (" .. who .. ")") or "")) or "|cff9d9d9dNot collected|r")
		if kind == "pets" and J.autoSummon == e.id then table.insert(bits, "|cff66ccffAuto-summoned|r") end
		if J.EntryLocked(e) then table.insert(bits, J.StageTag(e.reqState)) end
		if J.LeaveTag(e.ends, e.mine) then table.insert(bits, J.LeaveTag(e.ends, e.mine)) end
		subtitle:SetText(table.concat(bits, " - "))
		if auraLine then
			local spell, rare = J.CompanionAura(e)
			local spellName, spellIcon
			if spell then spellName, _, spellIcon = GetSpellInfo(spell) end
			if spellName then
				local desc = J.SpellDescription(spell)
				auraLine.spell, auraLine.rare = spell, rare
				auraLine.icon:SetTexture(spellIcon)
				auraLine.text:SetText("|cffffd200" .. spellName .. "|r" .. (rare and " |cff0070ddRare|r" or "")
					.. (desc and ("  " .. desc) or ""))
				auraLine:Show()
			else
				auraLine.spell = nil
				auraLine:Hide()
			end
		end

		-- One you haven't collected still shows, dimmed and with a padlock.
		J.ShowCreature(model, e.creature, not e.mine)
		local c = J.Companion(kind, e)
		raiseAction()
		setShown(action, c ~= nil)
		if auto then
			setShown(auto, c ~= nil and J.autoSummon ~= nil)
			auto:SetChecked(J.autoSummon == e.id)
		end
		if star then
			setShown(star, c ~= nil and c.creature ~= nil)
			local fav = isFavorite(e)
			star.tex:SetDesaturated(not fav)
			star.tex:SetAlpha(fav and 1 or 0.75)
		end
		syncGoal()
		syncRename()
		sourceButton:SetEntry(e)
		if pin then pin:SetEntry(e.id) end
	end

	render = function ()
		local problem, sub = J.ServerStatus()
		if not problem and not J.Has(J.HELLO_COLLECTIONS) then
			problem, sub = "This realm doesn't list " .. info.name:lower() .. " yet",
				"The realm's journal module has its collections turned off (Journal.Collections.Enable)."
		end
		if problem then shell.Say(problem, sub) return end
		if not state.catalog then shell.Say("Loading " .. info.name:lower() .. "...") return end
		shell.Show()
		local best = kind == "mounts" and state.showBest and J.HasRides() or false
		if bestButton then
			setShown(bestButton, J.HasRides())
			if best then bestButton:LockHighlight() else bestButton:UnlockHighlight() end
			for _, part in ipairs({ organize, rail, left }) do setShown(part, not best) end
			setShown(bestPane, best)
		end
		-- Tofu: a search looks through every category, and one with nothing in the view gives way to the first that has something.
		local order, searching = J.CollectionOrder(kind), (search:GetText() or "") ~= ""
		local tree, byId, all = J.CollectionTree(kind, order, state.catalog)
		local category = all
		if not searching then
			category = byId[choice[order] or 0]
			if not category then
				category = J.FirstCategory(tree) or all
				choice[order], state.revealCategory = category.id, true
			end
		end
		rail:Set(tree, not searching and category.id or nil, state.revealCategory)
		state.revealCategory = nil
		local have, total
		state.entries, have, total = J.FilteredEntries(kind, state.catalog, search:GetText(), not best and category.id or nil)
		if best then state.best, state.entries = bestRows(state.entries) end
		if favKind and not best and not J.CollectionDated(kind) then
			-- Favourites first, the rest in the order they came: DragonUI's window sorts the same way.
			-- Not when sorting by when they were had, which is asked for to see that order.
			local favs, rest = {}, {}
			for _, e in ipairs(state.entries) do table.insert(isFavorite(e) and favs or rest, e) end
			for _, e in ipairs(rest) do table.insert(favs, e) end
			state.entries = favs
		end
		head.Set("Collected", category.done, category.total)
		J.ReportCollection(kind, have, total)
		if not state.selected and JournalCharDB.collectionSelected then
			state.selected = entryById(JournalCharDB.collectionSelected[kind] or -1)
		end
		-- A selection the filters now hide gives way to the first one shown.
		local listed
		for i, e in ipairs(state.entries) do if e == state.selected then listed = i break end end
		if not listed then state.selected = state.entries[1] end
		local revealAt = state.reveal and listed
		state.reveal = nil
		state.none = total == 0 and ("No " .. info.name:lower() .. " on this realm") or "Nothing matches the filters"
		if best then renderBest() else renderList() end
		-- Opened on one entry: scroll the list to it when it's out of view. Through the scroll bar,
		-- after renderList has set its range, so the bar and the rows agree.
		if revealAt and not best then list.Reveal(revealAt, #state.entries) end
		renderDetail()
	end

	local function load()
		if J.ServerStatus() or not J.Has(J.HELLO_COLLECTIONS) then render() return end
		J.Fire("COMPANIONS")
		J.RefreshOwners(kind)
		if kind == "pets" and J.autoSummon == nil then sendAutoSummon("G") end
		if kind == "pets" and not J.HasCompanionAuras() then J.SyncCompanions() end
		if state.catalog then render() return end
		render()
		J.LoadCatalog(kind, function (catalog)
			if not catalog then
				shell.Say("The " .. info.name:lower() .. " couldn't be loaded", "Try again in a moment with /journal refresh.")
				return
			end
			state.catalog = catalog
			render()
		end)
	end

	-- Tofu: lists a category; a pick also ends the search.
	pickCategory = function (id)
		choice[J.CollectionOrder(kind)] = id
		search:Clear()
		list.Top()
		render()
	end

	-- Tofu: goes to a category that lists the entry, unless the one shown does.
	local function showCategoryOf(e)
		local order = J.CollectionOrder(kind)
		if not e or J.InCategory(kind, choice[order], e) then return end
		choice[order] = J.CategoryHome(kind, order, e)
		state.revealCategory = true
	end

	search.onText = function ()
		list.Top()
		if bestList then bestList.Top() end
		render()
	end

	local function shown() return panel:IsVisible() end
	local function relist()
		if not shown() then return end
		list.Top()
		if bestList then bestList.Top() end
		render()
	end
	J.On("COLLECTION_SORT", function (k) if k == kind then relist() end end)
	J.On("FILTER_CHANGED", function (scope) if scope == kind then relist() end end)
	J.On("MASTER_VIEW", relist)
	J.On("COLLECTION_OWNED", function (k) if k == kind and shown() then render() end end)
	J.On("COLLECTION_PINS", function (k) if k == kind and shown() then render() end end)
	J.On("ITEM_INFO", function () if shown() then render() end end)
	J.On("SECTION_SERVER", function () if shown() then load() end end)
	J.On("CACHE_RESET", function ()
		state.catalog, state.selected = nil, nil
		sourceButton:SetEntry(nil)
		if shown() then load() end
	end)
	J.On("LOCKOUTS_CHANGED", function () if shown() then render() end end)
	if kind == "pets" then
		J.On("AUTO_SUMMON", function () if shown() then render() end end)
		J.On("COMPANION_AURAS", function () if shown() then render() end end)
	end
	J.On("GOAL_CHANGED", function () if shown() then syncGoal() end end)
	-- The goal tracker and LearnedAlert's New Mount toast open the tab on one entry: show it,
	-- whatever the search box held, scrolled into view.
	J.On("COLLECTION_SELECT", function (k, id)
		if k ~= kind then return end
		JournalCharDB.collectionSelected = JournalCharDB.collectionSelected or {}
		JournalCharDB.collectionSelected[kind] = id
		state.selected = entryById(id)
		state.reveal, state.showBest = true, nil
		showCategoryOf(state.selected)
		search:Clear()
		-- A view or a filter that would hide it gives way. Owned read from the client's list now: the toast can beat the COMPANIONS refresh.
		local e, view = state.selected, J.ViewFor(kind)
		local mine = J.CompanionNow(kind, { id = id }) ~= nil
		if e and not J.InView(e, view) and not (mine and view == "C") then J.SetMasterView("E") end
		J.SetFilterShown(kind, mine and "collected" or "missing", true)
		if e and not mine and band(e.flags, J.ENTRY.UNOBTAINABLE) ~= 0 then J.SetFilterShown(kind, "unobtainable", true) end
		for _, c in ipairs(J.FilterOf(kind)) do
			if (c.any or c.key == "locked" or c.section == "Type") and not J.FilterShown(kind, c.key) then J.SetFilterShown(kind, c.key, true) end
		end
		-- The redraws those caused may have picked another one.
		state.selected, state.reveal = e, true
		if shown() then render() end
	end)

	-- Tofu: the Back button.
	J.RegisterPlace(kind, {
		get = function () return state.selected and { id = state.selected.id, name = J.EntryName(kind, state.selected), best = state.showBest } or nil end,
		set = function (p)
			local e = entryById(p.id)
			if not e or e == state.selected and p.best == state.showBest then return end
			state.reveal, state.showBest = true, p.best
			showCategoryOf(e)
			select(e)
		end,
	})

	return load
end

-- For other addons (LearnedAlert's New Mount and New Pet toasts): opens the tab on one entry, by
-- spell (mounts, pets) or item (toys). kind: "mounts", "pets", "toys", or the client's "MOUNT" /
-- "CRITTER". False when the realm has no collections to show, so the caller can open its own.
local KIND_ALIASES = { MOUNT = "mounts", CRITTER = "pets" }
function Journal.ShowCollection(kind, id)
	kind = KIND_ALIASES[kind] or kind
	if not J.KINDS[kind] or J.ServerStatus() or not J.Has(J.HELLO_COLLECTIONS) then return false end
	J.RememberPlace(kind)
	if not Journal.OpenTab(kind) then return false end
	if id then J.Fire("COLLECTION_SELECT", kind, id) end
	return true
end

for _, def in ipairs({
	{ key = "mounts", order = 30, icon = "Interface\\Icons\\Ability_Mount_RidingHorse" },
	{ key = "pets", order = 40, icon = "Interface\\Icons\\INV_Box_PetCarrier_01" },
	{ key = "toys", order = 50, icon = "Interface\\Icons\\INV_Misc_Toy_10" },
	-- Tofu: right after Toys.
	{ key = "consumables", order = 55, icon = "Interface\\Icons\\INV_Misc_Food_15" },
	-- Tofu (C8): after Consumables.
	{ key = "appearance", order = 57, icon = "Interface\\Icons\\INV_Shirt_GuildTabard_01" },
	-- Tofu (C15): after Wardrobe.
	{ key = "curiosities", order = 58, icon = "Interface\\Icons\\INV_Misc_Bone_ElfSkull_01" },
	{ key = "fish", order = 59, icon = "Interface\\Icons\\INV_Misc_Fish_35" },
}) do
	local load
	J.AddSection({
		key = def.key, name = J.KINDS[def.key].name, order = def.order, icon = def.icon,
		build = function (panel) load = (J.KINDS[def.key].item and J.CreateCabinet or buildTab)(def.key, panel) end,
		onShow = function () if load then load() end end,
	})
	provideProgress(def.key)
end
