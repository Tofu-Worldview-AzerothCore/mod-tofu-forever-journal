-- Tofu Worldview fork: the progression stage of the character (mod-individual-progression), for what the game's own tooltips get wrong by it, and the pop-up that greets a new stage. Server: SRVG and STAGE (src/JournalTofuServer.cpp).
--
-- The pop-up's text is the stage's page in the Wiki, "Stage <number>: ...", so what a stage changes is written once, in the internal repo's wiki/.
--
-- J.raidStage: the stage reached, 0 to 18, nil until the server has said it. J.state is the one for padlocks, which is always the last in GM mode.

local J = Journal

local LAST_STAGE = 18
local PATCH_3_1 = 14 -- Kel'Thuzad defeated: ranged haste moves from the quiver into the shots
local AUTO_SHOT = 75

-----------------------------------------
-- tooltips

local function add(tip, head, words)
	tip:AddLine("|cffffd200" .. head .. "|r " .. words, 1, 1, 1, true)
	tip:Show()
end

-- Whether the tooltip lists something an item does while it is worn.
local function hasEquipLine(tip)
	for i = 2, tip:NumLines() do
		local line = _G[tip:GetName() .. "TextLeft" .. i]
		local words = line and line:GetText()
		if words and words:sub(1, #ITEM_SPELL_TRIGGER_ONEQUIP) == ITEM_SPELL_TRIGGER_ONEQUIP then return true end
	end
end

local function onItem(tip)
	local _, link = tip:GetItem()
	if not J.raidStage or not link then return end
	-- 1: holds arrows, a quiver. 2: holds bullets, an ammo pouch. The ammunition itself has the same family, but is no bag.
	local family = GetItemFamily(link)
	if family ~= 1 and family ~= 2 or select(9, GetItemInfo(link)) ~= "INVTYPE_BAG" or not hasEquipLine(tip) then return end
	if J.raidStage >= PATCH_3_1 then
		add(tip, "Since patch 3.1:", "no longer gives haste. The 15% is built into a hunter's shots.")
	else
		add(tip, "Until patch 3.1:", "this haste works while you use " .. (family == 1 and "a bow or crossbow" or "a gun") .. ". It ends when you defeat Kel'Thuzad.")
	end
end

local function onSpell(tip)
	local _, _, id = tip:GetSpell()
	if id == AUTO_SHOT and J.raidStage and J.raidStage < PATCH_3_1 then add(tip, "The 15% is not yet yours.", "It comes with patch 3.1, when you defeat Kel'Thuzad. Until then your haste comes from a quiver or ammo pouch.") end
end

for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
	tip:HookScript("OnTooltipSetItem", onItem)
	tip:HookScript("OnTooltipSetSpell", onSpell)
end

-----------------------------------------
-- a new stage

local popup

local function show(stage, text)
	if not popup then
		popup = J.CreateNotice("JournalStageFrame", "New Stage Unlocked", 460, "Continue", "See in the Wiki", function () J.OpenWiki("Stage " .. popup.stage .. ":") end)
		local content = popup.scroll.content
		popup.head = content:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
		popup.head:SetPoint("TOP", content, "TOP", 0, -2)
		popup.head:SetText("Congratulations!")
		popup.under = content:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		popup.under:SetPoint("TOP", popup.head, "BOTTOM", 0, -4)
		popup.writer = J.CreateWikiWriter(content)
	end
	popup.stage = stage
	popup.under:SetText(J.StageName(stage) .. " of " .. LAST_STAGE)
	popup.writer.reset()
	popup:Open(popup.writer.write(J.ParseWiki(text), 46, popup.textWidth))
	PlaySound("LEVELUPSOUND")
end

J.On("READY", function () J.LoadStagePage(0, function (_, stage) J.raidStage = stage or J.raidStage end) end)
J.On("STAGE_REACHED", function (stage)
	J.raidStage = stage
	J.SayHello() -- the padlocks go by the stage too
	J.LoadStagePage(stage, function (text) if text then J.AfterCombat("stage", function () show(stage, text) end) end end)
end)
