-- Tofu: a weapon by itself in a 3D viewer, with nobody holding it. The client draws a weapon's own model white, because its picture comes from whoever holds it, so the client patches ship copies that name their picture and stand upright (Interface\TofuWeapons\<item>.m2; the internal repo's client-patches, step 1u, with the same list in data/weapon_models.tsv). A trial of six; the others stay in the character's hand.
--
--   J.ShowWeapon(model, item)     shows it in a viewer of J.CreateModelView; false when there is no such model, and then the page shows it another way

local J = Journal

J.WEAPON_MODELS = { [19019] = true, [17182] = true, [18816] = true, [18608] = true, [18713] = true, [19349] = true }

-- Every copy is a ball of 1 yard with its middle MIDDLE yards over the ground, seen by a camera of its own, as the 3D maps are.
local FIT = { fit = { 0.7889, 0.7889, 0.9055, 0.9055 } }
local FACING = 0.35 -- nearly flat to the viewer
local LIGHT = { 1, 0, 0, -0.707, -0.707, 0.7, 1.0, 1.0, 1.0, 0.8, 1.0, 1.0, 0.8 }
local missing = {}

function J.ShowWeapon(model, item)
	if not J.WEAPON_MODELS[item] or missing[item] then return false end
	model.playerKey, model.shownEntry, model.worn, model.weapon = nil, nil, nil, item
	if not model.weaponWired then
		model.weaponWired = true
		model:HookScript("OnHide", function (self) self.shownWeapon = nil end)
		model:HookScript("OnShow", function (self) if self.weapon and not self.playerKey and not self.shownEntry then J.ShowWeapon(self, self.weapon) end end)
	end
	-- A hidden one loads when it shows.
	if not model:IsVisible() or model.shownWeapon == item then return true end
	ModelViewLib.BeforeLoad(model)
	-- An error, or no file name after it: this client's patch hasn't the model.
	local loaded = pcall(model.SetModel, model, "Interface\\TofuWeapons\\" .. item .. ".m2")
	if not loaded or (model:GetModel() or "") == "" then
		missing[item] = true
		return false
	end
	model.shownWeapon = item
	model.status:SetText("")
	if model.lockLayer then model.lockLayer:Hide() end
	model:SetLight(unpack(LIGHT))
	ModelViewLib.Frame(model, "weapon:" .. item, FACING, FIT)
	return true
end
