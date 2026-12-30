-- Tofu Worldview fork: the Report an Issue page (Server tab). Not built: it says what it is for, under a Work in Progress notice (TofuTabs.lua).

local J = Journal

Journal.TofuTab("report", {
	enabled = true,
	icon = "Interface\\Icons\\INV_Misc_Note_01",
	build = function (panel)
		J.CreatePlannedPage(panel, "Report an Issue", "This page will let you report a problem with the server. Nothing can be sent from here yet.\n\nUntil then, Stock opens the game's own Help window.")
	end,
})
