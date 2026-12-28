-- Tofu: what stands in one place on the item pages of Collections, with a slot for each: copies, one faction's and the other's, what an item is upgraded into, and sets that match (Chris, 2026-12-28; claude/cj/collections.md, Chains). The test is the same thing by name, icon, and source, never only the same effect. All of a chain are on one page, and it stands where its first one does. tools/cabinet_test.lua checks the lists against tools/item_pages.tsv.
-- { name, "item item ...", slots to a row (as many as fit without it) }

local J = Journal

J.COLLECTION_CHAINS = {
	{ "Rings of the Kirin Tor", "40586 45688 48954 51560 44934 45689 48955 51558 44935 45690 48956 51559 40585 45691 48957 51557", 4 },
	{ "Barov Peasant Caller", "14023 14022" },
	{ "Badges of the Netherwing", "32694 32695 32864" },
	{ "Deathbringer's Will", "50362 50363" },
	{ "Nibelung", "49992 50648" },
	{ "Abracadaver", "50966 51887" },
	{ "Sliver of Pure Ice", "50339 50346" },
	{ "Bulwark of Kings", "28484 28485" },
	{ "Chain of the Twisting Nether", "23564 23565" },
	{ "Mechanical Dragonlings", "4396 10576 16022" },
	{ "Recombobulators", "4381 18637" },
	{ "Titan-Forged Runes", "46081 46082 46083 46084 46085" },
	{ "Helmets of Second Sight", "31104 31105 31106 31107 31109 31110" },
	{ "Azsharite Felbane Weapons", "10696 10697 10698" },
	{ "Weapons of the Unyielding", "29108 29109" },
	{ "Skyguard's and Skywitch's Drape", "32539 32538" },
	{ "Brewmaiden Charms", "49116 49118" },
	{ "Owl Figurines", "21748 21777 24127 42413" },
	{ "Hare Figurines", "21756 42341" },
	{ "Panther Figurines", "21758 24128 35702" },
	{ "Crab Figurines", "21760 21784 24125 44063" },
	{ "Boar Figurines", "21763 24124 35694 42418" },
	{ "Serpent Figurines", "21769 24126 35700 42395" },
	{ "Foam Swords", "45061 45176 45177 45178 45179" },
	{ "Goblin Jumper Cables", "7148 18587" },
	{ "Hallowed Wands", "20397 20398 20399 20409 20410 20411 20413 20414" },
	{ "Flimsy Masks", "20391 20392 20561 20562 20563 20564 20565 20566 20567 20568 20569 20570 20571 20572 20573 20574 34000 34001 34002 34003" },
	{ "Sturdy Masks", "20583 20584 20585 20586 20587 20588 20589 20590 20592 20593 20594 20595 20597 20598" },
	{ "Keys to the Focusing Iris", "44582 44581" },
	{ "Celestial Planetarium Keys", "45796 45798" },
	{ "Darkmoon Card: Greatness", "42987 44253 44254 44255" },
}

-- [item] = its chain: { name, items = { item, ... }, row }.
J.CHAIN_OF = {}
for _, c in ipairs(J.COLLECTION_CHAINS) do
	local chain = { name = c[1], items = {}, row = c[3] }
	for id in c[2]:gmatch("%d+") do
		table.insert(chain.items, tonumber(id))
		J.CHAIN_OF[tonumber(id)] = chain
	end
end
