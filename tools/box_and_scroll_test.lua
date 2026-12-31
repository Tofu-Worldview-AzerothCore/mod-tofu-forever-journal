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
	function b:SetText(s) self.text, self.cursor, self.dirty = s, #s, true end
	function b:GetCursorPosition() return self.cursor end
	function b:SetCursorPosition(n) self.cursor, self.dirty = math.max(0, math.min(n, #self.text)), true end
	function b:GetTextInsets() return 0, 0, 0, 0 end
	function b:GetFont() return "font", 12, "" end
	function b:Key(c) -- a letter typed, before the frame's update
		self.text = self.text:sub(1, self.cursor) .. c .. self.text:sub(self.cursor + 1)
		self.cursor, self.dirty = self.cursor + 1, true
	end
	function b:Shown() return self.text:sub(self.first + 1, self.first + math.floor(self.w / WIDE)) end
	function b:Update()
		self:Run("OnUpdate", 0.02)
		if not self.dirty then return end
		self.dirty = false
		local fits = math.floor(self.w / WIDE)
		if self.cursor < self.first then self.first = math.max(0, self.cursor - math.floor(fits * 0.25))
		elseif self.cursor > self.first + fits then self.first = math.max(0, self.cursor - math.floor(fits * 0.75)) end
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
local b = J.CreateEditBox(UIParent, 0)
b:SetText(NAME)
frames(b)
b:SetWidth(150)
frames(b)
check("a text set before the box had its width", b:Shown(), NAME)
check("its cursor", b.cursor, #NAME)

b = J.CreateEditBox(UIParent, 150)
b:SetText("Reins of the X-53 Touring Rocket")
frames(b)
check("a text that is too long shows its end", b:Shown():sub(-6), "Rocket")
b:SetText(NAME)
frames(b)
check("a shorter text after a longer one", b:Shown(), NAME)

b:SetText("")
frames(b)
for c in ("X-53 Turing Rocket"):gmatch(".") do b:Key(c) b:Update() end
check("letters typed one a frame", b.text, "X-53 Turing Rocket")
b:SetCursorPosition(6)
frames(b)
b:Key("o")
b:Update()
b:Key("O")
frames(b)
check("letters typed in the middle", b.text, "X-53 ToOuring Rocket")
check("the cursor after them", b.cursor, 8)
check("all of it is shown", b:Shown(), "X-53 ToOuring Rocket")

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
