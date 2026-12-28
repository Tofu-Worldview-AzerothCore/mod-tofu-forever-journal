-- The gray notes of the Realm Firsts and of Path of the <class> (A.LoadNotes and A.SpecialNotes in addon/Journal/TofuAccomplish.lua), from the server's ACHR rows.
-- Usage (any Lua 5.3+): lua tools/achievement_notes_test.lua
local any
any = setmetatable({}, { __index = function () return any end, __call = function () return any end })
bit = { band = function (a, b) return math.floor(a) & math.floor(b) end }
UnitFactionGroup = function () return "Horde" end
local rows, asked
Journal = setmetatable({
	Number = function (n) return (tostring(math.floor(n)):reverse():gsub("(%d%d%d)(%d)", "%1,%2"):reverse()) end,
	Request = function (cmd, _, handler) asked = cmd handler(rows and { rows = rows } or nil) end,
}, { __index = function () return any end })
setmetatable(_G, { __index = function (_, k) if type(k) == "string" and k:match("^[A-Z]") then return any end end })
assert(loadfile("addon/Journal/TofuAccomplish.lua"))()
local A = Journal.Accomplish

local done = 0
A.LoadNotes(function () done = done + 1 end) -- an older server
assert(asked == "ACHR" and done == 1 and A.SpecialNotes(457) == nil, "an older server gave notes")

rows = { { "F", 457, 1620, 32400, "W" }, { "F", 1402, 3930, 78600, "W" }, { "F", 459, 4320, 86400, "R" }, { "F", 3259, 72000, 1440000, "W" }, { "P", 60594, "Feral (Bear)", "-", "Balance+Restoration" } }
A.LoadNotes(function () done = done + 1 end)
assert(done == 2)
local function has(id, ...)
	local text = table.concat(A.SpecialNotes(id), " ")
	for _, part in ipairs({ ... }) do assert(text:find(part, 1, true), id .. ": " .. part .. " is not in: " .. text) end
	print(text)
end
has(457, "9 hours played", "took 27 hours (the first in the world)")
has(1402, "21 hours 50 minutes played", "65 hours 30 minutes")
has(459, "24 hours played", "72 hours (the first on a realm)")
has(3259, "400 hours played", "1,200 hours")
has(60594, "level 80: Feral (Bear)", "the Lich King: not yet", "arena: Balance, Restoration")
assert(A.SpecialNotes(6) == nil)
print("achievement notes test OK")
