-- mod-forever-journal: lore of GM Island (zone 876).
-- Generated from data/lore/*.json by tools/build_lore_sql.py; edit the JSON, not this file.

DELETE FROM `mod_forever_journal_lore_trigger` WHERE `Entry` BETWEEN 876000 AND 876999;
DELETE FROM `mod_forever_journal_lore` WHERE `ID` BETWEEN 876000 AND 876999;

INSERT INTO `mod_forever_journal_lore` (`ID`, `Zone`, `Kind`, `SortOrder`, `Faction`, `Races`, `Classes`, `Era`, `Title`, `Body`, `Sources`) VALUES
(876000, 876, 0, 1, 0, 0, 0, 0, 'GM Island', 'A green rock with a stone back, far out in the Veiled Sea, northwest of anything an honest chart shows. The Coinwhistle family found it, named it the Gilded Moorings, and told nobody who couldn''t pay.\n\nThe dockhands had no time for a name that long. They painted "G.M." on every crate and piling, and the initials outlived the name.\n\nGoblin gold paid for it, the Kirin Tor warded it, and the Tofu Worldview guild made it a home. Alliance and Horde eat at the same table here, and the only blades drawn between them are for a friendly duel.', 'Tofu Worldview lore, approved by Chris 2026-12-30: the name Gilded Moorings, the Coinwhistles, the Kirin Tor, and the guild; area 876 flags (sanctuary, rest zone)'),
(876001, 876, 1, 1, 0, 0, 0, 0, 'Tofu Manor', 'Half guild hall and half fortress, with a lighthouse on top. The Tofu Worldview guild raised it in the middle of the island and has not stopped filling it since: an inn upstairs, trainers and counters below, a wine cellar, and dinner on the porch.\n\nKreemo keeps the beds warm and Hilda Stoutladle keeps the bellies full. Invitations are rare enough that Kiki Pilton brags about hers.', 'npc 900079 gossip; spawns of tofu_2026_11_23_05_gm_island_spawns; Tofu Worldview lore, approved by Chris 2026-12-30'),
(876002, 876, 1, 2, 0, 0, 0, 0, 'The Fishing Dock', 'The last of the old moorings. The Coinwhistles'' clients once tied up here at night, with heavy chests and no names. Now there is a mailbox, a guild vault, and a line in the water.\n\nMarlin Brackwater teaches fishing beside it, and Mae Hearthfield cooks what comes up. Somewhere off the shore lies a pool where people throw coins for luck, and other people fish them out again.', 'npcs 900028, 900026 places and lines; gameobject 900000 Wishing Pool; Tofu Worldview lore, approved by Chris 2026-12-30'),
(876300, 876, 2, 1, 0, 0, 0, 0, 'Guard-Captain Doran Violetmere', 'A battle-mage of the Kirin Tor, sent from Dalaran to see to the island''s wards. The posting was meant to be short. He commands the manor''s guards to this day, and answers to the Tofu.\n\nHe takes his duty seriously and his dinner on the porch, across the table from Kiki Pilton, who has questions about everything on the island. Listen long enough and he answers some of them.', 'npc 900067 gossip and lines; npc 900079 lines; Tofu Worldview lore, approved by Chris 2026-12-30'),
(876301, 876, 2, 2, 0, 0, 0, 0, 'Guard-Lieutenant Selise Ashmere', 'She came with the Captain and the wards, and stayed with both. Officially she guards his meetings with Miss Pilton, from a seated position, with a mug and a turkey leg.\n\nAny report can wait until the meeting is over, she says. If something is on fire, she would like to be told quietly.', 'npc 900089 gossip; Tofu Worldview lore, approved by Chris 2026-12-30'),
(876302, 876, 2, 3, 0, 0, 0, 0, 'Gizzlo Coinwhistle', 'The family''s banker. Gizzlo sells bonds of the Kirin Tor, the Steamwheedle Cartel, and the Venture Company from one counter, and he sleeps a little worse after each.\n\nHe also lends gold, mints doubloons too big for an ordinary purse, and sells club memberships to people who break their armor often. He never forgets a loan.', 'npc 900080 gossip (mod-tofu-exchange); Tofu Worldview lore, approved by Chris 2026-12-30'),
(876303, 876, 2, 4, 0, 0, 0, 0, 'Meezlo Coinwhistle', 'Gizzlo keeps the ledgers, and Meezlo keeps the customers. She sells boxes with a surprise inside, books with a lifetime of trade secrets, and no refunds.\n\nBy her own count, half her cousins are thieves and the other half are bankers, which is the same trade with better hats. If something odd happens on the island, she has a rumor about it.', 'npc 900084 gossip'),
(876304, 876, 2, 5, 0, 0, 0, 0, 'Frizzmo Coinwhistle', 'The Coinwhistle with the hammer. Frizzmo runs the family''s auctions, open to Alliance and Horde alike, and the house takes its cut of every sale.\n\nHe has no small talk for anyone who isn''t bidding. His relatives are happy to talk about him instead, since a full auction house brings customers to their counters too.', 'npc 900081 (auctioneer without gossip); Tofu Worldview lore, approved by Chris 2026-12-30'),
(876400, 876, 3, 1, 0, 0, 0, 0, 'The Gilded Moorings', 'Every goblin port has two things a rich client dislikes: a crowd, and a clerk who writes things down. The Coinwhistles wanted a harbor with neither. They found it past the edge of the charts and called it the Gilded Moorings.\n\nShips tied up after dark. Their owners banked their gold, answered no questions, and sailed before dawn. Most of the crates are long gone, but the letters painted on them are what everyone calls the island today.', 'Tofu Worldview lore, approved by Chris 2026-12-30'),
(876401, 876, 3, 2, 0, 0, 0, 0, 'The Kirin Tor''s Stake', 'A vault that rich needed better locks than goblins make, so the Coinwhistles went to Dalaran with an offer. They would find buyers for the city''s treasury notes. In return, the Kirin Tor would ward the island and hide it from mapmakers.\n\nBoth sides kept the bargain. Gizzlo still sells the notes, and the guards sent with the wards still walk the halls. The hiding worked so well that the island had no map of its own until its new owners drew one.', 'Kirin Tor Treasury Note, item 900011 on; Tofu Worldview lore, approved by Chris 2026-12-30'),
(876402, 876, 3, 3, 0, 0, 0, 0, 'The Landing of the Guild', 'The Tofu Worldview guild came ashore with Alliance and Horde in the same boats. The Coinwhistles counted heads, counted purses, and decided that neighbors might pay better than secrets. The manor went up on the grass, and the family kept its counters inside.\n\nOthers followed, among them the Tofu Challengers, who swear to do everything the hard way. Registrar Alden Quillfeather writes every guild on the island into one ledger.', 'npc 900031 services; Tofu Worldview lore, approved by Chris 2026-12-30');

INSERT INTO `mod_forever_journal_lore_trigger` (`Entry`, `Type`, `Value`, `Area`) VALUES
(876000, 1, 876, ''),
(876001, 2, 900003, ''),
(876001, 2, 900079, ''),
(876002, 2, 900028, ''),
(876002, 2, 900026, ''),
(876300, 2, 900067, ''),
(876301, 2, 900089, ''),
(876302, 2, 900080, ''),
(876303, 2, 900084, ''),
(876304, 2, 900080, ''),
(876304, 2, 900084, ''),
(876400, 2, 900080, ''),
(876400, 2, 900084, ''),
(876401, 2, 900067, ''),
(876401, 2, 900089, ''),
(876402, 2, 900031, ''),
(876402, 2, 900032, '');
