-- Tofu: a weapon, a shield, or a held thing by itself in a 3D viewer, with nobody holding it. The client draws a weapon's own model white, because its picture comes from whoever holds it, so the client patches ship copies that name their picture and stand upright (Interface\TofuWeapons\<display>.m2; the internal repo's client-patches, step 1u). Which ones there are is in WeaponList.lua, made by tools/build_weapon_list.py together with the patches' own list.
--
--   J.WEAPON_MODELS[item]         the display its model is named after, or nil
--   J.ShowWeapon(model, item)     shows it in a viewer of J.CreateModelView; false when there is no such model, and then the page shows it another way

local J = Journal

J.WEAPON_MODELS = {}
local lying = {} -- [display] = true: made on its side (daggers, wands, guns, bows, and crossbows; Chris, 2026-12-31)
for item, display, flat in J.WEAPON_LIST:gmatch("(%d+):(%d+)(%-?)") do
	J.WEAPON_MODELS[tonumber(item)] = tonumber(display)
	if flat ~= "" then lying[tonumber(display)] = true end
end
J.WEAPON_LIST = nil

-- Every copy is a ball of 1 yard with its middle MIDDLE yards over the ground, seen by a camera of its own, as the 3D maps are.
-- The ball's size is 0.9055; the height is taken as less, because a weapon is a line that only touches the ball at its ends and stands upright, so it may fill the frame.
local FIT = { fit = { 0.7889, 0.7889, 0.85, 0.9055 } }
-- What lies is no higher than 0.6 of the ball (FLAT in the tool that makes them), so it gets the frame's whole width.
local FIT_LYING = { fit = { 0.7889, 0.7889, 0.54, 0.87 } }
local FACING = 0.35 -- nearly flat to the viewer
local LIGHT = { 1, 0, 0, -0.707, -0.707, 0.7, 1.0, 1.0, 1.0, 0.8, 1.0, 1.0, 0.8 }
local missing = {}

function J.ShowWeapon(model, item)
	local display = J.WEAPON_MODELS[item]
	if not display or missing[display] then return false end
	model.playerKey, model.shownEntry, model.worn, model.weapon = nil, nil, nil, item
	local own = J.SingleView(model)
	-- A hidden one loads when it shows.
	if not model:IsVisible() or own:IsShown() and own.shownWeapon == item then return true end
	-- What the page's viewer had goes; shown again, the client has just put the player back in it.
	ModelViewLib.BeforeLoad(model)
	model:ClearModel()
	model.status:SetText("")
	if model.lockLayer then model.lockLayer:Hide() end
	own:Show()
	ModelViewLib.BeforeLoad(own)
	-- An error, or no file name after it: this client's patch hasn't the model.
	local loaded = pcall(own.SetModel, own, "Interface\\TofuWeapons\\" .. display .. ".m2")
	if not loaded or (own:GetModel() or "") == "" then
		missing[display] = true
		J.HideWeapon(model)
		return false
	end
	own.shownWeapon = item
	own:SetLight(unpack(LIGHT))
	ModelViewLib.Frame(own, "weapon:" .. display, FACING, lying[display] and FIT_LYING or FIT)
	return true
end
