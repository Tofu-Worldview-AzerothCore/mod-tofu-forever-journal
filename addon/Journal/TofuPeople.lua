--[[ mod-forever-journal, Tofu Worldview fork: what the pages about other players share (Guild, Group, and Who on the Character tab, claude/cj/character.md): a table of people with a card at its right, the card alone, and what can be done with somebody. Everything here comes from the client's own functions; the Guild page adds what the server knows (TofuGuild.lua).

  J.CreatePeople(host, spec)     fills host: the table, and the card of the person picked. spec:
      columns   J.CreateOrder's columns with left and width, and text(p) = what a row says; the first is the name
      rows()    the people to list, each with a name of its own, and a message for when there are none
      before    the order without a column (J.CreateOrder)
      card(p)   the card (below); hint = what stands there while nobody is picked
      pick(p)   (optional) called when a row is clicked
      title, cardTitle   what the blue bars over the table and over the card say
  people.Draw() lists again and keeps the person picked, by name; people.Pick(name); people.picked is the name

  J.CreatePersonCard(host)       card.Show(c), or card.Show(nil, hint). c:
      name, class (file name), sub
      lines     { label, text } each; one without a text is left out
      actions   { text, run, why } each, in two columns: why, when set, grays the button and is its hover

  J.CreatePeopleTop(host, name)  the card over such a table, for what belongs to the whole list, and the frame under it for J.CreatePeople

  J.PersonColored(name, class, dim)   a name in its class's color, darker with dim

  J.PersonActions(name, o)       the actions every page has: Whisper, Invite to Group, Invite to Guild, Add Friend, Ignore. o: online, grouped, guilded (true leaves the invitation out), friend, ignored

Released under the MIT License. ]]

local J = Journal

local CARD_WIDTH, ROW = 270, 18
local GAP, TOP_HEIGHT = 8, 64 -- between the cards of a page, and the height of the one over the table
local BUTTON_WIDTH, BUTTON_GAP = 121, 4 -- two beside each other on the card

-- A name in its class's color; class is the client's file name (WARRIOR).
local function colored(name, class, dim)
	local text = J.ClassColored(name, J.CLASS_ID[class or ""])
	if not dim then return text end
	return (text:gsub("^|cff(%x%x)(%x%x)(%x%x)", function (r, g, b)
		return string.format("|cff%02x%02x%02x", math.floor(tonumber(r, 16) * 0.65), math.floor(tonumber(g, 16) * 0.65), math.floor(tonumber(b, 16) * 0.65))
	end))
end
J.PersonColored = colored

-- The file name of a class from the name the client shows, which is all a friend's entry has.
local files
function J.ClassFileOf(name)
	if not files then
		files = {}
		for _, names in ipairs({ LOCALIZED_CLASS_NAMES_MALE or {}, LOCALIZED_CLASS_NAMES_FEMALE or {} }) do
			for file, text in pairs(names) do files[text] = file end
		end
	end
	return files[name or ""]
end

local function me() return (UnitName("player")) end

local function isIgnored(name)
	for i = 1, GetNumIgnores() or 0 do if GetIgnoreName(i) == name then return true end end
	return false
end

function J.PersonActions(name, o)
	if name == me() then return {} end
	local offline = not o.online and name .. " is offline." or nil
	local out = { { text = "Whisper", why = offline, run = function () ChatFrame_SendTell(name) end } }
	if not o.grouped then
		local grouped = (GetNumRaidMembers() or 0) > 0 or (GetNumPartyMembers() or 0) > 0
		local leads = IsPartyLeader() or IsRaidLeader() or IsRaidOfficer()
		table.insert(out, { text = "Invite to Group", why = offline or grouped and not leads and "Only the leader of your group can invite." or nil, run = function () InviteUnit(name) end })
	end
	if not o.guilded and IsInGuild() then
		table.insert(out, { text = "Invite to Guild", why = offline or not CanGuildInvite() and "Your guild rank can't invite." or nil, run = function () GuildInvite(name) end })
	end
	local friend = o.friend
	if friend == nil then friend = GetFriendInfo(name) ~= nil end
	if not friend then table.insert(out, { text = "Add Friend", run = function () AddFriend(name) end }) end
	if not o.ignored and not isIgnored(name) then
		table.insert(out, { text = "Ignore", run = function () J.Confirm("Ignore " .. name .. "?\n\nYou no longer see what they say, and they can't invite you.", "Ignore", function () AddIgnore(name) end) end })
	end
	return out
end

-----------------------------------------
-- the card

function J.CreatePersonCard(host)
	local card = {}
	local title = host:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -12)
	title:SetPoint("RIGHT", host, "RIGHT", -12, 0)
	title:SetHeight(18)
	title:SetJustifyH("LEFT")
	local sub = host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	sub:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -32)
	sub:SetPoint("RIGHT", host, "RIGHT", -12, 0)
	sub:SetHeight(12)
	sub:SetJustifyH("LEFT")
	local hint = host:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	hint:SetPoint("TOP", host, "TOP", 0, -60)
	hint:SetWidth(CARD_WIDTH - 50)
	local lines = J.CreatePool(function ()
		local l = CreateFrame("Frame", nil, host)
		l.label = l:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		l.label:SetPoint("TOPLEFT", l, "TOPLEFT", 0, 0)
		l.text = l:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		l.text:SetPoint("TOPLEFT", l, "TOPLEFT", 0, -13)
		l.text:SetWidth(CARD_WIDTH - 24)
		l.text:SetJustifyH("LEFT")
		return l
	end)
	local buttons = J.CreatePool(function ()
		local b = J.CreateButton(host, "", BUTTON_WIDTH, 22)
		if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
		b:SetScript("OnClick", function (self) if self.act then self.act.run(self) end end)
		b:SetScript("OnEnter", function (self)
			if not (self.act and self.act.why) then return end
			GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			GameTooltip:SetText(self.act.why, 1, 1, 1, 1, true)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		return b
	end)
	card.buttons = buttons
	function card.Show(c, text)
		lines:Reset()
		buttons:Reset()
		J.SetShown(hint, c == nil)
		hint:SetText(text or "")
		title:SetText(c and colored(c.name, c.class) or "")
		sub:SetText(c and c.sub or "")
		if not c then return end
		local y = 54
		for _, line in ipairs(c.lines or {}) do
			if line[2] and line[2] ~= "" then
				local l = lines:Get()
				l:ClearAllPoints()
				l:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -y)
				l.label:SetText(line[1])
				l.text:SetText(line[2])
				local height = 13 + math.max(12, l.text:GetStringHeight() or 12)
				l:SetSize(CARD_WIDTH - 24, height)
				y = y + height + 6
			end
		end
		y = y + 4
		for i, a in ipairs(c.actions or {}) do
			local b = buttons:Get()
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", host, "TOPLEFT", 12 + (i - 1) % 2 * (BUTTON_WIDTH + BUTTON_GAP), -y - math.floor((i - 1) / 2) * (22 + BUTTON_GAP))
			b:SetText(a.text)
			b.act = a
			J.SetEnabled(b, not a.why)
		end
	end
	return card
end

-- The two frames of such a page: the card's at the right, and all that is left of it. With names both are cards under blue bars, else plain panes (Group, whose left side is cards of its own).
function J.CreatePeopleFrames(host, name, cardName)
	local make = name and J.CreateTitledCard or J.CreateInset
	local right = make(host, cardName)
	right:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
	right:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
	right:SetWidth(CARD_WIDTH)
	local left = make(host, name)
	left:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
	left:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", name and -GAP or -6, 0)
	return left, right
end

function J.CreatePeopleTop(host, name)
	local top = J.CreateTitledCard(host, name)
	top:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
	top:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
	top:SetHeight(TOP_HEIGHT)
	local below = CreateFrame("Frame", nil, host)
	below:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -GAP)
	below:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
	return top, below
end

-----------------------------------------
-- the table

function J.CreatePeople(host, spec)
	local people = { rows = {} }
	local leftCard, rightCard = J.CreatePeopleFrames(host, spec.title, spec.cardTitle)
	local left = leftCard.body
	people.card = J.CreatePersonCard(rightCard.body)
	local order = J.CreateOrder(spec.columns)
	people.order = order
	local list
	local draw
	local heads = J.CreateColumnHeads(left, order, function ()
		people.Draw()
		list.Top()
	end)
	heads:SetPoint("TOPLEFT", left, "TOPLEFT", 8, -4)
	heads:SetPoint("TOPRIGHT", left, "TOPRIGHT", -28, -4)
	local message

	local function showCard()
		local p
		for _, q in ipairs(people.rows) do if q.name == people.picked then p = q end end
		if not p then people.picked = nil end
		people.card.Show(p and spec.card(p), spec.hint)
	end

	list = J.CreateList(left, ROW, function (row)
		row.cells = {}
		for i, c in ipairs(spec.columns) do
			local t = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			t:SetPoint("LEFT", row, "LEFT", c.left, 0)
			t:SetSize(c.width, 12)
			t:SetJustifyH("LEFT")
			row.cells[i] = t
		end
		row.selected = J.CreateSelected(row)
		J.CreateHighlight(row)
		row:SetScript("OnClick", function (self)
			if not self.person then return end
			PlaySound("igMainMenuOptionCheckBoxOn")
			J.Step(function ()
				people.picked = self.person.name
				draw()
				showCard()
				if spec.pick then spec.pick(self.person) end
			end)
		end)
	end, function () draw() end, { x = 8, y = 24, pad = 32, box = { 4, -24, -28, 6 } })

	draw = function ()
		local count, offset = list.Begin()
		for i = 1, count do
			local row, p = list.rows[i], people.rows[offset + i]
			row.person = p
			J.SetShown(row, p ~= nil)
			if p then
				for k, c in ipairs(spec.columns) do
					local text = tostring(c.text(p) or "")
					row.cells[k]:SetText(p.online == false and "|cff808080" .. text .. "|r" or text)
				end
				J.SetShown(row.selected, p.name == people.picked)
			end
		end
		list.Update(#people.rows, #people.rows == 0 and message or nil)
	end

	function people.Draw()
		local rows
		rows, message = spec.rows()
		people.rows = order.Sort(rows, spec.before or function (a, b) return a.name < b.name end)
		draw()
		showCard()
	end
	J.On("START_OVER", function () people.picked = nil end)
	function people.Pick(name)
		people.picked = name
		people.Draw()
	end
	return people
end
