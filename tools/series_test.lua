-- Progress toward an achievement by view (addon/Journal/TofuSeries.lua, ACHP): one number for everyone, and a number for each faction (every bounty target there is now). Run: lua tools/series_test.lua addon/Journal
local dir = arg and arg[1] or "addon/Journal"
local own, rows = "H", {}
Journal = {
	IsKept = function () return false end,
	OwnFaction = function () return own end,
	Fire = function () end,
	On = function () end,
	Request = function (command, _, done) if command == "ACHP" then done({ rows = rows }) end end,
}
GetTime = function () return 0 end
assert(loadfile(dir .. "/TofuSeries.lua"))()
local S = Journal.Series
local function split(text) local out = {} for field in text:gmatch("[^,]+") do table.insert(out, field) end return out end
local function check(id, view, have, need, together)
	local h, n, _, _, _, t = S.AmountIn(id, view)
	assert(h == have and n == need and t == together, string.format("%d in %s: %s / %s, together %s", id, view, tostring(h), tostring(n), tostring(t)))
end

-- 60025: a Horde character with 12 of 58, an Alliance one with 20 of 55 (the furthest, so 55 stands for the account); 1723 has one number.
rows = { split("60025,N,55,1,12,20,3,12,1,20,3,24,12,24,55,58"), split("1723,N,100,5,37,37,1,0,0,37,1,37,0,37") }
S.LoadAmounts()
check(60025, "C", 12, 58, 12)
check(60025, "H", 12, 58, 12)
check(60025, "A", 20, 55, 24)
check(60025, "E", 20, 55, 24)
check(1723, "A", 37, 100, 37)
check(1723, "H", 0, 100, 0)
own = "A"
check(60025, "C", 12, 55, 12)
-- 870: a number each faction reaches with all its characters; the account's is the side further along, never the sum.
rows = { split("870,W,10000,1,700,3100,0,6200,0,6200,0,3100,6200,6200"), split("1561,N,1000,1,900,900,1,1000,2,1000,2,900,1000,1000") }
S.LoadAmounts()
check(870, "C", 700, 10000, 700)
check(870, "A", 3100, 10000, 3100)
check(870, "E", 6200, 10000, 6200)
local sides = S.SidesOf(870)
assert(sides.H == 6200 and sides.A == 3100 and S.SidesOf(1561) == nil and S.SidesOf(1) == nil, "both sides, only where they are sums")
print("series test OK")
