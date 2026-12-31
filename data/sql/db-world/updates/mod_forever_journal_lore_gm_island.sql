-- mod-forever-journal: lore of GM Island (zone 876).
-- Generated from data/lore/*.json by tools/build_lore_sql.py; edit the JSON, not this file.

DELETE FROM `mod_forever_journal_lore_trigger` WHERE `Entry` BETWEEN 876000 AND 876999;
DELETE FROM `mod_forever_journal_lore` WHERE `ID` BETWEEN 876000 AND 876999;

INSERT INTO `mod_forever_journal_lore` (`ID`, `Zone`, `Kind`, `SortOrder`, `Faction`, `Races`, `Classes`, `Era`, `Title`, `Body`, `Sources`) VALUES
(876000, 876, 0, 1, 0, 0, 0, 0, 'GM Island', 'A green rock with a stone back, far out in the Veiled Sea, northwest of anything an honest chart shows. The Coinwhistle family found it, named it the Gilded Moorings, and bought the silence of everyone who had seen it.\n\nThe dockhands had no time for a name that long. They painted "G.M." on every crate and piling, and the initials outlived the name.\n\nGoblins own it, mages guard it, and the guilds who pay for the privilege call it home. Alliance and Horde eat at the same table here.', 'area 876 flags (sanctuary, rest zone); Tofu Worldview lore, approved by Chris 2026-12-31'),
(876001, 876, 1, 1, 0, 0, 0, 0, 'The Manor', 'Half counting house and half fortress, with a lighthouse on top. The Coinwhistles run everything they own from the top floor, and rent out the rest.\n\nBelow are an inn, the trainers, the counters, and a wine cellar, open to every client guild. The black anvil and the moonwell are working copies, ordered from very discreet craftsmen.', 'spawns of tofu_2026_11_23_05_gm_island_spawns and tofu_2026_12_31_03_coinwhistle_household; Tofu Worldview lore, approved by Chris 2026-12-31'),
(876002, 876, 1, 2, 0, 0, 0, 0, 'The Fishing Dock', 'No ferry stops here and no zeppelin ever will. The dock opens for special shipments alone, on the word of the Warden-Captain or a Coinwhistle.\n\nEveryone else arrives by Pocket Portal. Between shipments, Marlin Brackwater teaches fishing off the planks, and Mae Hearthfield cooks the catch at a fire up the hill.', 'npcs 900154, 900028, 900026 places and lines; Tofu Worldview lore, approved by Chris 2026-12-31'),
(876300, 876, 2, 1, 0, 0, 0, 0, 'Warden-Captain Doran Violetmere', 'A battle-mage of the Kirin Tor, sent from Dalaran to see to the island''s wards. The posting was meant to be short. He commands the wardens to this day.\n\nHe takes his orders from Dalaran and his place at the Matriarch''s right hand, which means that he hears a great deal and repeats none of it.', 'npc 900067 gossip and place; Tofu Worldview lore, approved by Chris 2026-12-31'),
(876301, 876, 2, 2, 0, 0, 0, 0, 'Warden-Lieutenant Selise Ashmere', 'She came with the Captain and the wards, and stayed with both. She keeps the peace on the porch, where Bazzmo Coinwhistle and Kiki Pilton have been one signature from a deal for weeks.\n\nShe guards the meeting from a seated position, with a mug and a turkey leg. If something is on fire, she would like to be told quietly.', 'npc 900089 gossip; Tofu Worldview lore, approved by Chris 2026-12-31'),
(876302, 876, 2, 3, 0, 0, 0, 0, 'Gizzlo Coinwhistle', 'The family''s banker. Gizzlo sells bonds of the Kirin Tor, the Steamwheedle Cartel, and the Venture Company from one counter, and he sleeps a little worse after each.\n\nHe also lends gold, mints doubloons too big for an ordinary purse, and sells club memberships to people who break their armor often. He never forgets a loan.', 'npc 900080 gossip (mod-tofu-exchange); Tofu Worldview lore, approved by Chris 2026-12-30'),
(876303, 876, 2, 4, 0, 0, 0, 0, 'Meezlo Coinwhistle', 'Gizzlo keeps the ledgers, and Meezlo keeps the customers. She sells boxes with a surprise inside, books with a lifetime of trade secrets, and no refunds.\n\nBy her own count, half her cousins are thieves and the other half are bankers, which is the same trade with better hats. If something odd happens on the island, she has a rumor about it.', 'npc 900084 gossip'),
(876304, 876, 2, 5, 0, 0, 0, 0, 'Frizzmo Coinwhistle', 'The Coinwhistle with the hammer. Frizzmo runs the family''s auctions, open to Alliance and Horde alike, and the house takes its cut of every sale.\n\nHe has no small talk for anyone who isn''t bidding. His relatives are happy to talk about him instead, since a full auction house brings customers to their counters too.', 'npc 900081 (auctioneer without gossip); Tofu Worldview lore, approved by Chris 2026-12-30'),
(876305, 876, 2, 6, 0, 0, 0, 0, 'Vezzla Coinwhistle', 'The head of the family. She inherited a chest, a grudge, and a map with one island too many, and made more of the island than of the other two.\n\nShe is the wealthiest goblin alive by her own audit, and nobody has asked for a second one.', 'npc 900156 gossip; Tofu Worldview lore, approved by Chris 2026-12-31'),
(876306, 876, 2, 7, 0, 0, 0, 0, 'Bazzmo Coinwhistle', 'Bazzmo is the family''s Master of Appointments. No one teaches, sells, or duels for pay on the island without his signature.\n\nHe asks three questions of everyone he hires, and has been known to settle for two answers.', 'npc 900155 gossip; Tofu Worldview lore, approved by Chris 2026-12-31'),
(876307, 876, 2, 8, 0, 0, 0, 0, 'Moorzo Coinwhistle', 'The harbormaster of a harbor with no passengers, and proud of the record.\n\nHe will tell anyone who asks why there is no boat. He will tell no one what was in the last one.', 'npc 900154 gossip; Tofu Worldview lore, approved by Chris 2026-12-31'),
(876308, 876, 2, 9, 0, 0, 0, 0, 'Mortimo Coinwhistle', 'He tends the graves and never says which ones are full.\n\nHe also keeps an eye on the oathsworn who fell and never left, and he has his own idea of what keeps them here.', 'npc 900158 gossip; Tofu Worldview lore, approved by Chris 2026-12-31'),
(876309, 876, 2, 10, 0, 0, 0, 0, 'Lorcan Farwander', 'Lorcan swore the oath of the Exiled and kept it to the end. When the island opened its doors again, he stayed one evening and then climbed the mountain.\n\nHe lives there still, with a fire, a small drake, and a fishing line of unlikely length. A warden visits for the stories.', 'npcs 900159, 900161 gossip; Tofu Worldview lore, approved by Chris 2026-12-31'),
(876400, 876, 3, 1, 0, 0, 0, 0, 'The Gilded Moorings', 'The Coinwhistles are a great name in the Steamwheedle Cartel and have never quite belonged to it. The Cartel''s ports lend them support. Their own dealings gave them everything else, including secrets worth burying.\n\nSo they went looking for a place to bury them. They found an island past the edge of the charts, hid their treasure in it, and moved the family business on top to keep an eye on it.', 'Tofu Worldview lore, approved by Chris 2026-12-31'),
(876401, 876, 3, 2, 0, 0, 0, 0, 'The Kirin Tor''s Stake', 'Dalaran was a good client long before it was a neighbor. The mages had things of their own to store, the kind one does not keep in a city full of apprentices.\n\nThe bargain was simple. The Coinwhistles gave them room, and the Kirin Tor gave the island its wards, its wardens, and the Pocket Portal. Neither side asks what the other has buried.', 'npcs 900004, 900067, 900089 gossip; Tofu Worldview lore, approved by Chris 2026-12-31'),
(876402, 876, 3, 3, 0, 0, 0, 0, 'The First Account', 'For years the island had clients, but no neighbors. Then a guild called the Tofu Worldview asked what it would cost to stay. Vezzla Coinwhistle named a price as a joke, and they paid it.\n\nThey were only the first. Other guilds asked for the same terms and got them: pay on time, keep the peace, and tell no one. Every guild on the island is written into one ledger, and the ledger plays no favorites.', 'npc 900031 services; Tofu Worldview lore, approved by Chris 2026-12-31'),
(876403, 876, 3, 4, 0, 0, 0, 0, 'The Masters of the Moorings', 'Paying guests want something to spend on. Bazzmo Coinwhistle went out with a stack of contracts and came back with masters of every craft, class, and arena in the world.\n\nAn economy grew up around them. Asmongold came too. Nobody remembers hiring him.', 'npc 900155 gossip; Tofu Worldview lore, approved by Chris 2026-12-31');

INSERT INTO `mod_forever_journal_lore_trigger` (`Entry`, `Type`, `Value`, `Area`) VALUES
(876000, 1, 876, ''),
(876001, 2, 900003, ''),
(876001, 2, 900079, ''),
(876002, 2, 900154, ''),
(876002, 2, 900028, ''),
(876002, 2, 900026, ''),
(876300, 2, 900067, ''),
(876301, 2, 900089, ''),
(876302, 2, 900080, ''),
(876303, 2, 900084, ''),
(876304, 2, 900080, ''),
(876304, 2, 900084, ''),
(876305, 2, 900156, ''),
(876306, 2, 900155, ''),
(876307, 2, 900154, ''),
(876308, 2, 900158, ''),
(876309, 2, 900159, ''),
(876309, 2, 900161, ''),
(876400, 2, 900156, ''),
(876400, 2, 900080, ''),
(876400, 2, 900084, ''),
(876401, 2, 900067, ''),
(876401, 2, 900089, ''),
(876401, 2, 900004, ''),
(876402, 2, 900156, ''),
(876402, 2, 900031, ''),
(876402, 2, 900032, ''),
(876403, 2, 900155, '');
