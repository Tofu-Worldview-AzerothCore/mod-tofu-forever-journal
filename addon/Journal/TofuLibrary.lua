-- Tofu Worldview fork: World's Library tab (key library): everything in the game that can be read. Server prefix LIB (src/JournalTofuLibrary.cpp); a text is Lore.lua's J.LoadBook.
--
-- Two views, by the switch under the search (Chris, 2026-12-30), each a page of core's template (CorePage.lua) whose list is a scene of its own, the bookcase:
--   Archive     what is read where it stands: books, scrolls, plaques, gravestones, posters. One that has been read stands on its shelf; one that hasn't is its dark shape. A click shows it at the right: where it can be read, and Read, which opens its text over the shelves, once somebody of the view has read it.
--   Loose Leaf  letters, notes, and books that are items. What can be kept has a slot that keeps the real item for the whole account, by the rules of the trophy slots; a book of a Collections page has the same slot there (Chris, 2026-12-31). What a quest takes back is a record: it counts once it was read, and one handed in unread can still be read here. A click shows where to get it.
-- Both are sorted as Exploration is, by continent and zone. A thing in several places stands in each of them and counts once.
--
-- The Library's progress is the Archive's books and the records read, in the view shown, and the slots filled, which are the account's. What only one faction's quests give is in that faction's views and the account's alone.
--
-- What it looks like: the bronze, silver, stone, and parchment are the client's own textures, those it draws behind the same things when they are read in the world; the bindings, the gravestone, the frames, and the wood are Art\Library (tools/build_world_art.py), and so are the titles on the spines, because the client can't turn text.
--
-- Shared with Exploration: J.LoadShelves, J.LoadBooksRead, and J.CountBooks, so both show the same numbers.

local J = Journal
local setShown = J.SetShown
local Unescape = J.Unescape

local KEY = "library"
local ART = "Interface\\AddOns\\Journal\\Art\\Library\\"
local ICONS = "Interface\\Icons\\"
local INSTANCE = 200000 -- the server's place IDs from here on are instance maps
local ANYWHERE = "anywhere"

-- In Exploration's order, then what that has no page for.
local GROUPS = {
	E = { id = "E", order = 1, name = "Eastern Kingdoms" },
	K = { id = "K", order = 2, name = "Kalimdor" },
	O = { id = "O", order = 3, name = "Outland" },
	N = { id = "N", order = 4, name = "Northrend" },
	G = { id = "G", order = 4.5, name = "GM Island" },
	D = { id = "D", order = 5, name = "Dungeons", icon = ICONS .. "Achievement_Boss_EdwinVancleef" },
	R = { id = "R", order = 6, name = "Raids", icon = ICONS .. "Achievement_Boss_LichKing" },
	B = { id = "B", order = 7, name = "Battlegrounds", icon = ICONS .. "Achievement_BG_winWSG" },
	X = { id = "X", order = 8, name = "Elsewhere", icon = ICONS .. "INV_Misc_Map02" },
}
local NOWHERE = { id = ANYWHERE, order = 9, name = "Anywhere", icon = ICONS .. "INV_Misc_Bag_07", tip = "What no single place gives." }

-- What stands in the Archive, by the first letter of the server's look.
local KINDS = {
	b = { id = "books", order = 1, name = "Books", one = "Book", icon = ICONS .. "INV_Misc_Book_09" },
	s = { id = "scrolls", order = 2, name = "Scrolls", one = "Scroll", icon = ICONS .. "INV_Scroll_03" },
	p = { id = "plaques", order = 3, name = "Plaques and tablets", one = "Plaque", icon = ICONS .. "INV_Misc_StoneTablet_04" },
	g = { id = "graves", order = 4, name = "Gravestones", one = "Gravestone", icon = ICONS .. "INV_Misc_Bone_HumanSkull_01" },
	w = { id = "posters", order = 5, name = "Posters", one = "Poster", icon = ICONS .. "INV_Misc_Note_02" },
	c = { id = "curios", order = 6, name = "Curios", one = "Curio", icon = ICONS .. "INV_Misc_Urn_01" },
}
-- How a paper of the Loose Leaf is had.
local HOWS = {
	Q = { id = "quests", order = 1, name = "Quests", icon = ICONS .. "INV_Misc_Note_01" },
	D = { id = "drops", order = 2, name = "Drops", icon = ICONS .. "INV_Misc_Bag_10" },
	C = { id = "finds", order = 3, name = "Chests and other finds", icon = ICONS .. "INV_Box_02" },
	V = { id = "vendors", order = 4, name = "Vendors", icon = ICONS .. "INV_Misc_Coin_02" },
}

-----------------------------------------
-- talking to the server

-- { list = the Archive: { id, pages, team = 0, 1, or 2, era, title, places, look }, leaves = the Loose Leaf: the same with item, quality, and how, byId, places = { [id] = { id, group, name, era } } }: the same for everyone, so asked once a session.
local shelves
local function placesIn(text)
	local out = {}
	for place in tostring(text or "-"):gmatch("%d+") do table.insert(out, tonumber(place)) end
	return out
end
function J.LoadShelves(done)
	if shelves then done(shelves) return end
	J.Fetch("LIB", "LIB", nil, function (result)
		local out = { list = {}, leaves = {}, byId = {}, places = {} }
		for _, r in ipairs(result.rows) do
			if r[1] == "Z" then
				local zone = J.WORLD_ZONES and J.WORLD_ZONES[r[2]]
				out.places[r[2]] = { id = r[2], group = tostring(r[3]), name = zone and zone.name or Unescape(tostring(r[4] or "-")), era = tonumber(r[5]) or 0 }
			elseif r[1] == "B" and r[3] ~= "I" then -- a server from before the Loose Leaf has its papers here
				local b = { id = r[2], pages = tonumber(r[5]) or 1, team = tonumber(r[6]) or 0, era = tonumber(r[7]) or 0, title = Unescape(tostring(r[8] or "-")), places = placesIn(r[9]), look = tostring(r[10] or "b") }
				table.insert(out.list, b)
				out.byId[b.id] = b
			elseif r[1] == "L" then
				table.insert(out.leaves, { item = r[2], id = r[3], pages = tonumber(r[4]) or 1, team = tonumber(r[5]) or 0, era = tonumber(r[6]) or 0, quality = tonumber(r[7]) or 1, how = tostring(r[8]), title = Unescape(tostring(r[9] or "-")), places = placesIn(r[10]), record = tonumber(r[11]) == 1, shared = tonumber(r[11]) == 2 })
			end
		end
		return out
	end, function (out)
		if out and #out.list > 0 then shelves = out end
		done(out)
	end)
end
J.On("CACHE_RESET", function () shelves = nil end)

-- The text of an item that has its slot on a Collections page and stands in the Loose Leaf too, for J.OpenLibrary; nil for any other, and until the Library's lists are here (J.LoadShelves).
function J.LibraryBook(item)
	for _, b in ipairs(shelves and shelves.leaves or {}) do if b.item == item and b.shared then return b.id end end
end

-- The Loose Leaf's slots: [item] = { kept, carried, by, at }.
local function loadSlots(done)
	J.Request("LIBL", nil, function (result)
		local out = result and {} or nil
		for _, r in ipairs(result and result.rows or {}) do
			out[tonumber(r[1]) or 0] = { kept = tonumber(r[3]) == 1, carried = tonumber(r[4]) == 1, by = J.NonEmpty(Unescape(tostring(r[5] or "-"))), at = tonumber(r[6]) or 0 }
		end
		done(out)
	end)
end

-- The books a view has read: { [book] = { time, by }, view, slots, handed = { [item] = who handed in a record nobody read } }.
local reads, readsAt = {}, {}
function J.LoadBooksRead(view, done, force)
	if not force and reads[view] and GetTime() - readsAt[view] < 5 then done(reads[view]) return end
	J.Fetch("LIBS" .. view, "LIBS", { view }, function (result)
		local out = { view = view, handed = {} }
		for _, r in ipairs(result.rows) do
			if r[1] == "H" then out.handed[tonumber(r[2]) or 0] = Unescape(tostring(r[3] or "-")) end
			if tonumber(r[1]) then out[r[1]] = { time = tonumber(r[2]) or 0, by = J.NonEmpty(Unescape(tostring(r[3] or "-"))) } end
		end
		return out
	end, function (out)
		if not out then done(nil) return end
		loadSlots(function (slots)
			out.slots = slots or reads[view] and reads[view].slots or {}
			reads[view], readsAt[view] = out, J.Now()
			done(out)
		end)
	end)
end
local function outdate() for k in pairs(readsAt) do readsAt[k] = 0 end end
J.On("BOOK_FOUND", outdate)

-- Whether a view can have a book: the account both factions' books, a faction and a character their own.
local function inView(b, view)
	if b.team == 0 or view == "E" then return true end
	local side = view == "C" and J.OwnFaction() or view
	return (b.team == 1) == (side == "A")
end

local function isDone(b, read)
	if not read then return false end
	if b.item and not b.record then return read.slots[b.item] ~= nil and read.slots[b.item].kept end
	return read[b.id] ~= nil
end

-- How many of the Library's things in a place (all of them without one) the view has: books read and slots filled. And how many there are.
function J.CountBooks(view, read, place)
	local done, total = 0, 0
	for _, list in ipairs(shelves and { shelves.list, shelves.leaves } or {}) do
		for _, b in ipairs(list) do
			local here = place == nil
			for _, p in ipairs(not here and b.places or {}) do if p == place then here = true end end
			if here and inView(b, view) then
				total = total + 1
				if isDone(b, read) then done = done + 1 end
			end
		end
	end
	return done, total
end

local function report(view, read)
	local done, total = J.CountBooks(view, read)
	if total == 0 then return end
	J.ReportProgress(KEY, view, done, total, "Read in the Archive, in the view shown, and kept or recorded in the Loose Leaf. One reader counts for the whole account, and so does a slot.")
end

J.ProvideProgress(KEY, function ()
	local view = J.ViewFor(KEY)
	J.LoadShelves(function (all)
		if not all then return end
		J.LoadBooksRead(view, function (read) if read and view == J.ViewFor(KEY) then report(view, read) end end)
	end)
end)

-----------------------------------------
-- the two views

local function settings()
	JournalCharDB.tofuLibrary = JournalCharDB.tofuLibrary or {}
	return JournalCharDB.tofuLibrary
end
local function viewShown() return settings().loose and "leaf" or "archive" end

J.RegisterViews(KEY, { E = true, A = true, H = true, C = true })

local function done(e) return e.done end
local kinds, hows = {}, {}
for letter, k in pairs(KINDS) do table.insert(kinds, { k.id, k.name, function (e) return not e.item and e.look:sub(1, 1) == letter end, order = k.order }) end
for letter, h in pairs(HOWS) do table.insert(hows, { h.id, h.name, function (e) return e.item ~= nil and e.how == letter end, order = h.order }) end
local function inOrder(a, b) return a.order < b.order end
table.sort(kinds, inOrder)
table.sort(hows, inOrder)
kinds, hows = J.Filters.Choices("Kind", kinds), J.Filters.Choices("Source", hows)
for _, c in ipairs(kinds) do c.when = function () return viewShown() == "archive" end end
for _, c in ipairs(hows) do c.when = function () return viewShown() == "leaf" end end
J.UseFilter(KEY, { J.Filters.Progress(done, { "read", "Read or kept" }, { "unread", "Not yet" }), J.Filters.Locked(done), kinds, hows })

-- What a page draws from: an entry for each place a thing is in, first the one it counts by (first).
local function build(list, read, view)
	local out = { read = read, view = view, at = J.Now(), list = {} }
	for _, b in ipairs(list) do
		local own = isDone(b, read)
		for i = 1, math.max(1, #b.places) do
			local place = b.places[i]
			local where = place and shelves.places[place]
			table.insert(out.list, { id = (b.item and "i" .. b.item or b.id) .. "@" .. (place or 0), book = b, unit = b, name = b.title, place = where, first = i == 1, done = own, read = read[b.id], slot = b.item and read.slots[b.item] or nil,
				record = b.record, shared = b.shared, handed = b.record and not read[b.id] and read.handed[b.item] or nil, item = b.item, how = b.how, look = b.look, quality = b.quality, team = b.team, faction = b.team == 1 and "A" or b.team == 2 and "H" or nil, era = where and where.era or b.era })
		end
	end
	return out
end

local function placeNode(e)
	if not e.place then return NOWHERE end
	return { id = e.place.id, name = e.place.name, icon = J.NameIcon(e.place.name) }
end
local function groupNode(e)
	local g = GROUPS[e.place.group] or GROUPS.X
	g.icon = g.icon or J.NameIcon(g.name)
	return g
end
local BY_PLACE = { key = "place", name = "By place", tip = "The continents and their zones, as on Exploration, then dungeons, raids, and battlegrounds.", path = function (e)
	if not e.place then return { NOWHERE } end
	return { groupNode(e), placeNode(e) }
end }
local BY_EXPANSION = J.OrderBy(J.FACETS.expansion, function (e) return { placeNode(e) } end)
-- Without places, each thing once.
local BY_KIND = { key = "kind", name = "By kind", tip = "Books, scrolls, plaques, gravestones, and the rest.", path = function (e) return e.first and { KINDS[e.look:sub(1, 1)] or KINDS.c } or nil end }
local BY_SOURCE = { key = "source", name = "By source", tip = "How each one is had.", path = function (e) return e.first and { HOWS[e.how] or HOWS.C } or nil end }

-----------------------------------------
-- the bookcase

local POST, HEAD, ROW, BOARD = 24, 28, 128, 18

-- Lays copies of a texture side by side over a part of host, cut at its edges: the 3.3.5a client repeats no texture by itself. cover(x, y, width, height), from host's top left corner.
local function createCover(host, file, layer, wide, high)
	local pieces = J.CreatePool(function ()
		local t = host:CreateTexture(nil, layer)
		t:SetTexture(ART .. file)
		return t
	end)
	return function (x, y, width, height)
		pieces:Reset()
		for top = 0, height - 1, high do
			local h = math.min(high, height - top)
			for left = 0, width - 1, wide do
				local w, t = math.min(wide, width - left), pieces:Get()
				t:ClearAllPoints()
				t:SetPoint("TOPLEFT", host, "TOPLEFT", x + left, -(y + top))
				t:SetSize(w, h)
				t:SetTexCoord(0, w / wide, 0, h / high)
			end
		end
	end
end

-- The case in a frame of its own: planks, two uprights, the board on top with a heading and a count, and shelves (rows ROW high) that make(row) furnishes and draw(rows, offset) fills. case.Draw(total, message)
local function createCase(host, make, draw)
	local case = CreateFrame("Frame", nil, host)
	case:SetPoint("TOPLEFT", host, "TOPLEFT", 4, -4)
	case:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -4, 4)
	local planks = createCover(case, "wood", "BACKGROUND", 256, 128)
	local front = CreateFrame("Frame", nil, case)
	front:SetAllPoints(case)
	local top, left, right = createCover(front, "shelf", "BORDER", 256, HEAD), createCover(front, "post", "ARTWORK", POST, 128), createCover(front, "post", "ARTWORK", POST, 128)
	case.name = front:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	case.name:SetPoint("LEFT", front, "TOPLEFT", POST + 10, -HEAD / 2 - 1)
	case.name:SetHeight(16)
	case.name:SetJustifyH("LEFT")
	case.count = front:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	case.count:SetPoint("RIGHT", front, "TOPRIGHT", -POST - 10, -HEAD / 2 - 1)
	case.name:SetPoint("RIGHT", case.count, "LEFT", -8, 0)

	local list
	local function redraw() draw(list) end
	-- The scroll bar stands on the right upright.
	list = J.CreateList(case, ROW, function (s)
		s.board = createCover(s, "shelf", "BORDER", 256, BOARD)
		s.shade = s:CreateTexture(nil, "BORDER")
		s.shade:SetTexture(ART .. "shade")
		s.shade:SetPoint("TOPLEFT", s, "TOPLEFT", 0, 0)
		s.shade:SetPoint("TOPRIGHT", s, "TOPRIGHT", 0, 0)
		s.shade:SetHeight(20)
		make(s)
	end, redraw, { frame = "Frame", inner = true, x = POST, y = HEAD, pad = 0, box = { POST, -HEAD, -POST, 0 } })
	case.list = list
	local width, height
	function case.Fit()
		local w, h = math.floor((case:GetWidth() or 0) + 0.5), math.floor((case:GetHeight() or 0) + 0.5)
		if w < 100 or h < 100 then w, h = 640, 540 end -- not laid out yet
		if w ~= width or h ~= height then
			width, height = w, h
			planks(0, 0, w, h)
			top(0, 0, w, HEAD)
			left(0, 0, POST, h)
			right(w - POST, 0, POST, h)
		end
		case.room = w - 2 * POST
	end
	-- How many shelves are in sight, with a board each, and the number of the first.
	function case.Begin()
		local count, offset = list.Begin()
		for i = 1, count do
			local s = list.rows[i]
			s:Show()
			if s.wide ~= case.room then
				s.wide = case.room
				s.board(0, ROW - BOARD, case.room, BOARD)
			end
		end
		return count, offset
	end
	return case
end

-----------------------------------------
-- how a thing of the Archive looks

local ITEM_TEXT, PARCHMENT = "Interface\\ItemTextFrame\\ItemText-", "Interface\\AchievementFrame\\UI-Achievement-Parchment"
local CLOTH = { bg = { 0.16, 0.40, 0.17 }, bn = { 0.46, 0.28, 0.14 }, bu = { 0.16, 0.30, 0.58 }, bk = { 0.24, 0.22, 0.24 }, br = { 0.62, 0.13, 0.10 } }
local OTHERS = { CLOTH.br, CLOTH.bu, CLOTH.bg, { 0.40, 0.18, 0.55 }, CLOTH.bn, { 0.12, 0.38, 0.40 } }
-- The plate, the color it is dimmed with, the color of its frame, and of the letters on it.
local PLATES = {
	pb = { "Bronze-TopLeft", { 0.85, 0.80, 0.75 }, { 1, 0.72, 0.32 }, { 0.20, 0.09, 0.02 } },
	pv = { "Silver-TopLeft", { 0.85, 0.88, 0.92 }, { 0.85, 0.92, 1 }, { 0.07, 0.09, 0.14 } },
	ps = { "Stone-TopLeft", { 1, 1, 1 }, { 0.62, 0.66, 0.68 }, { 0.92, 0.88, 0.78 } },
}
local INK = { 0.20, 0.09, 0.02 }
-- What an unread one is drawn in: its shape, in the dark.
local DARK, DARK_FITTINGS = { 0.12, 0.09, 0.07 }, { 0.36, 0.29, 0.22 }

-- Everything a thing is drawn with, always the same for it: art, over, and mat are pieces of the sheet or a file of the client's.
local function lookOf(b)
	if b.drawn then return b.drawn end
	local hash, kind = (b.id * 7919) % 1009, b.look:sub(1, 1)
	local o = {}
	if kind == "b" or kind == "s" then
		local title = J.BOOK_TITLES[b.title]
		local lines = title and title[5] or 1
		o.title = title
		if kind == "b" then
			o.art, o.color, o.over = "leather" .. lines, CLOTH[b.look] or OTHERS[hash % #OTHERS + 1], "fit" .. hash % 4 .. "_" .. lines
		else
			o.over, o.mat, o.inset = "scroll" .. lines, PARCHMENT, { 4, 5 }
		end
	elseif kind == "p" then
		local plate = PLATES[b.look] or PLATES.ps
		o.over, o.overColor, o.mat, o.matColor, o.inset, o.ink = "plate", plate[3], ITEM_TEXT .. plate[1], plate[2], { 4, 4 }, plate[4]
	elseif kind == "g" then
		o.art, o.color, o.ink, o.shadow = "grave", { 1, 1, 1 }, { 0.95, 0.92, 0.84 }, true
	elseif kind == "w" then
		o.over, o.mat, o.inset, o.ink = "poster", PARCHMENT, { 1, 1 }, INK
	else
		o.over, o.overColor, o.mat, o.inset, o.square = "plate", { 1, 0.72, 0.32 }, b.title:lower():find("jar", 1, true) and ICONS .. "INV_Misc_Urn_01" or ICONS .. "INV_Misc_Orb_05", { 4, 4 }, true
	end
	local piece = J.BOOK_ART[o.over or o.art]
	o.wide, o.high = piece[3] / 2, piece[4] / 2
	if o.square then o.wide, o.high = 58, 58 end
	b.drawn = o
	return o
end

local function paint(texture, name)
	local p = J.BOOK_ART[name]
	texture:SetTexture(ART .. "books")
	texture:SetTexCoord(p[1] / 1024, (p[1] + p[3]) / 1024, p[2] / 512, (p[2] + p[4]) / 512)
end
local function tint(texture, color, dark, read)
	color = read and color or dark
	texture:SetDesaturated(not read)
	texture:SetVertexColor(color and color[1] or 1, color and color[2] or 1, color and color[3] or 1)
end

local function createThing(shelf)
	local b = CreateFrame("Button", nil, shelf)
	b.mat = b:CreateTexture(nil, "BORDER")
	b.art = b:CreateTexture(nil, "BORDER")
	b.art:SetAllPoints(b)
	b.over = b:CreateTexture(nil, "ARTWORK")
	b.over:SetAllPoints(b)
	b.title = b:CreateTexture(nil, "OVERLAY")
	b.title:SetPoint("CENTER", b, "CENTER", 0, 0)
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	-- Lit under the mouse, and while it is picked, in its own shape.
	b.glow = b:CreateTexture(nil, "OVERLAY")
	b.shine = b:CreateTexture(nil, "HIGHLIGHT")
	for _, t in ipairs({ b.glow, b.shine }) do
		t:SetAllPoints(b)
		t:SetBlendMode("ADD")
	end
	b.shine:SetAlpha(0.45)
	b.glow:SetVertexColor(1, 0.78, 0.25)

	function b:Draw(book, read, picked)
		local o = lookOf(book)
		self:SetSize(o.wide, o.high)
		setShown(self.mat, o.mat ~= nil)
		if o.mat then
			self.mat:ClearAllPoints()
			self.mat:SetPoint("TOPLEFT", self, "TOPLEFT", o.inset[1], -o.inset[2])
			self.mat:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -o.inset[1], o.inset[2])
			self.mat:SetTexture(o.mat)
			self.mat:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			tint(self.mat, o.matColor, DARK_FITTINGS, read)
		end
		setShown(self.art, o.art ~= nil)
		if o.art then
			paint(self.art, o.art)
			tint(self.art, o.color, o.over and DARK or DARK_FITTINGS, read)
		end
		setShown(self.over, o.over ~= nil)
		if o.over then
			paint(self.over, o.over)
			tint(self.over, o.overColor, DARK_FITTINGS, read)
		end
		for _, t in ipairs({ self.glow, self.shine }) do paint(t, o.art or o.over) end
		setShown(self.glow, picked)
		setShown(self.title, read and o.title ~= nil)
		if read and o.title then
			local n, x, y, w = unpack(o.title)
			self.title:SetTexture(ART .. "titles" .. n)
			self.title:SetTexCoord(x / 1024, (x + w) / 1024, y / 1024, (y + J.BOOK_TITLE_HIGH) / 1024)
			self.title:SetSize(w / 2, J.BOOK_TITLE_HIGH / 2)
		end
		setShown(self.text, read and o.ink ~= nil)
		if read and o.ink then
			self.text:ClearAllPoints()
			self.text:SetPoint("CENTER", self, "CENTER", 0, o.shadow and -2 or 0)
			self.text:SetSize(o.wide - 12, o.high - (o.shadow and 34 or 16))
			self.text:SetText(book.title)
			self.text:SetTextColor(o.ink[1], o.ink[2], o.ink[3])
			-- dark letters on metal and paper have no shadow, light ones on stone do
			self.text:SetShadowColor(0, 0, 0, (o.shadow or o.ink[1] > 0.5) and 1 or 0)
		end
	end
	return b
end

-----------------------------------------
-- the reader

local MATERIALS = {
	pb = { ITEM_TEXT .. "Bronze-TopLeft", { 0.12, 0.05, 0.01 } }, pv = { ITEM_TEXT .. "Silver-TopLeft", { 0.05, 0.06, 0.10 } }, ps = { ITEM_TEXT .. "Stone-TopLeft", { 0.96, 0.93, 0.85 } }, g = { ITEM_TEXT .. "Stone-TopLeft", { 0.96, 0.93, 0.85 } },
}
local PAPER = { PARCHMENT, { 0.14, 0.07, 0.02 } }

-- A text over the shelves, on what it is written on. reader.Read(entry), reader.Clear()
local function createReader(host, close)
	local reader = CreateFrame("Frame", nil, host)
	reader:SetPoint("TOPLEFT", host, "TOPLEFT", 4, -4)
	reader:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -4, 4)
	reader:SetFrameLevel(host:GetFrameLevel() + 12)
	reader:EnableMouse(true)
	reader:Hide()
	local paper = reader:CreateTexture(nil, "BACKGROUND")
	paper:SetAllPoints(reader)
	paper:SetTexCoord(0.02, 0.98, 0.02, 0.98)
	local back = J.CreateButton(reader, "Back to the shelf", 130, 22)
	back:SetPoint("TOPRIGHT", reader, "TOPRIGHT", -12, -12)
	back:SetScript("OnClick", close)
	local title = reader:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", reader, "TOPLEFT", 24, -16)
	title:SetPoint("RIGHT", back, "LEFT", -10, 0)
	title:SetHeight(16)
	title:SetJustifyH("LEFT")
	local area = J.CreateScrollArea(reader)
	area:SetPoint("TOPLEFT", reader, "TOPLEFT", 24, -48)
	area:SetPoint("BOTTOMRIGHT", reader, "BOTTOMRIGHT", -34, 16)
	-- A fixed width, set before each text: a string sized by two anchors stops at a few lines.
	local text = area.content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	text:SetPoint("TOPLEFT", area.content, "TOPLEFT", 2, -2)
	text:SetJustifyH("LEFT")
	text:SetJustifyV("TOP")
	text:SetSpacing(3)
	local function write(str)
		text:SetWidth(math.max(200, (area:GetWidth() or 0) - 12))
		text:SetText(str)
		area:ScrollToTop()
		area:SetContentHeight(text:GetStringHeight() + 12)
	end
	local shown
	function reader.Read(book)
		reader:Show()
		if shown == book then return end
		shown = book
		local look = MATERIALS[book.look] or PAPER
		local ink, light = look[2], look[2][1] > 0.5
		paper:SetTexture(look[1])
		title:SetText(book.title)
		for _, fs in ipairs({ title, text }) do
			fs:SetTextColor(ink[1], ink[2], ink[3])
			fs:SetShadowColor(0, 0, 0, light and 1 or 0)
		end
		write("Loading...")
		J.LoadBook(book.id, function (got)
			if shown ~= book then return end
			if not got then
				shown = nil
				write("The text couldn't be loaded. Try again in a moment.")
				return
			end
			local parts = {}
			for i, page in ipairs(got.pages) do
				if #got.pages > 1 then table.insert(parts, (light and "|cffffd200" or "|cff7a1c08") .. "Page " .. i .. "|r") end
				table.insert(parts, page)
			end
			write(table.concat(parts, "\n\n"))
			J.LoreMarkRead("b" .. book.id)
		end)
	end
	function reader.Clear()
		shown = nil
		reader:Hide()
	end
	return reader
end

-----------------------------------------
-- a page

local known = {} -- [view of the switch .. master view] = build()'s
J.On("CACHE_RESET", function () known = {} end)
J.On("BOOK_FOUND", function () for _, d in pairs(known) do d.at = 0 end end)

local function hasMap(zone) return J.WORLD_ZONES ~= nil and J.WORLD_ZONES[zone] ~= nil and J.OpenExploreSpot ~= nil end

local function readLine(d, e)
	if e.read then
		local day = J.FormatDate(e.read.time)
		d.Line("Read" .. (e.read.by and (" by " .. e.read.by) or "") .. (day and (" on " .. day) or "") .. ".", 0.4, 1, 0.4)
	elseif not e.handed then
		d.Line("Not read yet.", 1, 0.45, 0.4)
	end
	if J.StageLocked(e.era) then d.Line(J.StageLine(e.era), 1, 0.33, 0.33) end
	if e.team ~= 0 then d.Line("Only " .. (e.team == 1 and "Alliance" or "Horde") .. " quests give it.", 0.8, 0.8, 0.8) end
end

-- One view of the switch. opts: name, which, list(shelves), orders, make, draw(case, entries, page), detail, load
local function createPage(host, opts, switch)
	local page, case, reader
	local reading -- the book whose text is open
	local function saved()
		local db = settings()
		db[opts.which] = db[opts.which] or {}
		return db[opts.which]
	end
	-- The text goes with the entry picked.
	local function openText() return reading and page.picked and page.picked.book.id == reading and page.picked.read and page.picked.book or nil end

	local readButton
	local function drawReadButton(d, e)
		readButton = readButton or d.Pool(function ()
			local b = J.CreateButton(d.content, "Read", 100, 24)
			-- A gray button says nothing by itself: the frame over it does.
			b.why = CreateFrame("Frame", nil, b)
			b.why:SetAllPoints(b)
			b.why:EnableMouse(true)
			J.SetTooltip(b.why, "Nobody of the view has read it yet. Its text opens here once somebody has.")
			b:SetScript("OnClick", function (self)
				local e = self.of
				local function open()
					J.Step(function ()
						reading = e.book.id
						page.DrawList()
					end)
				end
				if e.read then open() return end
				-- handed in unread: the Library's copy, which counts as read from now on
				J.Request("LIBH", { tostring(e.item) }, function (result)
					if not result or result.meta[2] ~= "ok" then
						UIErrorsFrame:AddMessage(result and J.NonEmpty(Unescape(tostring(result.meta[3] or "-"))) or "The server did not answer. Try it again.", 1, 0.1, 0.1)
						return
					end
					for _, x in ipairs(page.data and page.data.list or {}) do
						if x.book == e.book then x.read, x.done, x.handed = { time = time(), by = UnitName("player") }, true, nil end
					end
					outdate()
					if page.picked == e and host:IsVisible() then open() page.Draw() end
				end)
			end)
			return b
		end)
		local b = readButton:Get()
		b.of = e
		b:SetWidth(d.width - 4)
		d.Gap(4)
		d.Put(b, 2, 30)
		local can = e.read ~= nil or e.handed ~= nil
		J.SetEnabled(b, can)
		setShown(b.why, not can)
	end

	page = J.CreateCatalogPage(host, {
		key = KEY, part = true, saved = saved, loading = "Opening the Library...", switch = switch, itemInfo = opts.which == "leaf",
		data = {
			perView = true,
			peek = function (view) return known[opts.which .. view] end,
			outdated = function (view) local d = known[opts.which .. view] return not d or GetTime() - d.at >= 5 end,
			load = function (view, got)
				J.LoadShelves(function (all)
					if not all or #all.list == 0 then got(nil) return end
					J.LoadBooksRead(view, function (read)
						if not read then got(nil) return end
						known[opts.which .. view] = build(opts.list(all), read, view)
						got(known[opts.which .. view])
					end)
				end)
			end,
			items = function (d) return d.list end,
			report = function (d) report(d.view, d.read) end,
		},
		organize = {
			orders = opts.orders,
			keep = function (e, view) return inView(e.book, view or J.ViewFor(KEY)) end,
			count = function (e) return e.done and 1 or 0, 1 end,
			unit = function (e) return e.unit end,
		},
		search = { least = 2, match = function (e, text) return e.first and e.name:lower():find(text, 1, true) ~= nil end },
		list = {
			width = math.floor((J.frame:GetWidth() or 1220) - 24 - J.RAIL_WIDE - 12 - 296),
			draw = function () end, -- the scene has the rows' place
			sort = function (list)
				table.sort(list, function (a, b)
					if a.name ~= b.name then return a.name < b.name end
					return a.id < b.id
				end)
			end,
		},
		scene = {
			build = function (frame, p)
				local case_
				case_ = createCase(frame, opts.make, function () if p.data then opts.draw(case_, p.entries or {}, p) end end)
				case = case_
				reader = createReader(frame, function () J.Step(function () reading = nil p.DrawList() end) end)
			end,
			mode = function () return "list" end,
			draw = function (_, p)
				case.Fit()
				local entries, got = p.entries, 0
				for _, e in ipairs(p.all) do if e.done and not p.Searching() then got = got + 1 end end
				local name = "Search"
				local function look(rows) for _, row in ipairs(rows or {}) do if row.id == p.org.Row() then name = row.name end look(row.children) end end
				if not p.Searching() then look(p.tree) end
				case.name:SetText(name)
				case.count:SetText(p.Searching() and J.Number(#entries) .. " found" or got .. " of " .. #p.all .. " " .. opts.word)
				if #p.all > 0 and got == #p.all and not p.Searching() then case.count:SetTextColor(0.4, 1, 0.4) else case.count:SetTextColor(1, 1, 1) end
				opts.draw(case, entries, p)
				local book = openText()
				if book then reader.Read(book) else reader.Clear() end
				setShown(case, book == nil)
			end,
		},
		detail = {
			steady = true,
			build = function (d, p) J.CreatePanelRows(d, { page = "library", redraw = function () p.DrawDetail() end }) end,
			draw = function (d, e, extra, p) opts.detail(d, e, extra, p, drawReadButton) end,
			load = opts.load,
			start = function () if page and not openText() then reading = nil end end,
		},
		place = { get = function () return openText() and reading or nil end, set = function (book) reading = book if page.data then page.DrawList() end end },
	})
	page.case = case
	J.On("START_OVER", function () reading = nil end)
	-- What the shelves draw from changed: a book was read, or a slot filled.
	function page.Again()
		for _, d in pairs(known) do d.at = 0 end
		if host:IsVisible() then page.Refresh() end
	end
	-- Opens on a row by place, on an entry of it, with its text open when that is asked for.
	function page.Go(row, entry, text)
		page.org.SetOrder("place")
		reading = text
		page.OpenRow(row, entry)
		if page.data and host:IsVisible() then page.Draw() end -- which brings the entry
	end
	return page
end

-----------------------------------------
-- the Archive

local function whereText(e)
	local names = {}
	for i, id in ipairs(e.book.places) do
		if i > 4 then table.insert(names, "and " .. (#e.book.places - 4) .. " more places") break end
		names[i] = shelves.places[id] and shelves.places[id].name or nil
	end
	return #names > 0 and table.concat(names, ", ") or nil
end

local GAP, MARGIN = 3, 10

local function createArchive(host, switch)
	return createPage(host, {
		which = "archive", word = "read",
		list = function (all) return all.list end,
		orders = { BY_PLACE, BY_EXPANSION, BY_KIND },
		make = function (s)
			s.things = J.CreatePool(function ()
				local b = createThing(s)
				b:SetScript("OnClick", function (self) s.page.Select(self.entry) end)
				J.SetTooltip(b, function (tip, self)
					local e = self.entry
					tip:SetText(e.name, 1, 0.82, 0)
					tip:AddLine((KINDS[e.look:sub(1, 1)] or KINDS.c).one, 0.8, 0.74, 0.6)
					if e.read then tip:AddLine("Read", 0.4, 1, 0.4) else tip:AddLine("Not read yet", 1, 0.45, 0.4) end
					local where = whereText(e)
					if where then tip:AddLine(where, 0.8, 0.8, 0.8, true) end
					if J.StageLocked(e.era) then tip:AddLine(J.StageLine(e.era), 1, 0.33, 0.33) end
				end)
				return b
			end)
		end,
		draw = function (case, entries, page)
			-- the entries as shelves
			local lines, x = {}, math.huge
			for _, e in ipairs(entries) do
				local wide = lookOf(e.book).wide
				if x + wide > case.room - MARGIN then
					table.insert(lines, {})
					x = MARGIN
				end
				table.insert(lines[#lines], { e, x })
				x = x + wide + GAP
			end
			local count, offset = case.Begin()
			for i = 1, count do
				local s = case.list.rows[i]
				s.page = page
				s.things:Reset()
				for _, at in ipairs(lines[offset + i] or {}) do
					local b, e = s.things:Get(), at[1]
					b.entry = e
					b:ClearAllPoints()
					b:SetPoint("BOTTOMLEFT", s, "BOTTOMLEFT", at[2], BOARD - 1)
					b:Draw(e.book, e.read ~= nil, page.picked == e)
				end
			end
			case.list.Update(#lines, page.message)
		end,
		load = function (e, done)
			J.Request("LIBW", { "O", tostring(e.book.id) }, function (result)
				if not result then done({ failed = true }) return end
				local out, byPlace = { places = {} }, {}
				for _, r in ipairs(result.rows) do
					if r[1] == "P" then
						local p = { id = r[2], copies = r[3], yards = r[4] >= 0 and r[4] or nil, instance = r[5] > 0 and r[5] or nil, spots = {} }
						byPlace[p.id] = p
						table.insert(out.places, p)
					elseif r[1] == "S" and byPlace[r[2]] then
						table.insert(byPlace[r[2]].spots, { r[3] / 1000, r[4] / 1000 })
					end
				end
				done(out)
			end)
		end,
		detail = function (d, e, extra, _, drawReadButton)
			local kind = KINDS[e.look:sub(1, 1)] or KINDS.c
			d.Head(kind.icon, e.name, kind.one .. ", " .. e.book.pages .. (e.book.pages == 1 and " page" or " pages"))
			readLine(d, e)
			drawReadButton(d, e)
			if not d.Fold("where", "Location", extra and extra.places and J.Number(#extra.places)) then return end
			if not extra then d.Note("Loading...") return end
			if extra.failed or #extra.places == 0 then d.Note(extra.failed and "The server did not answer. Pick it again to retry." or "The Journal knows no place for it.") return end
			for _, p in ipairs(extra.places) do
				local place = shelves.places[p.id]
				local name, click, hint = place and place.name or "Another place", nil, nil
				if p.instance then
					hint, click = "Click to open its map.", function () J.OpenInstance(p.instance, { tab = "map", boss = false, trash = false }) end
				elseif hasMap(p.id) and #p.spots > 0 then
					hint, click = "Click to see it on Exploration.", function ()
						if #p.spots == 1 then
							J.OpenExploreSpot(p.id, { x = p.spots[1][1], y = p.spots[1][2], name = e.name, icon = kind.icon, place = name })
						else
							J.OpenExploreSpot(p.id, { name = e.name, ground = p.spots })
						end
					end
				end
				d.Row({ icon = place and (J.NameIcon(place.name) or GROUPS[place.group] and GROUPS[place.group].icon) or kind.icon, name = name, figure = p.copies > 1 and p.copies .. " copies" or "", locked = place and J.StageLocked(place.era), click = click, tip = function (tip)
					if p.yards then tip:AddLine(p.yards < 30 and "The nearest is right beside you." or "The nearest is about " .. J.Number(p.yards) .. " yards from you.", 0.7, 0.7, 0.7, true) end
					if place and J.StageLocked(place.era) then tip:AddLine(J.StageLine(place.era), 1, 0.33, 0.33, true) end
					if hint then tip:AddLine(hint, 0.6, 0.8, 1, true) end
				end })
			end
		end,
	}, switch)
end

-----------------------------------------
-- the Loose Leaf

local function createLeaf(host, switch)
	local page
	local open = {} -- [item] = what is open under Sources
	J.On("START_OVER", function () open = {} end)

	-- A slot: a click puts the paper in from the bags or the bank, or takes it out. It is read before it is put away.
	local everRead = {}
	local function move(e)
		local slot = e.slot
		if e.record then
			if not e.read then UIErrorsFrame:AddMessage(e.handed and "Press Read: the Library kept a copy." or "A quest needs it. Right-click it in your bags to read it, and it counts.", 1, 0.82, 0) end
			return
		end
		if not slot or not slot.kept and not slot.carried then return end
		if not slot.kept and not everRead[e.book.id] then UIErrorsFrame:AddMessage("Read it first: right-click it in your bags.", 1, 0.1, 0.1) return end
		J.Request(slot.kept and "LIBT" or "LIBP", { tostring(e.item) }, function (result, err)
			if result and result.meta[2] == "ok" then
				PlaySound("igBackPackCoinSelect")
			else
				local why = result and J.NonEmpty(Unescape(tostring(result.meta[3] or "-")))
				UIErrorsFrame:AddMessage(why or ("That didn't work" .. (err and (" (" .. err .. ")") or "") .. "."), 1, 0.1, 0.1)
			end
			outdate()
			if e.shared then J.RefreshTrophies(nil, true) end
			page.Again()
		end)
	end
	-- Dropped here: the server takes it from the bags itself, so it goes back there first.
	local function dropOn(e)
		local kind, item = GetCursorInfo()
		if kind ~= "item" then return end
		if item ~= e.item then UIErrorsFrame:AddMessage("That isn't what belongs in this slot.", 1, 0.1, 0.1) return end
		ClearCursor()
		if e.record then move(e) elseif e.slot and not e.slot.kept then e.slot.carried = true move(e) end
	end
	local function stateOf(e)
		if e.record then return e.read and "read" or (e.handed or e.slot and e.slot.carried) and "have" or nil end
		return e.slot and (e.slot.kept and "in" or e.slot.carried and "have") or nil
	end
	-- What a record's slot says, and what is left to do.
	local function recordText(e)
		if e.read then return "Recorded", "|cff40ff40Recorded.|r A quest takes it back, so reading it is enough." end
		if e.handed then return "Handed in, not read yet", "|cffffd200Handed in" .. (e.handed ~= "-" and " by " .. e.handed or "") .. ", not read yet.|r The Library kept a copy: press Read, and it counts." end
		if e.slot and e.slot.carried then return "You have it, not read yet", "|cffffd200Not read yet.|r You have it: right-click it in your bags before you hand it in." end
		return "Missing", "|cffffd200Missing.|r A quest takes it back, so reading it once is enough."
	end
	local function keptText(e)
		local day = e.slot.at > 0 and J.FormatDate(e.slot.at)
		return "Kept" .. (e.slot.by and (" by " .. e.slot.by) or "") .. (day and (" on " .. day) or "") .. "."
	end
	local function slotTip(tip, e)
		if e.record then
			tip:AddLine((select(2, recordText(e))), 0.6, 0.6, 0.6, true)
		elseif e.slot and e.slot.kept then
			tip:AddLine("Click to take it out into your bags.", 0.6, 0.6, 0.6, true)
		elseif e.slot and e.slot.carried then
			tip:AddLine(everRead[e.book.id] and "Click to put it in its slot. It stays there for the whole account." or "Read it first: right-click it in your bags.", 0.6, 0.6, 0.6, true)
		else
			tip:AddLine("One in your bags or your bank can be kept here for the whole account.", 0.6, 0.6, 0.6, true)
		end
	end

	page = createPage(host, {
		which = "leaf", word = "filled",
		list = function (all)
			J.LoadBooksRead("E", function (read) if read then everRead = read end end)
			return all.leaves
		end,
		orders = { BY_PLACE, BY_EXPANSION, BY_SOURCE },
		make = function (s)
			s.cells = J.CreatePool(function ()
				local b = J.CreateShelfCell(s)
				b:SetScript("OnClick", function (self)
					if IsModifiedClick() and J.HandleItemClick(self.entry.item, self.entry.name, self.entry.quality) then return end
					s.page.Select(self.entry)
				end)
				b:SetScript("OnReceiveDrag", function (self) dropOn(self.entry) end)
				J.SetTooltip(b, function (tip, self)
					local e = self.entry
					tip:SetText(e.name, J.QualityColor(e.quality))
					if e.record then
						local r, g, b = 1, 0.45, 0.4
						if e.read then r, g, b = 0.4, 1, 0.4 elseif stateOf(e) then r, g, b = 1, 0.82, 0 end
						tip:AddLine((recordText(e)), r, g, b)
					elseif e.slot and e.slot.kept then tip:AddLine(keptText(e), 0.4, 1, 0.4) elseif e.slot and e.slot.carried then tip:AddLine("You have it.", 1, 0.82, 0) else tip:AddLine("Missing", 1, 0.45, 0.4) end
					if e.read then tip:AddLine("Read", 0.4, 1, 0.4) end
					local where = whereText(e)
					if where then tip:AddLine(where, 0.8, 0.8, 0.8, true) end
					if J.StageLocked(e.era) then tip:AddLine(J.StageLine(e.era), 1, 0.33, 0.33) end
				end)
				return b
			end)
		end,
		draw = function (case, entries, p)
			local across = math.max(1, math.floor((case.room - 8) / J.SHELF_CELL_WIDTH))
			local step = (case.room - 8) / across
			local rows = math.ceil(#entries / across)
			local count, offset = case.Begin()
			for i = 1, count do
				local s = case.list.rows[i]
				s.page = p
				s.cells:Reset()
				for n = 1, across do
					local e = entries[(offset + i - 1) * across + n]
					if e then
						local b = s.cells:Get()
						b.entry = e
						b:ClearAllPoints()
						b:SetPoint("TOPLEFT", s, "TOPLEFT", 4 + (n - 1) * step + (step - J.SHELF_CELL_WIDTH + 4) / 2, -4)
						b:Look({ icon = J.ItemIcon(e.item), state = stateOf(e), quality = e.quality, name = e.name, bright = stateOf(e) ~= nil, locked = J.StageLocked(e.era), picked = p.picked == e })
					end
				end
			end
			case.list.Update(rows, p.message)
		end,
		-- The quests that hand it out are the server's own answer: the shared lookup tells them of collectibles alone.
		load = function (e, done)
			local out = {}
			local function ready() if out.near and out.quests and out.links then done(out) end end
			-- the page that shares its slot
			if e.shared then J.LoadCollectionLinks(function () out.links = true ready() end) else out.links = true end
			J.LoadSourcesNear("I", e.item, function (list)
				out.near = list or {}
				ready()
			end)
			J.Request("LIBW", { "I", tostring(e.item) }, function (result)
				out.quests = {}
				for i, r in ipairs(result and result.rows or {}) do
					if r[1] == "Q" then
						local place = shelves.places[r[7]]
						table.insert(out.quests, { kind = "Q", index = 100000 + i, quest = r[2], level = r[3], faction = r[4], races = r[5], classes = r[6], name = Unescape(tostring(r[8])), giver = "", where = place and place.name or "", how = 3, chance = 0, reqState = 0 })
					end
				end
				ready()
			end)
		end,
		detail = function (d, e, extra, _, drawReadButton)
			local state
			if e.record then state = select(2, recordText(e)) elseif e.slot and e.slot.kept then state = "|cff40ff40In its slot.|r " .. keptText(e) elseif e.slot and e.slot.carried then state = "|cffffd200Missing.|r You have one: click the slot to keep it." else state = "|cffffd200Missing.|r" end
			local r, g, b = J.QualityColor(e.quality)
			d.SlotHead({ item = e.item, state = stateOf(e), name = e.name, color = { r, g, b }, text = state, tip = function (tip) slotTip(tip, e) end, click = function ()
				if GetCursorInfo() == "item" then dropOn(e) elseif not (IsModifiedClick() and J.HandleItemClick(e.item, e.name, e.quality)) then move(e) end
			end, drop = function () dropOn(e) end })
			readLine(d, e)
			drawReadButton(d, e)
			local link = e.shared and extra and J.CollectionLink(e.item)
			if link and J.KINDS[link.kind] then d.Row({ icon = J.ItemIcon(e.item), name = "Also on " .. J.KINDS[link.kind].name, action = "Open", desc = "The same slot on both pages.", click = link.open, tip = link.tip }) end
			if not d.Fold("get", "Sources") then return end
			if not extra then d.Note("Loading...") return end
			local list, had = {}, {}
			for _, s in ipairs(extra.near) do
				if s.kind == "Q" then had[s.quest] = true end
				table.insert(list, s)
			end
			for _, s in ipairs(extra.quests) do if not had[s.quest] then table.insert(list, s) end end
			open[e.item] = open[e.item] or {}
			if d.Sources(J.GroupSources(list, "I", e.item), open[e.item]) == 0 then d.Note("No source found.") end
		end,
	}, switch)
	J.On("COLLECTION_OWNED", function () if not host:IsVisible() then outdate() page.Again() end end)
	J.On("BAGS", function () if host:IsVisible() then J.Debounce("tofu-library-slots", 0.6, function () if host:IsVisible() then outdate() page.Again() end end) end end)
	return page
end

-----------------------------------------
-- the tab

local tab
local function buildTab(panel)
	local hosts, pages = {}, {}
	for _, which in ipairs({ "archive", "leaf" }) do
		hosts[which] = CreateFrame("Frame", nil, panel)
		hosts[which]:SetAllPoints(panel)
		hosts[which]:Hide()
	end
	local both = { pages = pages }
	local switch = {
		choices = {
			{ "archive", "Archive", "What is read where it stands: books, scrolls, plaques, gravestones, and posters." },
			{ "leaf", "Loose Leaf", "Letters, notes, and books that you find or are given. What you can keep goes in a slot for the whole account, and what a quest takes back counts once you have read it." },
		},
		now = viewShown,
		pick = function (which)
			if viewShown() == which then return end
			J.Step(function () both.Show(which) end)
		end,
	}
	function both.Show(which)
		settings().loose = which == "leaf" or nil
		J.UpdateFilterButton()
		both.Open()
	end
	function both.Open()
		local which = viewShown()
		for key, host in pairs(hosts) do setShown(host, key == which) end
		if not pages[which] then
			pages[which] = (which == "leaf" and createLeaf or createArchive)(hosts[which], switch)
		else
			pages[which].Open()
		end
	end
	-- What another page asked for: J.libraryTarget = { book } or { place }.
	function both.Target()
		local target = J.libraryTarget
		J.libraryTarget = nil
		if not target then return end
		J.LoadShelves(function (all)
			if not all then return end
			local function rowOf(b, place) for _, p in ipairs(b.places) do if p == place then return true end end end
			local list = { archive = all.list, leaf = all.leaves }
			for _, which in ipairs({ "archive", "leaf" }) do
				for _, b in ipairs(list[which]) do
					if target.book and b.id == target.book then
						local place = b.places[1]
						both.Show(which)
						pages[which].Go(place or ANYWHERE, (b.item and "i" .. b.item or b.id) .. "@" .. (place or 0), b.id)
						return
					elseif target.place and rowOf(b, target.place) then
						both.Show(which)
						pages[which].Go(target.place)
						return
					end
				end
			end
		end)
	end
	J.On("LIBRARY_TARGET", function () if panel:IsVisible() then both.Target() end end)
	J.On("BOOK_FOUND", function () if panel:IsVisible() then J.Debounce("tofu-library", 1.0, function () if panel:IsVisible() and pages[viewShown()] then pages[viewShown()].Again() end end) end end)

	J.RegisterPlace(KEY, {
		get = function ()
			local which = hosts.leaf:IsShown() and "leaf" or "archive"
			local p = pages[which] and pages[which].place.get()
			if p then p.which = which end
			return p
		end,
		same = function (a, b) return a.which == b.which and pages[a.which].place.same(a, b) end,
		set = function (p)
			both.Show(p.which or "archive")
			pages[viewShown()].place.set(p)
		end,
	})
	return both
end

-- Opens the Library on a place's shelf.
function J.OpenShelf(place)
	J.RememberPlace(KEY)
	J.libraryTarget = { place = place }
	J.OpenSection(KEY)
	J.Fire("LIBRARY_TARGET")
end

Journal.TofuTab(KEY, {
	enabled = true,
	icon = "Interface\\Icons\\INV_Misc_Book_09",
	build = function (panel)
		tab = buildTab(panel)
		J.libraryTab = tab -- for tools/library_test.lua
	end,
	onShow = function ()
		if not tab then return end
		tab.Open()
		tab.Target()
	end,
})
