-- The Journal's core: the one 3D model viewer. Split from Widgets.lua by purpose; the list of core files is in claude/cj/core.md, What core owns.

local J = Journal

-- Creature previews. A 3.3.5 model frame shows a creature only once the client has it cached,
-- and SetCreature never asks the server for one it lacks, so one it hasn't met (a mount or pet
-- you don't own, a boss you never saw) stayed blank. The server sends the creature's record on
-- request (R), and the creature is set again until the frame reports a model file (GetModel). It is framed in the same call that gets the file.
-- A model with a camera in its own file goes back to neutral while the client copies that camera, which comes some frames later when the file has to load (ModelView.lua). It is held at alpha 0 until the view is back: from the start where the fit knows of the camera, and from the copy on for every other viewer (a weapon, the player, a creature the fit lacks).
-- A locked one keeps its colours under a dim light, with a padlock in the corner; one of GHOSTS, see-through and dark already, keeps the full light.
local MODEL_LIGHT = { 1, 0, 0, -0.707, -0.707, 0.7, 1.0, 1.0, 1.0, 0.8, 1.0, 1.0, 0.8 }
local MODEL_DIM = { 1, 0, 0, -0.707, -0.707, 0.3, 1.0, 1.0, 1.0, 0.3, 1.0, 1.0, 0.8 }
local GHOSTS = { [29767] = true } -- Swift Spectral Gryphon
local MODEL_RETRY = 0.1
local MODEL_WAIT = 12 -- seconds until a creature is given up on
local HOLD_MAX = 1 -- seconds: a model whose camera copy is not reported shows after this

local function modelLoaded(model)
	local file = model.GetModel and model:GetModel()
	return type(file) == "string" and file ~= ""
end

-- Creatures whose record was asked for this session: the client keeps it from then on.
local recordAsked = {}

local function askRecord(entry)
	if recordAsked[entry] or not J.Has(J.HELLO_MODELS) then return end
	recordAsked[entry] = true
	J.Request("R", { tostring(entry) })
end

-- The line in the middle of a viewer that has nothing to draw yet; nil clears it. Only viewers of J.CreateModelView have one.
local function setStatus(model, text)
	if model.status then model.status:SetText(text or "") end
end

local holder = CreateFrame("Frame")
holder:Hide()
holder.held = {}

local function release(model)
	if not holder.held[model] then return end
	holder.held[model] = nil
	model.held = nil
	model:SetAlpha(model.alpha or 1)
end

local function hold(model)
	model.held = true
	model.holdAlpha(model, 0)
	holder.held[model] = { left = HOLD_MAX }
	holder:Show()
end

holder:SetScript("OnUpdate", function (self, elapsed)
	for model, wait in pairs(self.held) do
		wait.left = wait.left - elapsed
		if model.copied and model.mvView then
			-- The copy is over by now: the view goes back on in the frame that shows the model.
			ModelViewLib.Frame(model, model.mvEntry, model.mvStart, model.mvOwn)
			release(model)
		elseif wait.left <= 0 then
			-- Not held again at the next framing of the same model.
			model.copied = true
			release(model)
		end
	end
	if not next(self.held) then self:Hide() end
end)

local function frameCreature(model)
	ModelViewLib.Frame(model, model.shownEntry)
	-- A camera of the file's own (the fit's seventh value) that the client has yet to copy.
	if model.mvFit and model.mvFit[7] and not model.copied then hold(model) end
	if model.SetLight then model:SetLight(unpack(model.locked and not GHOSTS[model.shownEntry] and MODEL_DIM or MODEL_LIGHT)) end
	setStatus(model, nil)
end

local modelLoader = CreateFrame("Frame")
modelLoader:Hide()
modelLoader.pending = {}
modelLoader.wait = 0
modelLoader.since = 0
modelLoader:SetScript("OnUpdate", function (self, elapsed)
	self.wait = self.wait - elapsed
	self.since = self.since + elapsed
	if self.wait > 0 then return end
	local since = self.since
	self.wait, self.since = MODEL_RETRY, 0
	for model in pairs(self.pending) do
		if not model:IsVisible() or not model.shownEntry then
			self.pending[model] = nil
		elseif modelLoaded(model) then
			frameCreature(model)
			self.pending[model] = nil
		else
			model.waited = model.waited + since
			if model.waited > MODEL_WAIT then
				self.pending[model] = nil
				setStatus(model, "No preview available")
			else
				model:SetCreature(model.shownEntry)
				if modelLoaded(model) then
					frameCreature(model)
					self.pending[model] = nil
				end
			end
		end
	end
	if not next(self.pending) then self:Hide() end
end)

-- The padlock sits on a layer a level above the model (a sibling: the model draws over its own
-- regions' children), re-pinned on every call in case the window is re-levelled.
local function modelLock(model)
	local layer = model.lockLayer
	if not layer then
		layer = CreateFrame("Frame", nil, model:GetParent())
		layer:SetAllPoints(model)
		layer:EnableMouse(false)
		layer.icon = layer:CreateTexture(nil, "OVERLAY")
		layer.icon:SetTexture(J.LOCK_TEXTURE)
		layer.icon:SetTexCoord(0, 0.71875, 0, 0.875)
		layer.icon:SetSize(23, 28)
		layer.icon:SetPoint("TOPRIGHT", layer, "TOPRIGHT", -10, -10)
		model:HookScript("OnHide", function () layer:Hide() end)
		model.lockLayer = layer
	end
	layer:SetFrameLevel(model:GetFrameLevel() + 1)
	return layer
end

-- The one model viewer of the Journal: every page that shows a 3D model makes it here, places it itself, and fills it with J.ShowCreature or J.ShowPlayer. A DressUpModel, because the 3.3.5 client draws a creature built from a player race's body white in a PlayerModel.
-- Drag turns, right-drag moves, the wheel zooms, a middle click resets (ModelView.lua); the same as buttons at the bottom left while the mouse is over it. Every model shown starts whole in its frame, whatever was done to the one before. Never put one inside a scroll frame: the client draws it in the wrong place.
-- opts: a kind of J.MODEL_KINDS by its name, or a table: wheel = false leaves the wheel to the page; backdrop = false for a page with a background of its own; keepBackdrop = true leaves it up while the model is hidden, for a page that shows something else there; buttons = false: none over it; raise = n puts it n levels above parent, with its backdrop, for a model that lies over cards.
local VIEW_FACING = 0.5
local VIEW_TURN = 2.5 -- radians a second, while a turn button is held
local VIEW_BUTTON = 20
local VIEW_BUTTONS = {
	{ tip = "Turn left", up = "Interface\\Buttons\\UI-RotationLeft-Button-Up", down = "Interface\\Buttons\\UI-RotationLeft-Button-Down", turn = -1 },
	{ tip = "Turn right", up = "Interface\\Buttons\\UI-RotationRight-Button-Up", down = "Interface\\Buttons\\UI-RotationRight-Button-Down", turn = 1 },
	{ tip = "Zoom out", up = "Interface\\Buttons\\UI-MinusButton-Up", down = "Interface\\Buttons\\UI-MinusButton-Down", zoom = -1 },
	{ tip = "Zoom in", up = "Interface\\Buttons\\UI-PlusButton-Up", down = "Interface\\Buttons\\UI-PlusButton-Down", zoom = 1 },
	{ tip = "Reset", up = "Interface\\PaperDollInfoFrame\\UI-GearManager-Undo", down = "Interface\\PaperDollInfoFrame\\UI-GearManager-Undo", reset = true },
}

local function viewButtons(model, over)
	local bar = CreateFrame("Frame", nil, over)
	bar:SetSize(#VIEW_BUTTONS * (VIEW_BUTTON + 2), VIEW_BUTTON)
	bar:SetPoint("BOTTOMLEFT", over, "BOTTOMLEFT", 5, 5)
	bar:Hide()
	bar.buttons = {}
	for i, spec in ipairs(VIEW_BUTTONS) do
		local b = CreateFrame("Button", nil, bar)
		b:SetSize(VIEW_BUTTON, VIEW_BUTTON)
		b:SetPoint("LEFT", bar, "LEFT", (i - 1) * (VIEW_BUTTON + 2), 0)
		b:SetNormalTexture(spec.up)
		b:SetPushedTexture(spec.down)
		b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
		J.SetTooltip(b, spec.reset and ("Reset\n" .. ModelViewLib.HINT) or spec.tip)
		if spec.turn then
			b:SetScript("OnMouseDown", function () bar.turning = spec.turn end)
			b:SetScript("OnMouseUp", function () bar.turning = nil end)
		else
			b:SetScript("OnClick", function ()
				if spec.reset then ModelViewLib.Reset(model) else ModelViewLib.Zoom(model, spec.zoom) end
			end)
		end
		bar.buttons[i] = b
	end
	-- One more button after them, for a page's own: tip(tooltip) and click(). b:SetIcon(texture) says what it shows, nil hides it.
	function bar:Add(tip, click)
		local b = CreateFrame("Button", nil, self)
		b:SetSize(VIEW_BUTTON, VIEW_BUTTON)
		b:SetPoint("LEFT", self, "LEFT", #self.buttons * (VIEW_BUTTON + 2), 0)
		b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
		b:SetScript("OnClick", click)
		J.SetTooltip(b, tip)
		function b:SetIcon(texture)
			if texture then
				self:SetNormalTexture(texture)
				self:SetPushedTexture(texture)
			end
			J.SetShown(self, texture ~= nil)
			if GameTooltip:IsOwned(self) then if texture then self:GetScript("OnEnter")(self) else GameTooltip:Hide() end end
		end
		table.insert(self.buttons, b)
		self:SetWidth(#self.buttons * (VIEW_BUTTON + 2))
		return b
	end
	-- Asked every frame, because the buttons lie over the model and take its OnLeave.
	bar:SetScript("OnUpdate", function (self, elapsed)
		if self.turning and IsMouseButtonDown("LeftButton") then
			ModelViewLib.Turn(model, self.turning * VIEW_TURN * elapsed)
			return
		end
		self.turning = nil
		if not model:IsMouseOver() then self:Hide() end
	end)
	bar:SetScript("OnHide", function (self) self.turning = nil end)
	return bar
end

-- The kinds a page picks from by name; J.Derive(J.MODEL_KINDS.item, { ... }) for a variation of one.
J.MODEL_KINDS = {
	panel = {},                              -- at the top of a detail panel
	item = { keepBackdrop = true },          -- a page that shows an icon in its place for what has no model
	card = { wheel = false, raise = 20 },    -- over a card of a page that scrolls
	map = { buttons = false },               -- a page with buttons of its own for turning and zooming
	scene = { backdrop = false },            -- before a picture of the page's own
	stand = { wheel = false, still = true }, -- one of many on a page: only looked at, a click and the wheel go to what it stands on
}

function J.CreateModelView(parent, opts)
	opts = type(opts) == "string" and assert(J.MODEL_KINDS[opts], opts) or opts or {}
	local model = CreateFrame("DressUpModel", nil, parent)
	model.kind = opts
	if opts.raise then model:SetFrameLevel(parent:GetFrameLevel() + opts.raise + 1) end
	-- A page's own alpha waits while the model is held unseen.
	model.holdAlpha = model.SetAlpha
	function model:SetAlpha(alpha)
		self.alpha = alpha
		if not self.held then self:holdAlpha(alpha) end
	end
	model:SetScript("OnHide", function (self)
		release(self)
		self.shownEntry = nil
		self.over:Hide()
		if self.backdrop and not opts.keepBackdrop then self.backdrop:Hide() end
	end)
	ModelViewLib.Wire(model, VIEW_FACING)
	-- A facing of exactly 0 marks the client copying the camera; an ordinary draw has the view's facing.
	model:HookScript("OnUpdateModel", function (self)
		if self:GetFacing() ~= 0 then return end
		self.copied = true
		if self.mvView then hold(self) end
	end)
	if opts.wheel == false then model:EnableMouseWheel(false) end
	if opts.still then model:EnableMouse(false) end

	if opts.backdrop ~= false then
		local host = parent
		if opts.raise then
			host = CreateFrame("Frame", nil, parent)
			host:SetAllPoints(model)
			host:SetFrameLevel(parent:GetFrameLevel() + opts.raise)
		end
		local bg = host:CreateTexture(nil, "BACKGROUND", nil, 1)
		bg:SetAllPoints(model)
		bg:SetTexture("Interface\\LFGFrame\\UI-LFG-BACKGROUND-QUESTPAPER")
		-- the paper without its torn dark border, which looks like a gap at the frame's edge
		bg:SetTexCoord(16 / 512, 304 / 512, 16 / 256, 242 / 256)
		bg:SetVertexColor(0.35, 0.32, 0.3)
		model.backdrop = opts.raise and host or bg
	end

	-- A sibling a level above the model, which draws over its own children.
	local over = CreateFrame("Frame", nil, parent)
	over:SetAllPoints(model)
	over:EnableMouse(false)
	over:SetFrameLevel(model:GetFrameLevel() + 1)
	model.over = over
	model.status = over:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	model.status:SetPoint("CENTER", over, "CENTER", 0, 0)
	model.bar = viewButtons(model, over)

	-- Asked, not told by OnEnter, which a page may use for a tooltip of its own.
	over:SetScript("OnUpdate", function (self)
		if opts.buttons == false or model.bar:IsShown() or not model.mvEntry or GetMouseFocus() ~= model then return end
		self:SetFrameLevel(model:GetFrameLevel() + 1)
		model.bar:Show()
	end)
	model:SetScript("OnShow", function (self)
		self.over:Show()
		if self.backdrop then self.backdrop:Show() end
		if self.playerKey then J.ShowPlayer(self, self.playerKey, self.dress, self.playerFacing) end
	end)
	return model
end

-- A frame that ever showed the player keeps him for good: the client dresses every model loaded there after it as him, his helm, shoulders, and tabard hung on a sword (Wow.exe 0x5989E0 reads what SetUnit wrote at 0x5977F3, and neither SetModel nor ClearModel clears it). So a weapon (J.ShowWeapon) has a viewer of its own over the page's, model.single, and nothing else is ever loaded in that. Made at the first use, and shown by the page's viewer as long as model.weapon is set.
function J.SingleView(model)
	local own = model.single
	if not own then
		own = J.CreateModelView(model:GetParent(), J.Derive(model.kind, { backdrop = false }))
		own:SetAllPoints(model)
		own:Hide()
		own:HookScript("OnHide", function (self) self.shownWeapon = nil end)
		model.single = own
		model:HookScript("OnHide", function () own:Hide() end)
		model:HookScript("OnShow", function (self) if self.weapon then J.ShowWeapon(self, self.weapon) end end)
	end
	own:SetFrameLevel(model:GetFrameLevel() + 1)
	own.over:SetFrameLevel(model:GetFrameLevel() + 2)
	return own
end

-- Takes away the weapon that lies over a viewer (J.ShowWeapon), because it shows something else now.
function J.HideWeapon(model)
	model.weapon = nil
	if model.single then model.single:Hide() end
end

-- Shows the player's own character. key names what it is shown for; dress(model), when given, changes what it wears after each load; facing is another start angle than the usual.
function J.ShowPlayer(model, key, dress, facing)
	J.HideWeapon(model)
	model.playerKey, model.dress, model.playerFacing = key, dress, facing
	model.shownEntry = nil
	modelLoader.pending[model] = nil
	setStatus(model, nil)
	if model.lockLayer then model.lockLayer:Hide() end
	-- A hidden one loads when it shows (OnShow).
	if not model:IsVisible() then return end
	release(model)
	ModelViewLib.BeforeLoad(model)
	model:SetUnit("player")
	if dress then dress(model) end
	model:SetLight(unpack(MODEL_LIGHT))
	ModelViewLib.Frame(model, key, facing)
end

-- Shows a creature in a model viewer (J.CreateModelView); locked dims it and adds the padlock. Entry nil or 0 clears it.
function J.ShowCreature(model, entry, locked)
	J.HideWeapon(model)
	model.playerKey = nil
	-- Events refresh a page whose window is closed. The frame's OnShow comes back for it.
	if not model:IsVisible() then
		model.shownEntry = nil
		modelLoader.pending[model] = nil
		return
	end
	locked = locked and true or false
	if locked or model.lockLayer then J.SetShown(modelLock(model), locked and entry and entry ~= 0) end
	if not entry or entry == 0 then
		release(model)
		ModelViewLib.BeforeLoad(model)
		model:ClearModel()
		setStatus(model, nil)
		model.shownEntry = nil
		modelLoader.pending[model] = nil
		return
	end
	local relight = model.locked ~= locked
	model.locked = locked
	if model.shownEntry ~= entry then
		model.shownEntry = entry
		model.waited, model.copied = 0, false
		release(model)
		ModelViewLib.BeforeLoad(model)
		model:ClearModel()
		model:SetCreature(entry)
	elseif not relight then
		return
	end
	if modelLoaded(model) then
		frameCreature(model)
	else
		askRecord(entry)
		setStatus(model, "Loading...")
		if not next(modelLoader.pending) then modelLoader.wait, modelLoader.since = MODEL_RETRY, 0 end
		modelLoader.pending[model] = true
		modelLoader:Show()
	end
end

-- TryOn has no way to name a hand. A second one-hand weapon, and any two-hander with Titan's Grip, goes where the client's own "next hand" says, one value for all model frames that turns around at each use (Wow.exe 0x5980D0, the value at 0xACF548), so the off hand's weapon often took the main hand's place. A shield sets the value back to the main hand. From there the off hand's weapon, put on as often as it takes to end in the left hand, and then the main hand's come out right whatever the two are. tools/model_view_test.lua has the client's rules.
local HAND_RESET = 2362 -- Worn Wooden Shield; put on and taken off again, never seen
local OFF_TRIES = { INVTYPE_WEAPON = 3, INVTYPE_2HWEAPON = 2 }
local function dressHands(m, main, off)
	for _ = 1, OFF_TRIES[select(9, GetItemInfo(off))] or 1 do m:TryOn("item:" .. off) end
	m:TryOn("item:" .. main)
end

-- An armor stand: J.CreateStand(parent, kind) makes one, J.MakeStand(model) makes one of a detail panel's viewer. model.Wear(key, items, own, main, off) shows the player's character in the items (a list of IDs) and nothing else, or over its own gear with own. main and off are what it holds in each hand, given together, not in items, and never with own. key names what it stands for: another one starts the view over. Items the client doesn't know yet are asked for; call it again at ITEM_INFO.
function J.MakeStand(model)
	function model.Wear(key, items, own, main, off)
		local worn = key .. (own and "+" or "=")
		local function add(id)
			local known = GetItemInfo(id)
			if not known then J.QueryItem(id) end
			worn = worn .. ":" .. id .. (known and "" or "?")
			return known
		end
		for _, id in ipairs(items) do add(id) end
		-- The off hand waits until the client knows all three, because it puts on an unknown item later, out of order.
		local hands = false
		if main and off then
			local a, b, c = add(main), add(off), add(HAND_RESET)
			hands = a and b and c
		end
		if model.worn == worn and model.playerKey then return end
		model.worn = worn
		J.ShowPlayer(model, "stand:" .. key, function (m)
			if hands then m:TryOn("item:" .. HAND_RESET) end
			if not own then m:Undress() end
			for _, id in ipairs(items) do m:TryOn("item:" .. id) end
			if hands then dressHands(m, main, off) elseif main and GetItemInfo(main) then m:TryOn("item:" .. main) end
		end)
	end
	return model
end
function J.CreateStand(parent, kind) return J.MakeStand(J.CreateModelView(parent, kind)) end

-- The dressing room's picture of the player's race behind a frame, 4 px in from its edges: four pieces of one 318 by 384 picture, stretched to the frame at every change of its size; crop: a frame narrower than the picture cuts its sides off instead. For a viewer of the kind "scene". Returns the function that lays it out, for a frame that got its size before.
function J.CreateDressingRoom(host, crop)
	-- The picture is 318 by 332. The two lower files are 128 high, but only their first 76 rows hold any of it.
	local SHOWN = 76 / 128
	local pieces = {}
	for i = 1, 4 do pieces[i] = host:CreateTexture(nil, "BORDER") end
	pieces[1]:SetPoint("TOPLEFT", host, "TOPLEFT", 4, -4)
	pieces[2]:SetPoint("TOPLEFT", pieces[1], "TOPRIGHT", 0, 0)
	pieces[3]:SetPoint("TOPLEFT", pieces[1], "BOTTOMLEFT", 0, 0)
	pieces[4]:SetPoint("TOPLEFT", pieces[1], "BOTTOMRIGHT", 0, 0)
	local function layout(_, w, h)
		w, h = math.max(10, (w or host:GetWidth() or 0) - 8), math.max(10, (h or host:GetHeight() or 0) - 8)
		-- What shows of the picture's width, and where that starts.
		local seen = crop and math.min(318, w * 332 / h) or 318
		local from = (318 - seen) / 2
		local a, b = math.min(w, w * (256 - from) / seen), h * 256 / 332
		for i = 1, 3, 2 do
			local low = i == 1 and 1 or SHOWN
			pieces[i]:SetTexCoord(from / 256, math.min(256, from + seen) / 256, 0, low)
			pieces[i + 1]:SetTexCoord(0, math.max(0, from + seen - 256) / 64, 0, low)
			J.SetShown(pieces[i + 1], w - a >= 0.5)
		end
		pieces[1]:SetSize(a, b)
		pieces[2]:SetSize(math.max(1, w - a), b)
		pieces[3]:SetSize(a, h - b)
		pieces[4]:SetSize(math.max(1, w - a), h - b)
	end
	host:SetScript("OnSizeChanged", layout)
	local path = DressUpTexturePath and DressUpTexturePath() or "Interface\\DressUpFrame\\DressUpBackground-Orc"
	for i = 1, 4 do pieces[i]:SetTexture(path .. i) end
	return layout
end
