-- The Mounts and Pets tabs, and what every Collections page shares: what a source row says and opens, and the Source button. Tofu: at the left a search box, the Organize button, and core's sidebar with the page's categories (CollectionTree.lua); in the middle the category's list with its count and order; at the right the selected one's model, a Summon button, and Source. The item pages (Toys, Consumables, Wardrobe, Curiosities, Treasures) are in TofuCabinet.lua. Data from CollectionData.lua.

-- Tofu: what a Horde character's preview shows for a flight form (Tauren): the spell, and a creature with that look. The catalog holds the Alliance one.
local HORDE_FORMS = { [33943] = 900202, [40120] = 23134 }
local J = Journal
local setShown = J.SetShown
local band = bit.band

local RAIL_WIDTH = J.RAIL_WIDE
local LIST_WIDTH = 256
local ROW_HEIGHT = 40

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
-- is in, for the coin shop and Black Market rows. bare: without the chance, which stands elsewhere.
local describe
function describe(s, live, bare)
	local title, detail, icon = "", nil, SOURCE_ICONS[s.kind]
	local PER = { D = "kills", G = "opened", P = "pockets", F = "catches", I = "" }
	local chance = not bare and chanceOf(s, s.school and "catches" or PER[s.kind]) or nil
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
		title = (s.how == 1 and "Made with: " or s.how == 2 and "From: " or "Contained in: ") .. (name or s.boxName or ("item " .. s.item))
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
		if (s.others or 0) > 0 then
			local levels = s.low == s.high and "level " .. s.low or "levels " .. s.low .. " to " .. s.high
			detail = J.Number(s.others) .. (s.alone and "" or " other") .. " creature" .. (s.others == 1 and "" or "s") .. ", mostly " .. levels .. ", each under 2%"
		end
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

-- Tofu: what a click on a source of an item or an entry (letter and id as the server knows it) does: the hover's last line and the function, or nil when it does nothing (the auction house, a world drop, a place no map has).
local function clickOf(s, letter, id)
	if s.kind ~= "I" then return J.SourceClick(s, letter, id, s.name and s.name ~= "" and s.name or "it", true) end
	-- A container opens its own page, else the likeliest place it comes from.
	local link = J.CollectionLink(s.item)
	if link then return link.tip, link.open end
	if not s.from then return end
	local tip = clickOf(s.from, "I", s.item)
	if not tip and s.from.placed then tip = "Click to see " .. (J.NonEmpty(s.from.name) or "it") .. " on Exploration." end
	return tip, tip and function ()
		J.LoadSourcesNear("I", s.item, function (near)
			local best, _, open = J.LikeliestSource(near or {}, "I", s.item)
			if best then open() else J.Print("no map has a place for " .. (J.NonEmpty(s.from.name) or "that") .. ".") end
		end)
	end
end

-- Where a click goes: the source most likely to give it that a click can show, the hover's line for it, and what opens it. One that always gives it (a vendor, a quest, an achievement) comes before a drop, a drop by its chance, and one the realm hasn't opened yet last; of two alike the nearer.
function J.LikeliestSource(list, letter, id)
	local best, bestScore, does, open
	for _, s in ipairs(list) do
		local line, click = clickOf(s, letter, id)
		if line then
			local chance = s.ppm and s.ppm / 10000 or s.chance and s.chance > 0 and s.chance / 100 or 100
			local score = chance - (s.untilState and (J.state or 18) >= s.untilState and 1000 or 0) - (J.StageLocked(s.reqState) and 1000 or 0) - (s.hostile and 500 or 0)
			if not best or score > bestScore or score == bestScore and s.kind == best.kind and J.SourceDistance(s) < J.SourceDistance(best) then best, bestScore, does, open = s, score, line, click end
		end
	end
	return best, does, open
end

-- Tofu: the Source button of a Collections page: the hover has a heading for each kind of source with the nearest or likeliest of it named and the rest counted (CoreSources.lua), and a click goes to the likeliest one. b:SetEntry(entry) asks for its sources, once an entry. kind "item": for items that are no entries, { id = item, title = what the hover says at its top, none = what it says without a source }.
function J.CreateSourceButton(parent, kind)
	local b = J.CreateButton(parent, "Source", 80, 24)
	local of = {} -- { entry =, list =, near =, live = }, list and near (every source, and where each stands) nil until the answer is in and false when there was none
	local letter = kind == "item" and "I" or J.KINDS[kind].letter
	local function likeliest()
		-- Where a box comes from is asked for the first list alone.
		for _, s in ipairs(of.near or {}) do
			for _, t in ipairs(s.kind == "I" and not s.from and of.list or {}) do if t.index == s.index then s.from = t.from end end
		end
		return J.LikeliestSource(of.near or of.list or {}, letter, of.entry.id)
	end
	local function go()
		local _, _, open = likeliest()
		if open then open() end
	end
	-- A click before the places are known waits for them.
	b:SetScript("OnClick", function () if of.entry and of.list ~= false then if of.near == nil then of.clicked = true else go() end end end)
	J.SetTooltip(b, function (tip)
		tip:SetText(of.entry and of.entry.title or "Where to get it", 1, 1, 1)
		local list = of.list
		if not list or #list == 0 then
			tip:AddLine(list and (of.entry.none or "Nothing on this realm gives it.") or list == nil and "Loading..." or "Couldn't ask the server.", 0.6, 0.6, 0.6, true)
			return
		end
		for _, g in ipairs(J.GroupSources(of.near or list, letter, of.entry.id, of.live)) do
			local first = g.rows[1]
			local function named(icon, text) return (icon and "|T" .. icon .. ":16:16:0:0|t " or "") .. text end
			if g.loose then
				tip:AddLine(named(g.icon, g.name), 1, 0.82, 0, true)
				if g.detail and g.detail ~= "" then tip:AddLine(g.detail, 1, 1, 1, true) end
			elseif first then
				tip:AddLine(named(g.icon, g.name), 1, 0.82, 0, true)
				tip:AddLine(first.text .. (first.side and " - " .. first.side or ""), 1, 1, 1, true)
				if first.detail then tip:AddLine(first.detail, 0.75, 0.75, 0.75, true) end
				local rest = #g.rows - 1
				if rest > 0 then tip:AddLine("and " .. J.Number(rest) .. " more", 0.6, 0.6, 0.6) end
			end
		end
		local _, does = likeliest()
		if does and of.near ~= nil then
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
			-- Every one of them, and where they stand.
			local function located(near)
				mine.near = near and #near > 0 and near or mine.near or false
				answered()
				if not mine.clicked then return end
				mine.clicked = nil
				if of == mine and b:IsVisible() then go() end
			end
			if e.extra then located() else J.LoadSourcesNear(letter, e.id, located) end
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

-- Tofu: the Favorite button of a page where anything can be one (Critters, the Pet page): keeps the one shown in the sidebar's row Favorites, for the whole account. b:SetEntry(id).
function J.CreatePinButton(parent, kind)
	local b = J.CreateButton(parent, "Favorite", 86, 24)
	b:SetScript("OnClick", function (self) if self.id then J.TogglePin(kind, self.id) end end)
	J.SetTooltip(b, function (tip)
		local pinned = b.id and J.IsPinned(kind, b.id)
		tip:SetText(pinned and "Unfavorite" or "Favorite", 1, 1, 1)
		tip:AddLine(pinned and "Takes it out of Favorites." or "Keeps it in Favorites, the first category of this page, for all your characters.", 1, 0.82, 0, true)
	end, "ANCHOR_TOP")
	function b:SetEntry(id)
		self.id = id
		self:SetText(J.IsPinned(kind, id) and "Unfavorite" or "Favorite")
	end
	return b
end

-- Pages that had favorites once (Chris, 2026-12-31): what was kept there goes.
local UNPINNED = { "toys", "consumables", "appearance", "curiosities", "fish", "stable", "gear" }
J.On("LOGIN", function () for _, kind in ipairs(UNPINNED) do if JournalDB.pins then JournalDB.pins[kind] = nil end end end)

-- Tofu: the Favorite button of a mount or pet (Chris, 2026-12-31): the same record, but only for what one of the account's characters has learned, and gray with the reason for the rest. A tooltip can't hold a link, so a right-click opens the page it names; onPage leaves that out on the page itself. b:SetEntry(kind, entry).
function J.CreateFavoriteButton(parent, onPage)
	local b = J.CreateButton(parent, "Favorite", 86, 24)
	if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:SetScript("OnClick", function (self, button)
		if button == "RightButton" and not onPage then
			J.OpenSection("companions")
		elseif self.fav and button ~= "RightButton" then
			J.TogglePin(self.kind, self.fav.id)
			if GameTooltip:IsOwned(self) then self:GetScript("OnEnter")(self) end
		end
	end)
	J.SetTooltip(b, function (tip)
		local e = b.fav
		if not e then return end
		local noun = J.KINDS[b.kind].noun
		if J.IsPinned(b.kind, e.id) then
			tip:SetText("Unfavorite", 1, 1, 1)
			tip:AddLine("Takes it out of Favorites, here and on " .. (onPage and "Collections, " .. J.KINDS[b.kind].name or "Character, Mounts & Companions") .. ", for all your characters.", 1, 0.82, 0, true)
		else
			tip:SetText("Favorite", 1, 1, 1)
			if not J.CanFavorite(b.kind, e) then
				tip:AddLine("Collect this " .. noun .. " first. Only one you have learned can be a favorite.", 1, 0.3, 0.3, true)
				return
			end
			tip:AddLine("Keeps it in Favorites, " .. (onPage and "here and on Collections, " .. J.KINDS[b.kind].name or "the first category of this page") .. ", for all your characters.", 1, 0.82, 0, true)
			if not onPage then tip:AddLine("It also appears on Character, Mounts & Companions, on every character that has learned it.", 1, 0.82, 0, true) end
		end
		if not onPage then tip:AddLine("Right-click to open Mounts & Companions.", 0.1, 1, 0.1, true) end
	end, "ANCHOR_TOP")
	function b:SetEntry(kind, e)
		self.kind, self.fav = kind, e
		local on = e ~= nil and J.IsPinned(kind, e.id)
		self:SetText(on and "Unfavorite" or "Favorite")
		-- One that is a favorite already can always be taken out.
		J.SetEnabled(self, on or J.CanFavorite(kind, e))
	end
	return b
end

-----------------------------------------
-- one tab

-- Tofu: the sub-tab's label. The trophy kinds are the account's: a filled slot counts for both factions, unless the item is one faction's.
function J.ReportCollection(kind, have, total)
	local info = J.KINDS[kind]
	J.ReportProgress(kind, J.ViewFor(kind), have, total, (info.have or "Collected") .. (info.trophy and " on the account: in their trophy slots" .. (kind == "consumables" and ", and used once" or kind == "curiosities" and ", or used up" or kind == "fish" and "; a key or a fishing book once one of you has had it" or "") .. ". Both factions share the slots." or " by the characters of the view shown."))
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

	local shell = J.CreatePageBody(panel)
	local body = shell.body

	-- left: search, Organize, categories (the Filter button is in the title bar), and for mounts the button of the best ones over them

	local side = J.CreateSide(body, RAIL_WIDTH)

	local render, pickCategory
	local choice = J.CollectionChoice(kind)

	local search = J.CreateSearch(side, RAIL_WIDTH - 110, {})
	search:SetPoint("TOPLEFT", side, "TOPLEFT", 8, -4)

	local organize = J.CreateOrganize(side, 96, {
		orders = function () return J.CollectionOrders(kind) end,
		current = function () return J.CollectionOrder(kind) end,
		pick = function (key)
			choice.order, state.orderBefore = key, nil
			pickCategory(choice[key])
		end,
	})
	organize:SetPoint("TOPRIGHT", side, "TOPRIGHT", 0, -3)

	local rail = J.CreateRail(side, function (id) pickCategory(id) end, { top = 30, width = RAIL_WIDTH, folders = true })

	-- middle: count, order, list

	local left = CreateFrame("Frame", nil, body)
	left:SetPoint("TOPLEFT", side, "TOPRIGHT", 6, 0)
	left:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT", 6, 0)
	left:SetWidth(LIST_WIDTH)

	-- Every page has the newest five over its list (core's J.CreateListHead), with the column heads; a click summons a mount or a pet, and shows anything else.
	local head = J.CreateListHead(left, {
		key = kind, title = info.recent or "Recent " .. info.name:lower(),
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

	local listInset = J.CreateInset(left)
	listInset:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -head.height)
	listInset:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", 0, 0)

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
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetSize(32, 32)
		b.icon:SetPoint("LEFT", b, "LEFT", 2, 0)
		b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 8, -2)
		-- What it is limited to, left of the padlock.
		b.marks = J.CreateMarks(b, 16)
		b.marks:SetPoint("RIGHT", b, "RIGHT", -20, 0)
		b.name:SetPoint("RIGHT", b.marks, "LEFT", -2, 0)
		b.name:SetJustifyH("LEFT")
		b.name:SetHeight(14) -- one line, ending in dots when it does not fit
		b.sub = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.sub:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -2)
		b.sub:SetPoint("RIGHT", b.marks, "LEFT", -2, 0)
		b.sub:SetJustifyH("LEFT")
		b.sub:SetHeight(12)
		b.lock = J.CreateLock(b, 16)
		b.lock:SetPoint("RIGHT", b, "RIGHT", -2, 0)
		b.selectedBg = J.CreateSelected(b)
		J.CreateHighlight(b)
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		b:SetScript("OnClick", function (self, button)
			local e = self.entry
			if not e then return end
			if not J.CompanionClick(kind, e, button) then J.Step(select, e) end
		end)
		b:RegisterForDrag("LeftButton")
		b:SetScript("OnDragStart", function (self) J.PickupCompanion(kind, self.entry) end)
		b:SetScript("OnEnter", function (self)
			local e = self.entry
			if not e then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetHyperlink("spell:" .. e.id)
			if J.LeaveNote(e.ends, e.partEnds) then
				local c = J.PROGRESSION_COLOR
				GameTooltip:AddLine(J.LeaveNote(e.ends, e.partEnds), c[1], c[2], c[3], true)
			end
			if e.temporary then GameTooltip:AddLine(J.TEMPORARY_NOTE, 1, 0.82, 0, true) end
			if e.shapeshift then GameTooltip:AddLine(J.SHAPESHIFT_NOTE, 1, 0.82, 0, true) end
			if J.FormSlot(e) then GameTooltip:AddLine("Drag to place it on an action bar.", 0.6, 0.8, 1) elseif e.here and not e.form then GameTooltip:AddLine("Right-click to summon it.", 0.6, 0.8, 1) end
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		J.HoverWhole(b, { b.name, b.sub })
	end

	-- Tofu: under a row's name, what it is listed under by source.
	local function summary(e)
		if band(e.flags, J.ENTRY.UNOBTAINABLE) ~= 0 then return "|cff9d9d9dUnobtainable|r" end
		local tag, home = J.LeaveTag(e.ends, e.mine, e.partEnds) or e.temporary and J.TEMPORARY_TAG or e.shapeshift and J.SHAPESHIFT_TAG, J.HomeText(state.catalog, e)
		return tag and (tag .. (home and home ~= "" and ("  " .. home) or "")) or home
	end

	local function drawRow(b, e)
		b.entry = e
		b.icon:SetTexture(J.EntryIcon(kind, e))
		b.icon:SetDesaturated(not e.mine)
		-- A pet's own name (mod-companion-auras); the row's tooltip still names the pet.
		local room = b:GetWidth() - 66 - (b.marks:SetEntry(e) or 0)
		J.FitText(b.name, (kind == "pets" and J.CompanionCustomName(e)) or J.EntryName(kind, e) or ("item " .. e.id), room, GameFontNormal, GameFontNormalSmall)
		if e.mine then
			local r, g, bl = J.QualityColor(e.quality)
			b.name:SetTextColor(r, g, bl)
		else
			b.name:SetTextColor(0.6, 0.6, 0.6)
		end
		local locked = J.EntryLocked(e)
		local _, lines = J.FitLines(b.sub, locked and J.StageTag(e.reqState) or summary(e), room, 2, 12, GameFontHighlightSmall)
		b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 8, lines > 1 and 3 or -2)
		setShown(b.lock, locked)
		setShown(b.selectedBg, state.selected == e)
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
	list = J.CreateList(listInset, ROW_HEIGHT, makeRow, renderList)

	-- Tofu: the best of what the view, the Filter, and the search let through, for the order by best (CollectionRides.lua).
	local function bestCards()
		local entries, view = J.FilteredEntries(kind, state.catalog, search:GetText()), J.ViewFor(kind)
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
		return J.BestMounts(entries, spec)
	end

	-- right: the selected one

	local right = J.CreateInset(body)
	right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
	right:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)

	local bigIcon = right:CreateTexture(nil, "ARTWORK")
	bigIcon:SetSize(40, 40)
	local title = right:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetJustifyH("LEFT")
	bigIcon:SetPoint("TOPLEFT", right, "TOPLEFT", 12, -12)
	title:SetPoint("TOPLEFT", bigIcon, "TOPRIGHT", 10, -2)
	title:SetPoint("RIGHT", right, "RIGHT", -12, 0)
	-- The big icon drags onto an action bar too, as the list's rows do.
	local iconDrag = CreateFrame("Button", nil, right)
	iconDrag:SetAllPoints(bigIcon)
	iconDrag:RegisterForDrag("LeftButton")
	iconDrag:SetScript("OnDragStart", function () J.PickupCompanion(kind, state.selected) end)
	J.SetTooltip(iconDrag, function (tip)
		local e = state.selected
		if not e then return end
		tip:SetHyperlink("spell:" .. e.id)
		if e.here and (not e.form or J.FormSlot(e)) then tip:AddLine("Drag to place it on an action bar.", 0.6, 0.8, 1, true) end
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

	-- Tofu: the faction an entry is sold or given for, as a link under the subtitle and the pets' aura line.
	local repLine = J.CreateLinkLine(right)
	repLine:SetPoint("RIGHT", right, "RIGHT", -12, 0)
	local top = kind == "pets" and -76 or -60

	-- The space under the heading, which the model fills.
	local stage = CreateFrame("Frame", nil, right)
	-- Below the pets' aura line.
	stage:SetPoint("TOPLEFT", right, "TOPLEFT", 8, top)
	stage:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -8, 8)

	local model = J.CreateModelView(right, "item")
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
	-- A form is cast, which only a secure button may do.
	if kind == "mounts" then
		action.pressed = true
		J.MakeCaster(action)
	end

	local function placeSource()
		sourceButton:SetFrameLevel(model:GetFrameLevel() + 1)
		-- In the corner when there is nothing to summon.
		sourceButton:ClearAllPoints()
		if action:IsShown() then sourceButton:SetPoint("RIGHT", action, "LEFT", -4, 0) else sourceButton:SetPoint("BOTTOMRIGHT", stage, "BOTTOMRIGHT", -6, 6) end
	end

	-- Tofu: favorites stand in the sidebar's first row.
	local pin = J.CreateFavoriteButton(right)
	pin:SetPoint("TOPRIGHT", right, "TOPRIGHT", -10, -10)
	title:SetPoint("RIGHT", pin, "LEFT", -8, 0)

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
	local holders = J.Account.Holders(kind, function (e) if e.temporary then return "U", e.item end return "S", e.id end, function (e) if state.selected == e and panel:IsVisible() then render() end end)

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
			table.insert(bits, J.MountFunctionName(e))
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
		if J.LeaveTag(e.ends, e.mine, e.partEnds) then table.insert(bits, J.LeaveTag(e.ends, e.mine, e.partEnds)) end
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
		local faction = J.HomeFaction(e)
		repLine:Set(faction and J.ReputationLink and J.ReputationLink(faction))
		local under = auraLine and auraLine:IsShown() and auraLine or subtitle
		repLine:SetPoint("TOPLEFT", under, "BOTTOMLEFT", 0, -2)
		stage:SetPoint("TOPLEFT", right, "TOPLEFT", 8, repLine.link and top - 18 or top)

		-- One you haven't collected still shows, dimmed and with a padlock.
		J.ShowCreature(model, UnitFactionGroup("player") == "Horde" and HORDE_FORMS[e.id] or e.creature, not e.mine)
		local c = J.Companion(kind, e)
		raiseAction()
		local slot = J.FormSlot(e)
		if kind == "mounts" then
			action:SetText(slot and "Shift" or "Mount")
			action.casts = slot and { type1 = "spell", spell1 = J.EntryName(kind, e) } or nil
			J.CastersChanged()
		end
		setShown(action, c ~= nil or slot ~= nil)
		if auto then
			setShown(auto, c ~= nil and J.autoSummon ~= nil)
			auto:SetChecked(J.autoSummon == e.id)
		end
		placeSource()
		syncRename()
		sourceButton:SetEntry(e)
		pin:SetEntry(kind, e)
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
		-- Tofu: a search looks through every category, and one with nothing in the view gives way to the first that has something.
		local order, searching = J.CollectionOrder(kind), (search:GetText() or "") ~= ""
		local tree, byId, all
		if order == "B" then tree, byId, all = J.BestTree(kind, state.catalog, bestCards()) else tree, byId, all = J.CollectionTree(kind, order, state.catalog) end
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
		state.entries, have, total = J.FilteredEntries(kind, state.catalog, search:GetText(), not category.list and category.id or nil)
		state.entries = category.list or state.entries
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
		renderList()
		-- Opened on one entry: scroll the list to it when it's out of view. Through the scroll bar,
		-- after renderList has set its range, so the bar and the rows agree.
		if revealAt then list.Reveal(revealAt, #state.entries) end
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
		-- By best lists only some: one it doesn't show is found by source.
		if order == "B" then
			for _, x in ipairs(state.entries) do if x == e then return end end
			choice.order, order, state.orderBefore = "S", "S", "B"
			if J.InCategory(kind, choice[order], e) then return end
		end
		choice[order] = J.CategoryHome(kind, order, e)
		state.revealCategory = true
	end

	search.onText = function ()
		list.Top()
		render()
	end

	local function shown() return panel:IsVisible() end
	local function relist()
		if not shown() then return end
		list.Top()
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
	J.On("START_OVER", function () state.selected, state.orderBefore, state.reveal, state.revealCategory = nil, nil, nil, true end)
	-- A link and LearnedAlert's New Mount toast open the tab on one entry: show it,
	-- whatever the search box held, scrolled into view.
	J.On("COLLECTION_SELECT", function (k, id)
		if k ~= kind then return end
		JournalCharDB.collectionSelected = JournalCharDB.collectionSelected or {}
		JournalCharDB.collectionSelected[kind] = id
		state.selected = entryById(id)
		state.reveal = true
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
		get = function ()
			local order = J.CollectionOrder(kind)
			return { id = state.selected and state.selected.id, order = order, category = choice[order], name = state.selected and J.EntryName(kind, state.selected) or nil }
		end,
		same = function (a, b) return a.id == b.id and (a.category == b.category or a.order ~= b.order and state.orderBefore ~= a.order and state.orderBefore ~= b.order) end,
		set = function (p)
			local e = p.id and entryById(p.id)
			if p.id and not e then return end
			search:Clear()
			-- The order is the player's choice: only one that a link changed comes back.
			local order = J.CollectionOrder(kind)
			if p.order ~= order and p.order == state.orderBefore then choice.order, state.orderBefore, order = p.order, order, p.order end
			if p.order == order then choice[order], state.revealCategory = p.category, true else showCategoryOf(e) end
			state.reveal = true
			select(e or nil)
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
