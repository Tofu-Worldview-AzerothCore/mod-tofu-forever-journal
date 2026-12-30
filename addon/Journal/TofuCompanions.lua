-- Tofu Worldview fork: the Mounts & Companions page (Character tab). Not built: it says what it is for, under a Work in Progress notice (TofuTabs.lua).

local J = Journal

Journal.TofuTab("companions", {
	enabled = true,
	icon = "Interface\\Icons\\Ability_Mount_RidingHorse",
	build = function (panel)
		J.CreatePlannedPage(panel, "Mounts & Companions", "This page will hold the mounts and companions of this character.\n\nUntil then, Stock opens the game's own mount window, and Collections lists every mount and pet.")
	end,
})
