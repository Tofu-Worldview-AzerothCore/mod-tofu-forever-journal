-- What tools/layout_test.py adds to the stand-in for the game in tools/addon_smoke_test.lua: where every frame and text really is, and how wide a text is in the game's own font. AUDIT(step) then prints a line for every text that leaves its place.
-- The widths of the characters 32 to 126 of FRIZQT__.TTF, the font of nearly all of the Journal's texts, in thousandths of its size.
local WIDTHS = { 261, 426, 640, 640, 556, 738, 852, 426, 322, 325, 640, 640, 257, 393, 257, 430, 640, 640, 640, 640, 640, 640, 640, 640, 640, 640, 257, 257, 521, 640, 521, 532, 889, 767, 633, 670, 743, 550, 469, 793, 791, 304, 290, 657, 552, 1003, 788, 856, 577, 855, 633, 580, 538, 752, 655, 1002, 722, 638, 654, 333, 374, 328, 521, 521, 521, 545, 588, 521, 624, 582, 333, 619, 589, 256, 254, 528, 252, 926, 593, 631, 627, 625, 349, 467, 347, 589, 568, 833, 552, 561, 517, 333, 521, 333, 695 }
-- The client rounds letters to whole pixels, which makes them wider than the font says: measured on a screenshot of the Character Stats page (2026-12-27).
local function rounding(size) return size <= 10 and 1.16 or 1.08 end
local function TW(text, size)
	local sum = 0
	text = text:gsub("[\194-\244][\128-\191]*", "o")
	for i = 1, #text do sum = sum + (WIDTHS[text:byte(i) - 31] or 500) end
	return sum * size / 1000 * rounding(size)
end
do
	local LONGEST = 40 -- letters: how long the names of quests, items, and achievements get
	local SHORTER = { Tester = 12, Zhaal = 12, Grimm = 12, Grimtusk = 12, Brannoc = 12, TEST = 20 } -- characters and accounts of the tests
	-- The client tells a text's width a little smaller than it draws it, so a name in a box of its own measured width can still wrap (Exploration's Azeroth panel, 2026-12-30). How much is not known exactly; what the addon measures is this part of what is drawn here.
	local TOLD = 0.95
	local gen, busy = 0, {}
	local PX = { TOPLEFT = { 0, 0 }, TOP = { 0.5, 0 }, TOPRIGHT = { 1, 0 }, LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 }, RIGHT = { 1, 0.5 }, BOTTOMLEFT = { 0, 1 }, BOTTOM = { 0.5, 1 }, BOTTOMRIGHT = { 1, 1 } }
	local rg = rawget
	local function plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1")) end
	local function sizeOf(o)
		local f = rg(o, "__font") or ""
		return rg(o, "__fsize") or (f:find("Huge") and 20 or f:find("Large") and 16 or f:find("Small") and 10 or 12)
	end
	-- A line's width: its letters and its icons.
	local function lineWidth(o, line)
		local icons = 0
		line = line:gsub("|T(.-)|t", function (t) icons = icons + (tonumber(t:match(":%d+:(%d+)")) or tonumber(t:match(":(%d+)")) or 12) return "" end)
		return TW(line, sizeOf(o)) + icons
	end
	local function measure(o, width, part)
		local widest, count = 0, 0
		for line in (plain(o.__text) .. "\n"):gmatch("(.-)\n") do
			local w = lineWidth(o, line) * (part or 1)
			widest = math.max(widest, w)
			count = count + (width and width > 0 and math.max(1, math.ceil(w / width * 1.05 - 0.05)) or 1)
		end
		return widest, count
	end
	-- { left, top, right, bottom } from the window's top left, or nil for a frame nothing places.
	local function rect(o)
		if rg(o, "__rg") == gen then return o.__r end
		if o == UIParent or o == WorldFrame then return { 0, 0, 1600, 900 } end
		if busy[o] then return nil end
		busy[o] = true
		local par, isText = rg(o, "__parent"), o.__kind == "FontString"
		local x, y, scroll = {}, {}, rg(o, "__scrollOf")
		if scroll then
			local r = rect(scroll)
			if r then x[0], y[0], x[1] = r[1], r[2] - (rg(scroll, "__vscroll") or 0), r[3] - 4 end
		else
			for _, p in pairs(rg(o, "__pts") or {}) do
				local r = rect(p[2])
				if r then
					local a, b = PX[p[1]], PX[p[3]]
					x[a[1]] = r[1] + (r[3] - r[1]) * b[1] + p[4]
					y[a[2]] = r[2] + (r[4] - r[2]) * b[2] - p[5]
				end
			end
		end
		busy[o] = nil
		local w, h = rg(o, "__sw"), rg(o, "__sh")
		if w == 0 then w = nil end
		if h == 0 then h = nil end
		if x[0] and x[1] then w = x[1] - x[0] end
		if y[0] and y[1] then h = y[1] - y[0] end
		o.__bound = w ~= nil
		if isText then
			local count
			o.__need, count = measure(o, w)
			local line = sizeOf(o) * 1.2
			-- held by its top and both sides, without a width of its own, the client gives it one line (Talent Sets, 2026-12-30)
			o.__flat = x[0] and x[1] and not rg(o, "__sw") and not h and not (y[0] and y[1]) or nil
			-- a height of its own holds only so many lines, and the client cuts the rest
			local holds = h and math.max(1, math.floor((h + 2) / (sizeOf(o) * 1.12))) or nil
			o.__lines, o.__holds, o.__one = count, holds, holds == 1 or nil
			if holds then count = math.min(count, holds) end
			o.__tall = count * line
			w, h = w or o.__need, h or o.__tall
		else
			w, h = w or 0, h or 0
		end
		local l = x[0] or x[1] and x[1] - w or x[0.5] and x[0.5] - w / 2
		local t = y[0] or y[1] and y[1] - h or y[0.5] and y[0.5] - h / 2
		if rg(o, "__label") and not (l and t) then
			local r = rect(par)
			if r then l, t = (r[1] + r[3]) / 2 - w / 2, (r[2] + r[4]) / 2 - h / 2 end
		end
		if not (l and t) then return nil end
		o.__r, o.__rg = { l, t, l + w, t + h }, gen
		return o.__r
	end

	function methods:SetPoint(point, to, rel, a, b)
		self.__point = { point, to, rel, a, b }
		self.__points = (rg(self, "__points") or 0) + 1
		if type(to) == "number" then to, rel, a, b = nil, nil, to, rel
		elseif type(rel) == "number" then rel, a, b = nil, rel, a end
		if type(to) == "string" then to = _G[to] end
		self.__pts = rg(self, "__pts") or {}
		self.__pts[point] = { point, to or rg(self, "__parent") or UIParent, rel or point, a or 0, b or 0 }
		gen = gen + 1
	end
	function methods:SetAllPoints(to)
		self:ClearAllPoints()
		self:SetPoint("TOPLEFT", to, "TOPLEFT", 0, 0)
		self:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", 0, 0)
	end
	function methods:ClearAllPoints() self.__pts = {} self.__points = 0 gen = gen + 1 end
	local setText = methods.SetText
	function methods:SetText(t) gen = gen + 1 return setText(self, t) end
	function methods:SetWidth(w) self.__width, self.__sw = w, w gen = gen + 1 end
	function methods:SetHeight(h) self.__height, self.__sh = h, h gen = gen + 1 end
	function methods:SetSize(w, h) self:SetWidth(w) self:SetHeight(h) end
	function methods:GetWidth() local r = rect(self) return r and r[3] > r[1] and r[3] - r[1] or rg(self, "__sw") or self.__width end
	function methods:GetHeight() local r = rect(self) return r and r[4] > r[2] and r[4] - r[2] or rg(self, "__sh") or self.__height end
	function methods:SetScrollChild(c) c.__scrollOf = self gen = gen + 1 end
	function methods:SetVerticalScroll(v) self.__vscroll = v gen = gen + 1 end
	function methods:SetFont(_, s) self.__fsize = s gen = gen + 1 end
	-- The client does nothing when a text already has that font object, even when SetFont gave it another size since (CSimpleFontable::SetFontObject; a sentence cut on Quests, 2026-12-31).
	function methods:SetFontObject(f)
		if type(f) == "string" then f = _G[f] end
		if f ~= nil and f == (rg(self, "__fobj") or _G[rg(self, "__font") or ""]) then return end
		self.__fobj = f
		if type(f) == "table" and not rg(f, "GetFont") then
			for k, v in pairs(_G) do if v == f and type(k) == "string" and k:find("Font") then local size = sizeOf({ __font = k }) f.GetFont = function () return "Fonts\\FRIZQT__.TTF", size end end end
		end
		for k, v in pairs(_G) do if v == f and type(k) == "string" and k:find("Font") then self.__font, self.__fsize = k, nil end end
		gen = gen + 1
	end
	function methods:GetStringWidth() return (measure(self)) * TOLD end
	-- How many lines the client says a text has, and the height of those.
	local function told(o)
		local r = rect(o)
		local _, count = measure(o, r and rg(o, "__bound") and r[3] - r[1] or nil, TOLD)
		return rg(o, "__holds") and math.min(count, o.__holds) or count
	end
	function methods:GetStringHeight() self.__fitted = told(self) return self.__fitted * sizeOf(self) * 1.2 end
	-- A frame that hides what is under it.
	function methods:SetFrameStrata() self.__cover = true end
	function methods:SetBackdropColor(_, _, _, a) if (a or 1) > 0.5 and type(rg(self, "__backdrop")) == "table" and self.__backdrop.bgFile then self.__cover = true end end
	-- Where a text was made: the calls in the addon's files, the innermost first.
	local function madeAt()
		local out = {}
		for l in debug.traceback("", 3):gmatch("addon/Journal/([%w]+%.lua:%d+)") do if #out < 3 then table.insert(out, l) end end
		return table.concat(out, "<")
	end
	function methods:CreateFontString(_, _, font)
		local o = newObject("FontString", nil, self)
		o.__font, o.__made = type(font) == "string" and font or "", madeAt()
		return o
	end
	function methods:GetFontString()
		if not rg(self, "__fs") then
			local o = newObject("FontString", nil, self)
			o.__label, o.__font, o.__made = true, "GameFontNormal", "button " .. (self.__text or "")
			self.__fs = o
		end
		if self.__text and self.__text ~= "" then self.__fs.__text = self.__text end
		return self.__fs
	end

	-- Names the server or the game sends, which can be longer than those the tests use.
	local names = {}
	local function note(s) if type(s) == "string" and #s >= 3 and #s < LONGEST and s:find("%a%a%a") then names[s] = true end end
	local wrapped
	local function wrap()
		if wrapped or not Journal or not Journal.Unescape then return end
		wrapped = true
		local un = Journal.Unescape
		Journal.Unescape = function (...) local s = un(...) note(s) return s end
		for _, fn in ipairs({ "GetItemInfo", "GetSpellInfo" }) do
			local old = _G[fn]
			if old then _G[fn] = function (...) local out = { old(...) } note(out[1]) return table.unpack(out, 1, 11) end end
		end
	end
	-- How much wider the text could get.
	local growth
	function growth(o)
		local text, best = plain(o.__text):gsub("|T.-|t", ""), 0
		for name in pairs(names) do
			if text:find(name, 1, true) then best = math.max(best, ((SHORTER[name] or LONGEST) - #name) * 0.56 * sizeOf(o) * rounding(sizeOf(o))) end
		end
		-- what stands after another text moves with it
		for _, at in pairs(rg(o, "__pts") or {}) do
			if at[2].__kind == "FontString" and at[3]:find("RIGHT") and not at[2].__bound then best = best + growth(at[2]) end
		end
		return best
	end

	local seen = {}
	local function say(kind, step, o, more, key)
		key = kind .. o.__made .. (key or "") .. plain(o.__text):gsub("[%d,]", ""):sub(1, 24)
		if seen[key] then return end
		seen[key] = true
		print(string.format("@@%s\t%s\t%s\t%s\t%s", kind, o.__made, step, more, plain(o.__text):gsub("|T.-|t", "[icon]"):gsub("\n", "/"):sub(1, 90)))
	end
	-- What a text must stay in: a card, a scroll area, or the window; and whether it stands on a cover over the page.
	local function placeOf(o)
		local p, place, over, window = rg(o, "__parent"), nil, nil, false
		while p do
			if not place and (rg(p, "__scrollOf") or p == Journal.frame or type(rg(p, "__backdrop")) == "table" or rg(o, "__label")) then place = p end
			if not over and (rg(p, "box") or rg(p, "__cover")) then over = p end
			if p == Journal.frame then window = true end
			p = rg(p, "__parent")
		end
		return place, over, window
	end
	local looked
	function methods:SetJustifyH(side) self.__side = side end
	-- From where to where a line's letters reach: a text with a width of its own fills only a part of it. more: how much longer it could get.
	local function ink(o, r, more)
		local w = r[3] - r[1]
		if not o.__bound then
			local pts = rg(o, "__pts") or {}
			if pts.RIGHT or pts.TOPRIGHT or pts.BOTTOMRIGHT then return r[1] - more, r[3] end
			if pts.CENTER or pts.TOP or pts.BOTTOM or rg(o, "__label") then return r[1] - more / 2, r[3] + more / 2 end
			return r[1], r[3] + more
		end
		local need = math.min(w, o.__need + more)
		local side = rg(o, "__side") or "CENTER"
		if side == "LEFT" then return r[1], r[1] + need elseif side == "RIGHT" then return r[3] - need, r[3] end
		return (r[1] + r[3] - need) / 2, (r[1] + r[3] + need) / 2
	end
	-- The part of a text its scroll areas show, or nil.
	local function shownPart(o, r)
		local l, right = ink(o, r, 0)
		local t, b = r[2], r[2] + o.__tall
		local p = rg(o, "__parent")
		while p do
			local view = rg(p, "__scrollOf") and rect(p.__scrollOf)
			if view and view[4] > view[2] then
				t, b = math.max(t, view[2]), math.min(b, view[4])
				if b - t < 4 then return nil end
			end
			p = rg(p, "__parent")
		end
		return l, t, right, b
	end
	function AUDIT(step)
		wrap()
		if looked == gen then return end
		looked = gen
		if not Journal or not Journal.frame then return end
		local list = {}
		for _, o in ipairs(allFrames) do
			if o.__kind == "FontString" and rg(o, "__made") and (o.__text or "") ~= "" and o:IsVisible() then
				local r = rect(o)
				local place, over, window = placeOf(o)
				local file = o.__made:match("(%w+%.lua)[^<]*$") or o.__made
				SEEN = SEEN or {}
				if window and r then SEEN[file] = (SEEN[file] or 0) + 1 elseif window then say("LOST", step, o, "") end
				local l, t, right, b
				if r and window then l, t, right, b = shownPart(o, r) end
				if l then table.insert(list, { o = o, l = l, t = t, r = right, b = b, place = place, box = place and rect(place), over = over, rect = r }) end
			end
		end
		for _, a in ipairs(list) do
			local o = a.o
			-- drawn on more lines than its page made room for: only the measuring is off
			o.__more = o.__bound and not o.__holds and rg(o, "__fitted") and o.__lines > o.__fitted or nil
			if o.__more then say("MORE", step, o, string.format("%d lines, room for %d", o.__lines, o.__fitted)) end
			if o.__flat and o.__lines > select(2, plain(o.__text):gsub("\n", "")) + 1 then say("CUT", step, o, "held by its sides alone: give it a width or a height") end
			if o.__bound and o.__holds and o.__lines > o.__holds then
				-- J.FitText made it as small as it may; the whole of it is in a hover
				local p, hover = rg(o, "__parent"), rg(o, "whole") ~= nil
				while p and rg(o, "cut") and not hover do
					hover = rg(p, "__scripts") and p.__scripts.OnEnter ~= nil
					p = rg(p, "__parent")
				end
				if hover then say("SHORT", step, o, string.format("needs %.0f, has %.0f", o.__need, a.rect[3] - a.rect[1])) end
				if not hover then say("CUT", step, o, string.format("needs %.0f, has %.0f%s", o.__need, a.rect[3] - a.rect[1], rg(o, "cut") and ", and no hover" or "")) end
			end
		end
		for i, a in ipairs(list) do
			local o, box = a.o, a.box
			local most = {}
			most.l, most.r = ink(o, a.rect, growth(o))
			if box and box[3] - box[1] > 20 then
				if a.r > box[3] + 1 or a.l < box[1] - 1 then say("PAST", step, o, string.format("%.0f past the side", math.max(a.r - box[3], box[1] - a.l)))
				elseif most.r > box[3] + 1 or most.l < box[1] - 1 then say("LONG", step, o, string.format("up to %.0f past the side", math.max(most.r - box[3], box[1] - most.l))) end
				-- a wrapped text in a row of a fixed height
				local row = rg(o, "__parent")
				local extra = o.__bound and not o.__holds and not rg(o, "__fitted") and rg(row, "__sh") and not rg(row, "__scrollOf") and rg(row, "__backdrop") == nil and growth(o) or 0
				if extra > 0 then
					local line, inner = sizeOf(o) * 1.2, rect(row)
					local tall = math.ceil((o.__need + extra) / (a.rect[3] - a.rect[1]) * 1.05 - 0.05) * line
					if inner and tall > a.b - a.t and a.t + tall > inner[4] + 2 then say("LONG", step, o, string.format("up to %.0f under its row", a.t + tall - inner[4])) end
				end
				if not rg(a.place, "__scrollOf") and box[4] - box[2] > 5 and a.b > box[4] + 2 then say("BELOW", step, o, string.format("%.0f past the bottom", a.b - box[4])) end
			end
			for j, b in ipairs(list) do
				local moves = false -- b stands after a and moves with it
				for _, at in pairs(rg(b.o, "__pts") or {}) do moves = moves or at[2] == o and at[3]:find("RIGHT") ~= nil end
				if i ~= j and a.over == b.over and not moves then
					local y = math.min(a.b, b.b) - math.max(a.t, b.t)
					local x = math.min(a.r, b.r) - math.max(a.l, b.l)
					local wide = math.min(most.r, b.r) - math.max(most.l, b.l)
					if y > 4 and x > 2 then
						if i < j then say("OVER", step, o, string.format("%.0f x %.0f over '%s' (%s)%s", x, y, plain(b.o.__text):sub(1, 30):gsub("\n", "/"), b.o.__made, (o.__more or b.o.__more) and " by measuring" or ""), b.o.__made) end
					elseif y > 4 and wide > 2 then say("LONG", step, o, string.format("up to %.0f over '%s' (%s)", wide, plain(b.o.__text):sub(1, 30):gsub("\n", "/"), b.o.__made)) end
				end
			end
		end
	end
end
