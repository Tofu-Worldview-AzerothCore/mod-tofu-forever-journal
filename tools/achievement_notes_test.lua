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

rows = { { "T", 457, 28800, 14400, "L" }, { "T", 459, 28800, 28800, "L" }, { "T", 1420, 36000, 18000, "S" }, { "T", 1402, 86400, 86400, "R" }, { "T", 1463, 403200, 403200, "V" }, { "T", 1414, 27000, 0, "S" }, { "P", 60594 } }
A.LoadNotes(function () done = done + 1 end)
assert(done == 2)
local function has(id, ...)
	local text = table.concat(A.SpecialNotes(id), " ")
	for _, part in ipairs({ ... }) do assert(text:find(part, 1, true), id .. ": " .. part .. " is not in: " .. text) end
	print(text)
end
has(457, "Time limit: 8 hours played (death knights: 4 hours), from the character's first login to level 80", "Sync gives it to the others")
has(459, "Time limit: 8 hours played, from")
has(1420, "10 hours played (death knights: 5 hours)", "to 450 skill", "have 450 in the profession")
has(1402, "24 hours played, from", "killed the same boss")
has(1463, "112 hours played", "four reputations")
has(1414, "7 hours 30 minutes played (death knights: none)")
has(416, "until stage 5/18", "at any time")
has(60594, "One character", "different talent specialization")
assert(A.SpecialNotes(6) == nil)
print("achievement notes test OK")
