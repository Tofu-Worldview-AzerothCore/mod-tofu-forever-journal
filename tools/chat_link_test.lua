-- Links put into the chat (J.LinkInChat and J.HandleLinkClick in Widgets.lua) on the smoke test's stand-in for the game: with a chat box open the link goes there, without one the chat opens with it, on Achievements and Cities too (Talents and Spellbook: their own tests). Run from the repo's root: lua tools/chat_link_test.lua addon/Journal. Expected: chat link test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local f = assert(io.open("tools/addon_smoke_test.lua")) local source = f:read("*a") f:close()
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, findAll = findAll, errors = function () return errors end })
]==]

function CHECK(t)
	local J = Journal
	local box, inserted, opened, shift = false, nil, nil, true
	ChatEdit_InsertLink = function (link) if not box then return false end inserted = link return true end
	ChatFrame_OpenChat = function (text) opened = text end
	IsModifiedClick = function (what) return shift and (what == nil or what == "CHATLINK") end
	local worn
	HandleModifiedItemClick = function (link) worn = link return true end
	local function clear() inserted, opened, worn = nil, nil, nil end
	t.step("one function for every link", function ()
		J.LinkInChat("a") assert(opened == "a" and not inserted, "no box: the chat opens")
		clear() box = true J.LinkInChat("b") assert(inserted == "b" and not opened, "a box: the link goes in")
		clear() box = false J.LinkInChat(nil) J.LinkInChat("") J.LinkInChat(false) assert(not opened, "nothing to link")
		assert(J.HandleLinkClick("item:1:2") and opened == "item:1:2" and not worn, "Shift on something worn")
		assert(J.HandleLinkClick(nil) == false, "an empty slot")
		clear() shift = false assert(J.HandleLinkClick("item:1:2") and worn == "item:1:2" and not opened, "Ctrl on something worn is the game's")
		shift = true
	end)
	-- Shift-clicks what is on the page that only() picks, and counts the links that opened the chat.
	local function links(want, only)
		local out = 0
		shift = true
		for _, b in ipairs(t.findAll(function (o) return o.__scripts and o.__scripts.OnClick and o:IsVisible() and (not only or only(o)) end)) do
			clear() if b.__scripts.OnClick then pcall(b.__scripts.OnClick, b, "LeftButton") end
			if opened and opened:find(want, 1, true) then out = out + 1 end
		end
		shift = false
		return out
	end
	t.step("Achievements", function ()
		shift = false
		GetAchievementLink = function (id) return "|Hachievement:" .. id .. "|h[x]|h" end
		Journal.OpenAchievement(6) t.tick(2)
		assert(links("achievement:") > 0, "no achievement links")
	end)
	t.step("Cities: the spells Info opens under a leader", function ()
		J.OpenSection("pvpbosses", true) t.tick(2)
		local function infos() return t.findAll(function (o) return o.__kind == "Button" and o.__text == "Info" and o:IsVisible() end) end
		local n = 0
		for i = 1, #infos() do
			infos()[i].__scripts.OnClick(infos()[i])
			n = n + links("spell:", function (o) return o:GetWidth() == o:GetHeight() and rawget(o, "text") and o.text:GetText() == "" end)
			infos()[i].__scripts.OnClick(infos()[i])
		end
		assert(n > 0, "no spell of a leader links")
	end)
	if t.errors() > 0 then error(t.errors() .. " error(s)") end
	print("chat link test OK")
end

assert(load(source, "=smoke"))()
