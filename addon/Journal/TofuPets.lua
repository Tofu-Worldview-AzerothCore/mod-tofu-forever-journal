-- Tofu Worldview fork: what the Journal knows of hunter pets, for the Pet page and its Stables (TofuCharPet.lua, TofuPetStable.lua) and the Bestiary of Collections (TofuCollectStable.lua). Server prefix STB (src/JournalTofuCollectStable.cpp). Families and talent trees: PetTalentData.lua.

local J = Journal

J.Pets = {}
local P = J.Pets
P.PINS = "stablePets" -- favorite pets, by number
P.HAPPY = 333000 -- a third of the happiness a pet can have: Unhappy, Content, and Happy

local function text(v) return J.Unescape(tostring(v or "-")) end
local function num(v) return tonumber(v) or 0 end

-- tip: the hover of the category and of its heading in the list.
local HOMES = {
	{ key = "out", name = "With Me", icon = "Interface\\Icons\\Ability_Hunter_BeastCall", homes = { A = true, D = true } },
	{ key = "slots", name = "Active Stable", icon = "Interface\\Icons\\Ability_Hunter_BeastTaming", homes = { S = true }, tip = "The stable slots every hunter has, for storing pets at whim. Swap them in and out at the stable master." },
	{ key = "stored", name = "Stable Shelf", icon = "Interface\\Icons\\INV_Misc_Book_09", homes = { J = true }, tip = "Pets here can be swapped in and out freely at any stable master. Room is unlimited and free, so you can keep more pets than the stable allows, and every hunter of your account can take them out." },
	-- What the account's other hunters stored; only their Stable Shelf is within reach of this one.
	{ key = "others", name = "Other Hunters", head = "Stored by Your Other Hunters", icon = "Interface\\Icons\\INV_Misc_GroupLooking", homes = {}, others = true },
}
local function inHome(h, p) if p.other then return h.others or false end return h.homes[p.home] or false end

-- Where a pet of any hunter is, in one or two words.
local function whereIs(p)
	if p.home == "A" then return "Summoned" elseif p.home == "D" then return "Dismissed" elseif p.home == "S" then return "Slot " .. p.slot end
	return "Stable Shelf"
end

-- The three talent trees (J.PET_TALENTS), in the order of the client's own list.
local GROUPS = {
	{ tree = 0, icon = "Interface\\Icons\\Ability_Druid_Swipe" },
	{ tree = 1, icon = "Interface\\Icons\\Ability_Hunter_Pet_Bear" },
	{ tree = 2, icon = "Interface\\Icons\\Ability_Hunter_CombatExperience" },
}

local EXOTIC_ICON = "Interface\\Icons\\Ability_Hunter_BeastMastery"
local EXOTIC_TEXT = "Exotic: only a hunter with the Beast Mastery talent can tame this pet or have it out. Without the talent, it can still wait in the stable."
-- The hover's lines on what the two marks mean; false when there is none.
local function addMarks(tip, scarce, exotic)
	local s = J.SCARCE[scarce or 0]
	if s then tip:AddLine(s.text, 1, 0.82, 0, true) end
	if exotic then tip:AddLine(EXOTIC_TEXT, 1, 0.82, 0, true) end
	return s ~= nil or exotic
end

local function family(id) return J.PET_FAMILIES[id] or { name = "Unknown", icon = "Interface\\Icons\\Ability_Hunter_BeastTaming" } end

-----------------------------------------
-- the server's lists

-- P.mine: { hunter, atMaster, slots, exotic, why, pets: this hunter's, others: the other hunters' (other = true, owner), hunters: { guid, name, team, level, me, may: a challenge doesn't stop a swap, pets }, byNumber: of all }
-- P.looks: { list, byId, kinds: the eagle all looks of a kind have, 0 for none, placed: whether the server sent places, scarce: whether it says who has a look }

local HOME_ORDER = { A = 1, D = 2, S = 3, J = 4 }

function P.Load(done)
	J.Request("STB", nil, function (result)
		if result then
			local m = { hunter = num(result.meta[2]) == 1, atMaster = num(result.meta[3]) == 1, slots = num(result.meta[4]), exotic = num(result.meta[5]) == 1, why = J.NonEmpty(text(result.meta[6])), pets = {}, others = {}, hunters = {}, byNumber = {} }
			local ownerOf = {}
			for _, r in ipairs(result.rows) do
				if r[1] == "P" or r[1] == "Q" then
					-- A Q row has the owner before the same fields.
					local at = r[1] == "Q" and 1 or 0
					local p = { number = num(r[2 + at]), home = tostring(r[3 + at]), slot = num(r[4 + at]), creature = num(r[5 + at]), look = num(r[6 + at]), family = num(r[7 + at]), level = num(r[8 + at]), exotic = num(r[9 + at]) == 1, stored = num(r[10 + at]), name = text(r[11 + at]), spells = {}, abilities = {}, other = at == 1 }
					if p.other then ownerOf[p] = num(r[2]) end
					table.insert(p.other and m.others or m.pets, p)
					m.byNumber[p.number] = p
				elseif r[1] == "H" then
					table.insert(m.hunters, { guid = num(r[2]), team = tostring(r[3]), level = num(r[4]), me = num(r[5]) == 1, may = num(r[6]) == 1, name = text(r[7]), pets = {} })
				end
			end
			-- What is said of a pet can come before its own row.
			for _, r in ipairs(result.rows) do
				local p = (r[1] == "T" or r[1] == "S" or r[1] == "A") and m.byNumber[num(r[2])]
				if not p then
					-- another kind of row
				elseif r[1] == "T" then
					for spell in tostring(r[3]):gmatch("%d+") do p.spells[tonumber(spell)] = true end
				elseif r[1] == "S" then
					p.happiness, p.xp, p.xpNext, p.health = num(r[3]), num(r[4]), num(r[5]), num(r[6])
				else
					for spell, on in tostring(r[3]):gmatch("(%d+)%*(%d)") do table.insert(p.abilities, { id = tonumber(spell), auto = on == "1" }) end
				end
			end
			-- A server from before the H rows sends this hunter's pets alone.
			if m.hunter and #m.hunters == 0 then m.hunters[1] = { guid = 0, team = UnitFactionGroup("player") == "Alliance" and "A" or "H", level = UnitLevel("player"), me = true, may = true, name = UnitName("player"), pets = {} } end
			local function sorted(a, b)
				if a.home ~= b.home then return (HOME_ORDER[a.home] or 9) < (HOME_ORDER[b.home] or 9) end
				if a.slot ~= b.slot then return a.slot < b.slot end
				if a.family ~= b.family then return family(a.family).name < family(b.family).name end
				if a.name ~= b.name then return a.name < b.name end
				return a.number < b.number
			end
			table.sort(m.pets, sorted)
			table.sort(m.others, sorted)
			for _, h in ipairs(m.hunters) do
				if h.me then h.pets = m.pets else for _, p in ipairs(m.others) do if ownerOf[p] == h.guid then table.insert(h.pets, p) end end end
				for _, p in ipairs(h.pets) do p.owner = h end
			end
			P.mine = m
			J.Fire("PETS")
		end
		if done then done(result and P.mine or nil) end
	end)
end

-- A look is also a core entry (Widgets.lua): account scope, done while someone of the view has a pet with it. Only hunters can have one, so the Character view of anyone else lists none.
function P.LoadLooks(done)
	J.Request("STBL", nil, function (result)
		if result then
			local l = { list = {}, byId = {}, kinds = {}, placed = false, scarce = false }
			local me = UnitName("player")
			for _, r in ipairs(result.rows) do
				if r[1] == "L" then
					local e = { id = num(r[2]), family = num(r[3]), era = num(r[4]), exotic = num(r[5]) == 1, listed = num(r[6]) == 1, creature = num(r[7]), name = text(r[8]), scarce = num(r[9]), gone = J.NonEmpty(text(r[10])), places = {}, classMask = 4, owners = {}, by = {} }
					-- "Owl: black" is a kind and a color; "Kurken" a kind of one.
					local kind, color = e.name:match("^(.-): (.+)$")
					e.kindName = kind or e.name
					e.color = color and color:sub(1, 1):upper() .. color:sub(2) or e.name
					e.kind = e.family .. ":" .. e.kindName
					-- A kind has an eagle when each of its looks has one of that color.
					local all = l.kinds[e.kind]
					if not e.gone then l.kinds[e.kind] = (all == nil or all == e.scarce) and e.scarce or all >= 2 and e.scarce >= 2 and 3 or 0 end
					if r[9] ~= nil then l.scarce = true end
					table.insert(l.list, e)
					l.byId[e.id] = e
				elseif r[1] == "O" and l.byId[num(r[2])] then
					local e = l.byId[num(r[2])]
					local o = { guid = num(r[3]), date = 0, team = tostring(r[4]), name = text(r[5]), pet = text(r[6]) }
					table.insert(e.owners, o)
					e.first = e.first or o
					e.by[o.team] = e.by[o.team] or o
					if o.name == me then e.doneHere = true end
				elseif r[1] == "Z" then
					l.placed = true
					local place = text(r[4])
					for id in tostring(r[5]):gmatch("%d+") do
						local e = l.byId[tonumber(id)]
						if e then table.insert(e.places, place) end
					end
				end
			end
			table.sort(l.list, function (a, b)
				if a.family ~= b.family then return family(a.family).name < family(b.family).name end
				if a.kindName ~= b.kindName then return a.kindName < b.kindName end
				return a.name < b.name
			end)
			P.looks = l
		end
		if done then done(result and P.looks or nil) end
	end)
end

-- Sends one of the server's orders about a pet (STBS, STBT, STBX, STBA, STBU): done(ok, what the server said or nil, err).
function P.Order(command, fields, done)
	J.Request(command, fields, function (result, err)
		done(result ~= nil and tostring(result.meta[2]) == "ok", result and J.NonEmpty(text(result.meta[3])) or nil, err)
	end)
end

-----------------------------------------
-- search

-- Whether a search finds a look or a pet. query: lower case.
local function matches(query, ...)
	for i = 1, select("#", ...) do
		local s = select(i, ...)
		if s and s:lower():find(query, 1, true) then return true end
	end
	return false
end

-----------------------------------------
-- talents

-- The tree of a pet: its talents with the rank it has, by id, and the points spent. Two talents can share a place in the tree (Dash and Dive); each family has one of them.
local function talentsOf(pet)
	local tree = J.PET_TALENTS[family(pet.family).tree or -1]
	if not tree then return nil end
	local out, spent = {}, 0
	for _, t in ipairs(tree.talents) do
		if not t.families or t.families[pet.family] then
			local rank = 0
			for i, spell in ipairs(t.ranks) do if pet.spells[spell] then rank = i end end
			spent = spent + rank
			table.insert(out, { talent = t, rank = rank })
		end
	end
	return out, spent, tree.name
end


P.HOMES, P.GROUPS, P.EXOTIC_ICON, P.EXOTIC_TEXT = HOMES, GROUPS, EXOTIC_ICON, EXOTIC_TEXT
P.InHome, P.WhereIs, P.AddMarks, P.Family, P.TalentsOf, P.Matches = inHome, whereIs, addMarks, family, talentsOf, matches

J.On("CACHE_RESET", function () P.mine, P.looks = nil, nil end)

-- The pet with this hunter, out or dismissed, nil without one or before the server's answer.
function P.WithMe()
	for _, p in ipairs(P.mine and P.mine.pets or {}) do if p.home == "A" or p.home == "D" then return p end end
end

-- The key in P.HOMES of the place a pet is in.
function P.HomeOf(p)
	for _, h in ipairs(P.HOMES) do if inHome(h, p) then return h.key end end
end

-- Opens the Pet page with the Stables, for a stable master and the button of Collections.
function P.OpenStables()
	if J.CharPet and Journal.IsTabShown("charpet") then J.CharPet.show("stable") return true end
	JournalCharDB.tofuPet = JournalCharDB.tofuPet or {}
	JournalCharDB.tofuPet.view = "stable"
	return J.OpenSection("charpet")
end
