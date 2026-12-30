-- Tofu Worldview fork: the Pet page (Character tab). Not built: it says what it is for, under a Work in Progress notice (TofuTabs.lua).

local J = Journal

Journal.TofuTab("charpet", {
	enabled = true,
	icon = "Interface\\Icons\\Ability_Hunter_BeastCall",
	build = function (panel)
		J.CreatePlannedPage(panel, "Pet", "This page will show the pet you have out.\n\nUntil then, Stock opens the game's own pet window.")
	end,
})
