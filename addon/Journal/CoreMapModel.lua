-- The Journal's core: an instance as a 3D model with pins, in the viewer every page uses (CoreModelViewer.lua). The models are ours, made by tools/build_map_model.py and shipped in patch-z by the client patches (Interface\TofuMaps); that tool also writes InstanceModelData.lua, which says where the bosses are in them.

local J = Journal

local FACING, TILT, ZOOM = 0.55, 85, 1.35 -- the view it starts from: tilt in ModelView's steps

-- J.CreateMapModel(parent): a viewer with ShowMap(id, pins). Every pin is { frame, { x, y, z }, true to lie over the others }: the frame is put where that point of the model is and stays there while the model is turned, tilted, moved, and zoomed. Parent the frames to the viewer's over.
function J.CreateMapModel(parent)
	local model = J.CreateModelView(parent)
	local pins, seen = {}, {}

	local function place()
		local view = model.mvView
		local width, height = (model:GetRight() or 0) - (model:GetLeft() or 0), (model:GetTop() or 0) - (model:GetBottom() or 0)
		if not view or width < 1 or height < 1 then return end
		local now = { view.zoom, view.x, view.y, view.tilt, view.facing, width, height, model.over:GetFrameLevel() }
		local same = true
		for i, value in ipairs(now) do same = same and seen[i] == value end
		if same then return end
		seen = now
		for _, pin in ipairs(pins) do
			local x, y, away = ModelViewLib.Place(model, pin[2][1], pin[2][2], pin[2][3], J.INSTANCE_MODELS.camera)
			local shown = x and math.abs(x) < width / 2 - 8 and math.abs(y) < height / 2 - 8
			J.SetShown(pin[1], shown)
			if shown then
				pin[1]:ClearAllPoints()
				pin[1]:SetPoint("CENTER", model.over, "CENTER", x, y)
				-- the nearer one lies over the farther one
				pin[1]:SetFrameLevel(now[8] + (pin[3] and 8 or math.max(1, math.min(7, math.floor(9 - away)))))
			end
		end
	end

	function model.ShowMap(id, list)
		pins, seen = list, {}
		local map = J.INSTANCE_MODELS[id]
		if not model:IsVisible() then return end
		if model.shownMap ~= id then
			model.shownMap = id
			ModelViewLib.BeforeLoad(model)
			-- an error, or no file name after it: the client has no such file
			local loaded = pcall(model.SetModel, model, map.file)
			if not loaded or (model:GetModel() or "") == "" then
				model.status:SetText("The 3D map isn't installed. Start WoW through the launcher.")
				for _, pin in ipairs(pins) do pin[1]:Hide() end
				model.shownMap = nil
				return
			end
			model.status:SetText("")
			ModelViewLib.Frame(model, "map:" .. id, FACING, { fit = J.INSTANCE_MODELS.fit, tilt = TILT, zoom = ZOOM })
		end
		place()
	end

	model:HookScript("OnHide", function () model.shownMap = nil end)
	model.over:HookScript("OnUpdate", place)
	return model
end
