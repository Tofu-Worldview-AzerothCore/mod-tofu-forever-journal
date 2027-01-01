-- The Journal's text box and scroll area (Widgets.lua, J.CreateEditBox and J.CreateScrollArea) against the two habits of the client that they make up for: the first letter a box shows moves only when the cursor leaves what is shown (Wow.exe 0x966710), and a scroll bar takes no value past a range that it learns late. Run: lua
local dir = arg and arg[1] or "addon/Journal"
unpack = unpack or table.unpack
local WIDE = 7 -- a letter

local function base()
	local f = { scripts = {}, w = 0, h = 0 }
	function f:SetScript(k, fn) self.scripts[k] = fn end
	function f:GetScript(k) return self.scripts[k] end
	function f:HookScript(k, fn)
		local old = self.scripts[k]
		self.scripts[k] = function (...) if old then old(...) end fn(...) end
	end
	function f:Run(k, ...) if self.scripts[k] then self.scripts[k](self, ...) end end
	function f:SetSize(w, h) self.w, self.h = w, h end
	function f:SetWidth(w) self.w = w end
	function f:SetHeight(h) self.h = h end
	function f:GetWidth() return self.w end
	function f:GetHeight() return self.h end
	function f:GetFrameLevel() return 1 end
	function f:CreateFontString()
		local t = base()
		function t:SetText(s) self.text = s end
		function t:GetStringWidth() return #(self.text or "") * WIDE end
		return t
	end
	return setmetatable(f, { __index = function (_, k) return type(k) == "string" and k:match("^%u") and function () end or nil end })
end

local function editBox()
	local b = base()
	b.text, b.cursor, b.first, b.dirty = "", 0, 0, false
	function b:GetText() return self.text end
	function b:SetText(s) -- another text goes back to the first letter (0x966580), the same text does nothing
		if s == self.text then return end
		self.text, self.cursor, self.first, self.dirty = s, #s, 0, true
	end
	function b:GetCursorPosition() return self.cursor end
	function b:SetCursorPosition(n) self.cursor, self.dirty = math.max(0, math.min(n, #self.text)), true end
	function b:GetTextInsets() return 0, 0, 0, 0 end
	function b:GetFont() return "font", 12, "" end
	function b:Key(c) -- a letter typed, before the frame's update
		self.text = self.text:sub(1, self.cursor) .. c .. self.text:sub(self.cursor + 1)
		self.cursor, self.dirty = self.cursor + 1, true
	end
	function b:Edit(from, to, new) -- what the player's keys do: letters from+1 to `to` become new, the first letter shown stays
		self.text = self.text:sub(1, from) .. new .. self.text:sub(to + 1)
		self.cursor, self.dirty = from + #new, true
	end
	function b:Shown() return self.text:sub(self.first + 1, self.first + math.floor(self.w / WIDE)) end
	function b:Update()
		self:Run("OnUpdate", 0.02)
		if not self.dirty then return end
		self.dirty = false
		local fits = math.floor(self.w / WIDE)
		if self.cursor < self.first then self.first = math.max(0, self.cursor - math.floor(fits * 0.25))
		elseif self.cursor > self.first + fits then self.first = math.max(0, self.cursor - math.floor(fits * 0.75)) end
		self.drawn = self.cursor -- where the caret is drawn this frame
		self:Run("OnCursorChanged", 0, 0, 1, 12)
	end
	return b
end

local function scrollFrame(name)
	local s, bar = base(), base()
	s.at, s.range, bar.value, bar.most = 0, 0, 0, 0
	_G[name .. "ScrollBar"] = bar
	function bar:GetMinMaxValues() return 0, self.most end
	function bar:GetValue() return self.value end
	function bar:SetValue(v)
		v = math.max(0, math.min(v, self.most))
		if v == self.value then return end -- no script without a change: how the two come apart
		self.value = v
		s:SetVerticalScroll(v)
	end
	function bar:SetMinMaxValues(_, most) self.most = most self:SetValue(self.value) end
	function s:GetName() return name end
	function s:GetVerticalScroll() return self.at end
	function s:GetVerticalScrollRange() return self.range end
	function s:SetVerticalScroll(v)
		if v == self.at then return end
		self.at = v
		bar:SetValue(v)
	end
	function s:SetScrollChild(c) self.child = c end
	function s:Update() -- the client tells the range at the next frame
		local range = math.max(0, self.child.h - self.h)
		if range ~= self.range then self.range = range self:Run("OnScrollRangeChanged", 0, range) end
	end
	function s:Wheel(delta) bar:SetValue(bar:GetValue() - delta * self.h / 2) end
	s.scripts.OnScrollRangeChanged = function (self, _, y) ScrollFrame_OnScrollRangeChanged(self, 0, y) end
	s.bar = bar
	return s
end
function ScrollFrame_OnScrollRangeChanged(self, _, y)
	local value = math.min(self.bar:GetValue(), y)
	self.bar:SetMinMaxValues(0, y)
	self.bar:SetValue(value)
end

function CreateFrame(kind, name) return kind == "EditBox" and editBox() or kind == "ScrollFrame" and scrollFrame(name) or base() end
UIParent, GameTooltip, StaticPopupDialogs = base(), base(), {}
Journal = { On = function () end, Fire = function () end }
assert(loadfile(dir .. "/Widgets.lua"))()
local J, errors = Journal, 0
local function check(what, is, want)
	if is ~= want then errors = errors + 1 print("FAIL " .. what .. ": " .. tostring(is) .. ", not " .. tostring(want)) end
end
local function frames(f, n) for _ = 1, n or 5 do f:Update() end end

local NAME = "X-53 Touring Rocket"
local LONG = "Reins of the X-53 Touring Rocket"
-- every frame, the caret is drawn where the cursor is: a caret drawn elsewhere for one frame is seen to jump
local function still(what, box, n)
	for _ = 1, n or 5 do
		local at = box.cursor
		box.drawn = nil
		box:Update()
		if box.drawn then check(what .. ": the caret drawn", box.drawn, at) end
		check(what .. ": the cursor", box.cursor, at)
	end
end

local b = J.CreateEditBox(UIParent, 0)
b:SetText(NAME)
still("a text set before the box had its width", b)
b:SetWidth(150)
still("the width arrives", b)
check("a text set before the box had its width", b:Shown(), NAME)

b = J.CreateEditBox(UIParent, 150)
b:SetText(LONG)
still("a long text", b)
check("a text that is too long shows its end", b:Shown():sub(-6), "Rocket")
b:SetText(NAME)
still("a shorter text after a longer one", b)
check("a shorter text after a longer one", b:Shown(), NAME)

b:SetText("")
frames(b)
local sets = 0
local set = b.SetText
b.SetText = function (self, s) sets = sets + 1 set(self, s) end
for c in LONG:gmatch(".") do b:Key(c) still("typing", b, 2) end
check("letters typed one a frame", b.text, LONG)
check("typing never sets the text", sets, 0)
check("typing past the edge shows the end", b:Shown():sub(-6), "Rocket")

while #b.text > #"Reins of the X-53" do
	b:Edit(b.cursor - 1, b.cursor, "")
	still("deleting", b, 2)
end
check("deleted down to what fits", b:Shown(), "Reins of the X-53")

b:SetText(LONG)
still("a long text again", b)
b:Edit(0, #b.text, "T")
still("a long text selected and typed over", b)
for c in ("abard"):gmatch(".") do b:Key(c) still("typing after it", b, 2) end
check("a long text selected and typed over", b:Shown(), "Tabard")

b:SetText(LONG)
still("a long text a third time", b)
b:SetCursorPosition(8)
still("the cursor moved into it", b)
b:Edit(8, #b.text, "")
still("its end deleted", b)
check("its end deleted", b:Shown(), "Reins of")

b:SetText(NAME)
still("a text that fits", b)
b:SetCursorPosition(6)
still("the cursor in the middle", b)
b:Edit(5, 6, "")
still("a letter deleted in the middle", b)
b:Key("o")
b:Key("O")
still("letters typed in the middle", b)
check("letters typed in the middle", b.text, "X-53 oOouring Rocket")
check("the cursor after them", b.cursor, 7)
check("all of it is shown", b:Shown(), "X-53 oOouring Rocket")

local function area()
	local s = J.CreateScrollArea(UIParent)
	s:SetSize(200, 300)
	return s
end
local s = area()
s:SetContentHeight(700)
s:SetVerticalScroll(120)
frames(s)
check("scrolled before the range was known: the area", s.at, 120)
check("and the bar", s.bar.value, 120)
s:Wheel(1)
check("the wheel brings it to the top", s.at, 0)

s = area()
s.child:SetHeight(305) -- a page that scrolls before it says how high its content is
s:SetVerticalScroll(5)
frames(s)
check("a few pixels down: the bar", s.bar.value, s.at)
s:Wheel(1)
check("a few pixels down, then the wheel", s.at, 0)

s:SetContentHeight(900)
frames(s)
s:SetVerticalScroll(600)
s:SetContentHeight(400)
frames(s)
check("content that got shorter", s.at, 100)
check("its bar", s.bar.value, 100)
s:SetContentHeight(100)
frames(s)
check("content that fits", s.at, 0)

if errors > 0 then error(errors .. " failed") end
print("box and scroll test OK")
