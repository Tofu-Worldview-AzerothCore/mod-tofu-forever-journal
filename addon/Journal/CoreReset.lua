-- The Journal's core: starting over (Chris, 2026-12-30). What a player sets or opens lasts while the Journal is open. When it closes, every page goes back to how a new character sees it, except for the tab and sub-tab shown last (this character's) and Viewing (one choice for all characters).
--
-- At the close, and at the login for what a crash or a logout left behind, everything saved that isn't in KEEP is dropped, and START_OVER is fired. Core's own pieces answer it for every page: search boxes, scroll areas, lists, sidebars, column heads, map viewers, and the page template. A page answers it itself, with J.On("START_OVER", ...), for what it keeps in a variable: the entry picked, the row, what is folded. It only sets its variables; the page is hidden and draws at the next opening.
--
-- A new saved value is a setting and starts over by itself. What is the player's own data (a queue, pins, a record) goes into KEEP.

local J = Journal

-- By key of JournalCharDB: true keeps all of it, a table keeps those of its fields.
local KEEP = {
	view = { section = true, lastSub = true }, -- the tab and sub-tab, and the last sub-tab of each tab
	masterView = true, -- until it is moved to JournalDB (CoreEntries.lua)
	kept = true, counts = true, acquired = true, loreRead = true, -- what the server or the player's play filled
	stats = { pins = true },
	petStats = true, -- the last stats seen of each pet, for while it is away
	spells = { plain = true, basics = true }, -- the Spellbook's Show Dividers and Hide Basic Passives (Chris, 2026-12-31)
	clicks = true, -- what each click on a unit frame casts (TofuClickCast.lua)
	tofuProfessions = { line = true, queue = true }, -- the crafting queue
	tofuEvents = { ahead = true }, -- the server's clock
}
-- The settings among JournalDB's keys, which are the whole account's.
local ACCOUNT = { "mapSolid", "mapApart", "mapHidden" }

-- Empties a table in place, because a page may hold it, and the tables in it.
local function empty(t, keep)
	for k, v in pairs(t) do
		if not (keep and keep[k]) then
			if type(v) == "table" then empty(v) else t[k] = nil end
		end
	end
end

-- fresh: at the login, before any page is built, so that what older versions left inside a page's table goes whole.
local function dropSettings(fresh)
	for k, v in pairs(JournalCharDB) do
		local keep = KEEP[k]
		if keep ~= true then
			if type(v) ~= "table" or fresh and not keep then
				JournalCharDB[k] = nil
			elseif fresh then
				for field in pairs(v) do if not keep[field] then v[field] = nil end end
			else
				empty(v, keep)
			end
		end
	end
	for _, k in ipairs(ACCOUNT) do JournalDB[k] = nil end
	-- World Events' Food starts closed (TofuWorldEvents.lua, saved).
	local events = JournalCharDB.tofuEvents
	if events then events.folds = { food = true } end
end

function J.StartOver()
	if not JournalCharDB then return end
	dropSettings(false)
	-- How many players a fight is looked at for (InstanceScaling.lua), and which creature of it is shown (Instance.lua).
	if J.ctx then J.ctx.players, J.ctx.unit = nil, nil end
	J.Fire("START_OVER")
end

-- Once: a page may be open already when a test logs in again.
local cleaned = false
J.On("LOGIN", function ()
	if cleaned or not JournalCharDB or not JournalDB then return end
	cleaned = true
	dropSettings(true)
end)
