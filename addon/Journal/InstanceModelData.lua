-- Written by tools/build_map_model.py; do not edit. An instance as a 3D model: scale and x, y, z turn a place of the world into one of the model, measured from its middle; bosses are by their place in the list of encounters, as in InstanceMapData.lua. fit is what ModelView.lua reckons with.

Journal.INSTANCE_MODELS = {
	fit = { 0.7889, 0.7889, 0.9055, 0.9055 },
	camera = 3.8000,
	[389] = { file = "Interface\\TofuMaps\\Map389.m2", scale = 0.0037619, x = -201.558, y = 83.688, z = -24.061,
		bosses = { [0] = { 0.2032, -0.1692, -0.0546 }, [1] = { -0.1625, 0.2498, 0.0202 }, [2] = { -0.6593, 0.4723, 0.0100 }, [3] = { -0.6896, 0.2346, 0.1205 } },
		ways = { { 0.7726, -0.3706, 0.0247 } } },
}
