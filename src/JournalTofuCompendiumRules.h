/*
 * mod-forever-journal, Tofu Worldview fork: which items the Compendium of trade goods holds, on which page, and which item each one is made from (Chris, 2026-12-26; claude/cj/professions.md, Compendium). Used by JournalTofuCompendium.cpp; plain C++ without the core, so tools/compendium_rules_test.cpp can run it on exported data.
 *
 * The rule is the item's class and subclass; HAND names what the subclass files wrongly, and LEFT_OUT the finished goods, trinkets, and containers among the trade goods. To move an item to another page, or to leave one out, edit those two.
 *
 * Everything a recipe takes is in, whatever its class, but weapons, armor, and cut gems (Chris, 2027-01-01): what is only bought stands on the page of the profession that uses it, the rest on Crafting Supplies. HAND has all of 3.3.5a's; ReagentPage places one that is new.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_COMPENDIUM_RULES_H
#define MOD_JOURNAL_TOFU_COMPENDIUM_RULES_H

#include <algorithm>
#include <cstdint>
#include <map>
#include <set>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

namespace Journal::Compendium
{
    // The pages, in the order of the sidebar. The addon has the same numbers (TofuProfessions.lua, PAGES).
    enum Page : std::uint8_t { NO_PAGE = 0, ORE = 1, STONE = 2, HERBS = 3, CLOTH = 4, LEATHER = 5, GEMS = 6, FISH = 7, MEAT = 8, ELEMENTALS = 9, ENCHANTING = 10, PARTS = 11, TOOLS = 12, SUPPLIES = 13 };

    // The section of a card an item stands in; NO_GROUP is the page's main one (Meat's is game meat). The addon has the same numbers, with their names and order (SECTIONS). A row never goes from one section into another.
    enum Group : std::uint8_t { NO_GROUP = 0, DUSTS = 1, ESSENCES = 2, SHARDS = 3, RODS = 4, HIDES = 5, SCALES = 6, CREATURE_PARTS = 7, THREADS = 8, DYES = 9, VIALS = 10, PARCHMENT = 11, PEARLS = 12, CLAMS = 13, SPICES = 14, ORBS = 15, POWDERS = 16, SETTINGS = 17, FLUXES = 18, SILK = 19, SALTS = 20, OILS = 21, UNMILLED = 22, BIRDS = 23, REPTILES = 24, SHORE = 25, CRAWLERS = 26, EGGS = 27, ODDITIES = 28, ENGINEERING_TOOLS = 29, OTHER_TOOLS = 30, DRINKS = 31, PRODUCE = 32, BOUGHT = 33, POTIONS = 34, RUNES = 35, DEVICES = 36, FEATHERS = 37, FOOD = 38 };

    // UNRELEASED: no expansion, but a card of its own after them on each page (NEVER_RELEASED). The addon has the same numbers (EXPANSIONS).
    enum Expansion : std::uint8_t { VANILLA = 1, OUTLAND = 2, NORTHREND = 3, UNRELEASED = 4 };

    // The stages of a character's leveling, tens in Classic and one for each of the others; ANY_LEVEL for what nothing tells. The addon has the same numbers (BANDS).
    enum Band : std::uint8_t { ANY_LEVEL = 0, LEVELS_1 = 1, LEVELS_11 = 2, LEVELS_21 = 3, LEVELS_31 = 4, LEVELS_41 = 5, LEVELS_51 = 6, LEVELS_58 = 7, LEVELS_68 = 8 };

    // How one material becomes another.
    enum Via : char { CRAFT = 'S', TRANSMUTE = 'T', COMBINE = 'U', MILL = 'M', PROSPECT = 'P' };

    struct Material
    {
        std::uint32_t id = 0;
        std::string name;
        std::uint32_t itemClass = 0;
        std::uint32_t subClass = 0;
        std::uint32_t itemLevel = 0;
        std::uint32_t quality = 0;
        std::uint32_t gemProperties = 0;
        std::uint32_t usedBy = 0;   // the skill with the most recipes that take it, 0 for none
        bool worn = false;          // has an equipment slot
        bool sold = false;          // a vendor sells it, and no recipe makes it
        // Worked out below.
        Page page = NO_PAGE;
        Group group = NO_GROUP;
        Expansion expansion = VANILLA;
        std::uint32_t parent = 0;   // the item of the same page it stands behind, 0 for the start of a row
        std::uint32_t set = 0;      // milled together: the lowest pigment those herbs give, on the herbs and the pigments; prospected: the ore, on the gems
        std::uint32_t low = 0;      // the levels it is used at, 0 when nothing tells
        std::uint32_t high = 0;
        Band band = ANY_LEVEL;
    };

    struct Way
    {
        Via via = CRAFT;
        std::uint32_t skill = 0;
        std::uint32_t out = 0;
        std::uint32_t count = 1;
        std::vector<std::pair<std::uint32_t, std::uint32_t>> in;   // item, how many
        std::uint32_t spell = 0;    // the recipe, 0 for a combine
    };

    // Milling and prospecting: one item gives any of several.
    struct Yield
    {
        Via via = MILL;
        std::uint32_t in = 0;
        std::vector<std::uint32_t> out;
    };

    struct Placed { std::uint32_t id; Page page; Group group; };
    inline constexpr Placed HAND[] =
    {
        { 3857, ORE, NO_GROUP }, { 18567, ORE, NO_GROUP },                                              // Coal, Elemental Flux
        { 22202, STONE, NO_GROUP }, { 22203, STONE, NO_GROUP }, { 2880, STONE, FLUXES }, { 3466, STONE, FLUXES }, { 24243, STONE, FLUXES }, { 46849, STONE, FLUXES }, { 9262, STONE, FLUXES },
        { 3371, HERBS, VIALS }, { 3372, HERBS, VIALS }, { 8925, HERBS, VIALS }, { 18256, HERBS, VIALS }, { 40411, HERBS, VIALS },
        { 39354, HERBS, PARCHMENT }, { 10648, HERBS, PARCHMENT }, { 39501, HERBS, PARCHMENT }, { 39502, HERBS, PARCHMENT },
        { 38682, HERBS, PARCHMENT }, { 37602, HERBS, PARCHMENT }, { 43145, HERBS, PARCHMENT }, { 39349, HERBS, PARCHMENT }, { 39350, HERBS, PARCHMENT }, { 43146, HERBS, PARCHMENT },
        { 2324, CLOTH, DYES }, { 2325, CLOTH, DYES }, { 2604, CLOTH, DYES }, { 2605, CLOTH, DYES }, { 4340, CLOTH, DYES }, { 4341, CLOTH, DYES }, { 4342, CLOTH, DYES }, { 6260, CLOTH, DYES }, { 6261, CLOTH, DYES }, { 9210, CLOTH, DYES }, { 10290, CLOTH, DYES },
        { 21882, CLOTH, NO_GROUP },                                                                     // Soul Essence
        { 1288, LEATHER, CREATURE_PARTS }, { 1475, LEATHER, CREATURE_PARTS }, { 3164, LEATHER, CREATURE_PARTS }, { 4402, LEATHER, CREATURE_PARTS }, { 4589, LEATHER, CREATURE_PARTS }, { 5635, LEATHER, CREATURE_PARTS }, { 5637, LEATHER, CREATURE_PARTS },
        { 18512, LEATHER, CREATURE_PARTS }, { 19441, LEATHER, CREATURE_PARTS }, { 8151, LEATHER, CREATURE_PARTS }, { 8152, LEATHER, CREATURE_PARTS }, { 12804, LEATHER, CREATURE_PARTS }, { 19943, LEATHER, CREATURE_PARTS }, { 878, LEATHER, CREATURE_PARTS },
        { 5116, LEATHER, CREATURE_PARTS }, { 8168, LEATHER, CREATURE_PARTS }, { 18240, LEATHER, CREATURE_PARTS }, { 7072, LEATHER, SCALES },
        { 4289, LEATHER, SALTS }, { 8150, LEATHER, SALTS }, { 15409, LEATHER, SALTS },                  // the salts that cure hides
        { 4611, GEMS, PEARLS }, { 36784, GEMS, PEARLS },                                                // Blue Pearl, Siren's Tear
        { 6358, FISH, NO_GROUP }, { 6359, FISH, NO_GROUP }, { 13422, FISH, NO_GROUP }, { 13757, FISH, NO_GROUP }, { 40199, FISH, NO_GROUP }, { 6370, FISH, NO_GROUP }, { 6371, FISH, NO_GROUP }, { 13423, FISH, NO_GROUP }, { 40195, FISH, NO_GROUP }, { 44958, FISH, NO_GROUP },
        { 27439, FISH, NO_GROUP }, { 6522, FISH, NO_GROUP }, { 13755, FISH, NO_GROUP }, { 13893, FISH, NO_GROUP },     // Furious Crawdad; Deviate Fish, Winter Squid, and Large Raw Mightfish are food
        { 5523, FISH, CLAMS }, { 5524, FISH, CLAMS }, { 7973, FISH, CLAMS }, { 15874, FISH, CLAMS }, { 24476, FISH, CLAMS }, { 36781, FISH, CLAMS }, { 44700, FISH, CLAMS }, { 45909, FISH, CLAMS },
        { 2665, MEAT, SPICES }, { 2678, MEAT, SPICES }, { 2692, MEAT, SPICES }, { 3713, MEAT, SPICES }, { 30817, MEAT, SPICES }, { 43007, MEAT, SPICES }, { 44835, MEAT, SPICES }, { 44853, MEAT, SPICES },
        { 44834, MEAT, BIRDS }, { 729, MEAT, BIRDS }, { 5469, MEAT, BIRDS }, { 1080, MEAT, BIRDS }, { 3404, MEAT, BIRDS }, { 27671, MEAT, BIRDS }, { 12223, MEAT, BIRDS }, { 27669, MEAT, BIRDS },   // Wild Turkey, Stringy Vulture Meat, Strider Meat, Tough Condor Meat, Buzzard Wing, Buzzard Meat, Meaty Bat Wing, Bat Flesh
        { 2924, MEAT, REPTILES }, { 3667, MEAT, REPTILES }, { 5470, MEAT, REPTILES }, { 12184, MEAT, REPTILES }, { 31670, MEAT, REPTILES }, { 31671, MEAT, REPTILES }, { 27677, MEAT, REPTILES }, { 21024, MEAT, REPTILES },   // Crocolisk Meat, Tender Crocolisk Meat, Thunder Lizard Tail, Raptor Flesh, Raptor Ribs, Serpent Flesh, Chunk o' Basilisk, Chimaerok Tenderloin
        { 730, MEAT, SHORE }, { 2674, MEAT, SHORE }, { 2675, MEAT, SHORE }, { 5468, MEAT, SHORE }, { 1468, MEAT, SHORE }, { 12206, MEAT, SHORE }, { 3712, MEAT, SHORE },   // Murloc Eye, Crawler Meat, Crawler Claw, Soft Frenzy Flesh, Murloc Fin, Tender Crab Meat, Turtle Meat
        { 5465, MEAT, CRAWLERS }, { 5466, MEAT, CRAWLERS }, { 3174, MEAT, CRAWLERS }, { 1081, MEAT, CRAWLERS }, { 22644, MEAT, CRAWLERS }, { 2251, MEAT, CRAWLERS }, { 12205, MEAT, CRAWLERS }, { 20424, MEAT, CRAWLERS }, { 43010, MEAT, CRAWLERS },   // Small Spider Leg, Scorpid Stinger, Spider Ichor, Crisp Spider Meat, Crunchy Spider Leg, Gooey Spider Leg, White Spider Meat, Sandworm Meat, Worm Meat
        { 6889, MEAT, EGGS }, { 3685, MEAT, EGGS }, { 12207, MEAT, EGGS }, { 43501, MEAT, EGGS },   // Small Egg, Raptor Egg, Giant Egg, Northern Egg
        { 3172, MEAT, ODDITIES }, { 723, MEAT, ODDITIES }, { 731, MEAT, ODDITIES }, { 2296, MEAT, ODDITIES }, { 12037, MEAT, ODDITIES }, { 27676, MEAT, ODDITIES }, { 27681, MEAT, ODDITIES }, { 43013, MEAT, ODDITIES },   // Boar Intestines, Goretusk Liver, Goretusk Snout, Great Goretusk Snout, Mystery Meat, Strange Spores, Warped Flesh, Chilled Meat
        { 12811, ELEMENTALS, ORBS }, { 17010, ELEMENTALS, ORBS }, { 17011, ELEMENTALS, ORBS }, { 32428, ELEMENTALS, ORBS }, { 34664, ELEMENTALS, ORBS },
        { 43102, ELEMENTALS, ORBS }, { 45087, ELEMENTALS, ORBS }, { 47556, ELEMENTALS, ORBS }, { 49908, ELEMENTALS, ORBS }, { 23572, ELEMENTALS, ORBS }, { 30183, ELEMENTALS, ORBS },
        // What a profession works with and never uses up (Chris, 2026-12-30), whatever its class; the rods are placed by name. No weapon that only serves as a pick or knife, no alchemist's trinket, and no fishing pole.
        { 6219, TOOLS, ENGINEERING_TOOLS }, { 10498, TOOLS, ENGINEERING_TOOLS }, { 40772, TOOLS, ENGINEERING_TOOLS }, { 40892, TOOLS, ENGINEERING_TOOLS }, { 40893, TOOLS, ENGINEERING_TOOLS },   // Arclight Spanner, Gyromatic Micro-Adjustor, Gnomish Army Knife, Hammer Pick, Bladed Pickaxe
        { 2901, TOOLS, OTHER_TOOLS }, { 7005, TOOLS, OTHER_TOOLS }, { 5956, TOOLS, OTHER_TOOLS }, { 9149, TOOLS, OTHER_TOOLS }, { 15846, TOOLS, OTHER_TOOLS },     // Mining Pick, Skinning Knife, Blacksmith Hammer, Philosopher's Stone, Salt Shaker
        { 4471, TOOLS, OTHER_TOOLS }, { 20815, TOOLS, OTHER_TOOLS }, { 20824, TOOLS, OTHER_TOOLS }, { 39505, TOOLS, OTHER_TOOLS },                                  // Flint and Tinder, Jeweler's Kit, Simple Grinder, Virtuoso Inking Set
        { 34055, ENCHANTING, ESSENCES },                                                                // Greater Cosmic Essence is filed as an elemental
        // What recipes take that is no trade good, bought (Chris, 2027-01-01): beside the other things of the profession that uses it most.
        { 159, MEAT, DRINKS }, { 1179, MEAT, DRINKS }, { 2593, MEAT, DRINKS }, { 2594, MEAT, DRINKS }, { 2596, MEAT, DRINKS }, { 17196, MEAT, DRINKS }, { 34412, MEAT, DRINKS },     // Refreshing Spring Water, Ice Cold Milk, Flask of Port, Flagon of Mead, Skin of Dwarven Stout, Holiday Spirits, Sparkling Apple Cider
        { 35948, MEAT, PRODUCE }, { 35949, MEAT, PRODUCE }, { 44854, MEAT, PRODUCE }, { 44855, MEAT, PRODUCE }, { 46784, MEAT, PRODUCE }, { 46793, MEAT, PRODUCE }, { 46796, MEAT, PRODUCE }, { 46797, MEAT, PRODUCE },   // Savory Snowplum, Tundra Berries, and Pilgrim's Bounty's cranberries, sweet potatoes, and pumpkins
        { 17194, MEAT, SPICES }, { 5051, MEAT, ODDITIES },                                              // Holiday Spices, Dig Rat
        { 9260, HERBS, BOUGHT }, { 27860, GEMS, BOUGHT }, { 17034, ENCHANTING, BOUGHT }, { 17035, ENCHANTING, BOUGHT },     // Volatile Rum, Purified Draenic Water, Maple Seed, Stranglethorn Seed
        { 6530, PARTS, BOUGHT }, { 17020, PARTS, BOUGHT }, { 17202, PARTS, BOUGHT },                    // Nightcrawlers, Arcane Powder, Snowball
        // And what is found, won, or made.
        { 118, SUPPLIES, POTIONS }, { 929, SUPPLIES, POTIONS }, { 2457, SUPPLIES, POTIONS }, { 2459, SUPPLIES, POTIONS }, { 3383, SUPPLIES, POTIONS }, { 3389, SUPPLIES, POTIONS }, { 3390, SUPPLIES, POTIONS }, { 3391, SUPPLIES, POTIONS }, { 3823, SUPPLIES, POTIONS }, { 3827, SUPPLIES, POTIONS },
        { 5633, SUPPLIES, POTIONS }, { 6048, SUPPLIES, POTIONS }, { 6149, SUPPLIES, POTIONS }, { 8949, SUPPLIES, POTIONS }, { 8951, SUPPLIES, POTIONS }, { 9224, SUPPLIES, POTIONS }, { 10592, SUPPLIES, POTIONS }, { 13444, SUPPLIES, POTIONS }, { 13446, SUPPLIES, POTIONS },
        { 13510, SUPPLIES, POTIONS }, { 13512, SUPPLIES, POTIONS }, { 22824, SUPPLIES, POTIONS }, { 22829, SUPPLIES, POTIONS }, { 22831, SUPPLIES, POTIONS }, { 22832, SUPPLIES, POTIONS }, { 33447, SUPPLIES, POTIONS }, { 33448, SUPPLIES, POTIONS },
        { 3824, SUPPLIES, POTIONS }, { 3829, SUPPLIES, POTIONS },                                       // Shadow Oil, Frost Oil
        { 12662, SUPPLIES, RUNES }, { 20520, SUPPLIES, RUNES }, { 22682, SUPPLIES, RUNES },             // Demonic, Dark, and Frozen Rune; they are on Collections' Consumables too
        { 4394, SUPPLIES, DEVICES }, { 4407, SUPPLIES, DEVICES }, { 10507, SUPPLIES, DEVICES }, { 10546, SUPPLIES, DEVICES }, { 10586, SUPPLIES, DEVICES }, { 18232, SUPPLIES, DEVICES }, { 23826, SUPPLIES, DEVICES }, { 34113, SUPPLIES, DEVICES }, { 40769, SUPPLIES, DEVICES }, { 41146, SUPPLIES, DEVICES },   // bombs, scopes, and repair bots
        { 4096, SUPPLIES, FEATHERS }, { 7287, SUPPLIES, FEATHERS }, { 12607, SUPPLIES, FEATHERS }, { 12753, SUPPLIES, FEATHERS }, { 17056, SUPPLIES, FEATHERS }, { 25719, SUPPLIES, FEATHERS },   // Coarse Gorilla Hair, Red Whelp Scale, Brilliant Chromatic Scale, Skin of Shadow, Light Feather, Arakkoa Feather
        { 5373, SUPPLIES, NO_GROUP }, { 11040, SUPPLIES, NO_GROUP }, { 11754, SUPPLIES, NO_GROUP }, { 12938, SUPPLIES, NO_GROUP }, { 18335, SUPPLIES, NO_GROUP }, { 39970, SUPPLIES, NO_GROUP },   // Lucky Charm, Morrowgrain, Black Diamond, Blood of Heroes, Pristine Black Diamond, Fire Leaf
        { 18255, SUPPLIES, FOOD }, { 30816, SUPPLIES, FOOD }, { 27503, SUPPLIES, FOOD },                // Runn Tum Tuber, Spice Bread, Scroll of Strength V
        { 4470, PARTS, NO_GROUP }, { 11291, PARTS, NO_GROUP }, { 7071, PARTS, NO_GROUP }, { 20816, PARTS, SETTINGS }, { 20817, PARTS, SETTINGS }, { 20963, PARTS, SETTINGS }, { 21752, PARTS, SETTINGS }, { 31079, PARTS, SETTINGS },
    };

    // Trade goods Blizzard finished and never released (Chris, 2026-12-27), on the page they belong to. One that something gives here stands among the others, on the same page. No placeholders, deprecated, or test items.
    struct Unreleased { std::uint32_t id; Page page; };
    inline constexpr Unreleased NEVER_RELEASED[] =
    {
        { 3861, ORE }, { 36914, ORE }, { 36915, ORE }, { 37706, ORE },                                  // Blacksteel, Azurite, Froststeel, and Hardened Saronite Bar
        { 34645, HERBS }, { 37100, HERBS }, { 34647, HERBS }, { 34663, HERBS },                         // Earthen and Silver Ink, Rough Parchment, Silver Quill
        { 2929, HERBS }, { 2932, HERBS },                                                               // Tomb Rot and Torment Vine, for the rogues' poisons
        { 43557, HERBS }, { 43558, HERBS }, { 43559, HERBS }, { 43560, HERBS }, { 43561, HERBS }, { 43562, HERBS }, { 43563, HERBS },   // the rare finds of milling, Poisonous Ivy Berries to Frozen Beetle Husk
        { 23854, CLOTH }, { 23855, CLOTH }, { 24288, CLOTH },                                           // Shadoweave and Spellfire Cloth, and a rare Rune Thread (the one vendors sell is 14341)
        { 17967, LEATHER }, { 17968, LEATHER }, { 49334, LEATHER },                                     // Refined and Charged Scale of Onyxia, Scale of Onyxia 2.0
        { 34142, GEMS }, { 34143, GEMS },                                                               // Infinite and Chromatic Sphere
        { 20819, GEMS }, { 20822, GEMS }, { 20825, GEMS }, { 20829, GEMS }, { 20952, GEMS }, { 20953, GEMS }, { 20957, GEMS }, { 20962, GEMS }, { 20965, GEMS }, { 21772, GEMS }, { 21773, GEMS }, { 21785, GEMS }, { 21786, GEMS },   // Cut Malachite to Cut Azerothian Diamond: a step of crafting, for no socket
        { 23076, GEMS }, { 23157, GEMS },                                                               // Brilliant and Thick Citrine, the same
        { 38625, FISH }, { 39526, FISH }, { 39527, FISH }, { 41804, FISH }, { 41811, FISH },
        { 2693, MEAT }, { 38270, MEAT }, { 38271, MEAT }, { 38272, MEAT }, { 44852, MEAT }, { 44856, MEAT },   // Stormwind Seasoning Salts, Slab of Blubber, Lean Flank, Bloody Giblets, Cornmeal, Turkey Parts
        { 40248, ELEMENTALS },                                                                          // Eternal Might
        { 6216, ENCHANTING }, { 6374, ENCHANTING },                                                      // Mystical and Enchanted Powder
        { 41741, TOOLS }, { 44451, TOOLS },                                                             // Cobalt Rod and its runed one
        { 42170, PARTS }, { 42171, PARTS },                                                             // Silver and Emerald Brooch
    };

    // Trade goods that are no material: half-eaten fish, quest pieces, trinkets, containers, and Darkmoon cards. Explosives and devices are left out by their subclass, but the ones a recipe takes.
    inline constexpr std::uint32_t LEFT_OUT[] = { 45907, 37588, 23055, 46888, 9719, 17204, 13503, 35748, 35749, 35750, 35751, 44322, 44323, 44324, 27511, 27513, 44475, 37145, 37147, 37159, 37160, 37164, 19727 };

    // The expansion where the item's ID and level say something else.
    struct Aged { std::uint32_t id; Expansion expansion; };
    inline constexpr Aged AGED[] =
    {
        { 24478, OUTLAND }, { 24479, OUTLAND },             // Jaggal and Shadow Pearl
        { 40892, NORTHREND }, { 40893, NORTHREND },         // Hammer Pick, Bladed Pickaxe
        { 22202, VANILLA }, { 22203, VANILLA },
        { 22682, VANILLA }, { 25719, OUTLAND }, { 34113, OUTLAND },     // Frozen Rune, Arakkoa Feather, Field Repair Bot 110G
        { 34664, OUTLAND }, { 35128, OUTLAND }, { 35285, OUTLAND },     // Sunmote, Hardened Khorium, Giant Sunfish
        { 43107, VANILLA }, { 39341, VANILLA }, { 43108, OUTLAND }, { 39342, OUTLAND }, { 43124, OUTLAND }, { 43125, OUTLAND },
        { 43145, NORTHREND }, { 43146, NORTHREND },
    };

    // Where more than one ingredient could be the one a row continues from, and the rule in Arrange would take another.
    inline constexpr std::pair<std::uint32_t, std::uint32_t> MAIN_INPUT[] = { { 17771, 18562 }, { 21844, 21840 } };   // Elementium Bar: its ore; Bolt of Soulcloth: Bolt of Netherweave

    inline bool Has(std::string_view text, std::string_view part) { return text.find(part) != std::string_view::npos; }
    inline bool Starts(std::string_view text, std::string_view part) { return text.substr(0, part.size()) == part; }

    // The page of a trade good that was never released, NO_PAGE for every other item.
    inline Page UnreleasedPage(std::uint32_t id)
    {
        for (Unreleased const& u : NEVER_RELEASED)
            if (u.id == id)
                return u.page;
        return NO_PAGE;
    }

    // Where a recipe's ingredient goes that is no trade good and that HAND doesn't name: bought, on the page of the profession that uses it most; else on Crafting Supplies. NO_PAGE for weapons, armor, cut gems, and what no recipe takes.
    inline std::pair<Page, Group> ReagentPage(Material const& m)
    {
        if (!m.usedBy || m.worn || m.itemClass == 2 || m.itemClass == 3 || m.itemClass == 4)
            return { NO_PAGE, NO_GROUP };
        if (m.sold)
            switch (m.usedBy)
            {
                case 164: case 186: return { ORE, BOUGHT };                     // Blacksmithing, Mining
                case 165: return { LEATHER, BOUGHT };
                case 171: case 773: return { HERBS, BOUGHT };                   // Alchemy, Inscription
                case 185: return { MEAT, BOUGHT };
                case 129: case 197: return { CLOTH, BOUGHT };                   // First Aid, Tailoring
                case 202: return { PARTS, BOUGHT };
                case 333: return { ENCHANTING, BOUGHT };
                case 755: return { GEMS, BOUGHT };
                default: break;
            }
        if (m.itemClass == 0)
            return { SUPPLIES, m.subClass >= 1 && m.subClass <= 3 ? POTIONS : m.subClass == 4 || m.subClass == 5 ? FOOD : NO_GROUP };
        return { SUPPLIES, m.itemClass == 7 && (m.subClass == 2 || m.subClass == 3) ? DEVICES : NO_GROUP };
    }

    // The page and group of a trade good by its class, NO_PAGE for everything else.
    inline std::pair<Page, Group> PageByClass(Material const& m);

    // The page and group of an item, before anyone asks whether something gives it; NO_PAGE for one that is no material.
    inline std::pair<Page, Group> PageOf(Material const& m)
    {
        for (std::uint32_t id : LEFT_OUT)
            if (id == m.id)
                return { NO_PAGE, NO_GROUP };
        if (Page const page = UnreleasedPage(m.id))
            return { page, NO_GROUP };
        std::string_view const n = m.name;
        if (Has(n, "NPC Equip") || Has(n, "Deprecated") || Has(n, "OLD") || Has(n, "[PH]") || Has(n, "Test "))
            return { NO_PAGE, NO_GROUP };
        for (Placed const& p : HAND)
            if (p.id == m.id)
                return { p.page, p.group };
        auto const place = PageByClass(m);
        return place.first == NO_PAGE ? ReagentPage(m) : place;
    }

    inline std::pair<Page, Group> PageByClass(Material const& m)
    {
        std::string_view const n = m.name;
        if (m.itemClass == 3)   // gems: one with gem properties is cut
            return m.gemProperties ? std::pair{ NO_PAGE, NO_GROUP } : std::pair{ GEMS, Has(n, "Pearl") ? PEARLS : NO_GROUP };
        if (m.itemClass != 7)
            return { NO_PAGE, NO_GROUP };
        switch (m.subClass)
        {
            case 1:     // parts, inks among them
                if (Has(n, " Ink") || Starts(n, "Ink "))
                    return { HERBS, NO_GROUP };
                return { PARTS, Has(n, "Blasting Powder") ? POWDERS : NO_GROUP };
            case 5:
                return { CLOTH, Has(n, "Thread") ? THREADS : Has(n, "Silk") && !Has(n, "Silk Cloth") ? SILK : NO_GROUP };
            case 6:
                if (Has(n, "Hide"))
                    return { LEATHER, HIDES };
                return { LEATHER, Has(n, "cale") || Has(n, "Chitin") || Has(n, "Carapace") ? SCALES : NO_GROUP };
            case 7:
                return { Has(n, "Stone") ? STONE : ORE, NO_GROUP };
            case 8:
                if (Has(n, "Clam"))
                    return { FISH, CLAMS };
                if (Starts(n, "Raw ") || m.id == 13888 || m.id == 13890 || (m.id >= 27422 && m.id <= 27438) || m.id == 27515 || m.id == 27516 || m.id == 33823 || m.id == 33824 || m.id == 35285 || (m.id >= 41800 && m.id <= 41814) || (m.id >= 43571 && m.id <= 43572) || (m.id >= 43646 && m.id <= 43652))
                    return { FISH, NO_GROUP };
                return { MEAT, NO_GROUP };
            case 9:
                return { HERBS, NO_GROUP };
            case 10:
                return { ELEMENTALS, NO_GROUP };
            case 11:
                return { Has(n, " Pigment") ? HERBS : NO_PAGE, NO_GROUP };
            case 12:
                if (Has(n, "Rod"))
                    return { TOOLS, RODS };
                if (Has(n, "Dust"))
                    return { ENCHANTING, DUSTS };
                if (Has(n, "Essence"))
                    return { ENCHANTING, ESSENCES };
                return { ENCHANTING, SHARDS };
            default:
                return { NO_PAGE, NO_GROUP };
        }
    }

    inline Expansion ExpansionOf(Material const& m)
    {
        for (Aged const& a : AGED)
            if (a.id == m.id)
                return a.expansion;
        if (m.id < 21800 || m.itemLevel < 58)
            return VANILLA;
        return m.id >= 33400 && m.itemLevel >= 68 ? NORTHREND : OUTLAND;
    }

    // Sorts the materials for the pages and gives each its place in a row: behind the item of its own heading it is made from (parent), or beside what comes from the same milling or prospecting (set). Every material has its page, group, and expansion already.
    inline void Arrange(std::vector<Material>& materials, std::vector<Way> const& ways, std::vector<Yield> const& yields)
    {
        std::sort(materials.begin(), materials.end(), [](Material const& a, Material const& b)
        {
            if (a.page != b.page) return a.page < b.page;
            if (a.expansion != b.expansion) return a.expansion < b.expansion;
            if (a.group != b.group) return a.group < b.group;
            if (a.itemLevel != b.itemLevel) return a.itemLevel < b.itemLevel;
            return a.id < b.id;
        });
        std::map<std::uint32_t, Material*> byId;
        for (Material& m : materials)
            byId[m.id] = &m;

        // Transmutes run in circles (air to fire to earth ...): an item that comes back to itself that way is no step of a row.
        std::map<std::uint32_t, std::set<std::uint32_t>> turns;
        for (Way const& w : ways)
            if (w.via == TRANSMUTE)
                for (auto const& [in, count] : w.in)
                    turns[in].insert(w.out);
        auto circles = [&](std::uint32_t id)
        {
            std::set<std::uint32_t> seen;
            std::vector<std::uint32_t> open(turns[id].begin(), turns[id].end());
            while (!open.empty())
            {
                std::uint32_t const next = open.back();
                open.pop_back();
                if (next == id)
                    return true;
                if (seen.insert(next).second)
                    for (std::uint32_t to : turns[next])
                        open.push_back(to);
            }
            return false;
        };

        for (Material& m : materials)
        {
            // The ways that build up to this item: not the ones that break something into more of it, and a transmute only when nothing else makes it.
            for (bool transmutes : { false, true })
            {
                if (m.parent || (transmutes && circles(m.id)))
                    break;
                Material const* best = nullptr;
                std::uint64_t bestScore = 0;
                for (Way const& w : ways)
                {
                    if (w.out != m.id || (w.via == TRANSMUTE) != transmutes || (w.in.size() == 1 && w.count > w.in[0].second))
                        continue;
                    for (auto const& [in, count] : w.in)
                    {
                        auto const itr = byId.find(in);
                        if (itr == byId.end() || itr->second->page != m.page || itr->second->expansion != m.expansion || itr->second->group != m.group || in == m.id)
                            continue;
                        // First the hand list, then the one whose whole name is in this one's ("Runed Silver Rod"), then the most of, the highest, and the oldest.
                        bool const named = std::find(std::begin(MAIN_INPUT), std::end(MAIN_INPUT), std::pair{ m.id, in }) != std::end(MAIN_INPUT);
                        std::uint64_t const score = (named ? 1ull << 62 : 0) + (Has(m.name, itr->second->name) ? 1ull << 61 : 0) + (std::uint64_t(count) << 48) + (std::uint64_t(itr->second->itemLevel) << 32) + (0xFFFFFFFFull - in);
                        if (score > bestScore)
                        {
                            best = itr->second;
                            bestScore = score;
                        }
                    }
                }
                // Never a circle of parents.
                for (Material const* up = best; up; up = up->parent ? byId[up->parent] : nullptr)
                    if (up->id == m.id)
                    {
                        best = nullptr;
                        break;
                    }
                if (best)
                    m.parent = best->id;
            }
        }

        // Herbs that give the same pigments stand together before them; a gem stands behind the first ore that gives it.
        std::map<std::uint32_t, Material const*> oreOf;
        for (Yield const& l : yields)
        {
            std::vector<std::uint32_t> out;
            for (std::uint32_t id : l.out)
                if (byId.count(id))
                    out.push_back(id);
            auto const from = byId.find(l.in);
            if (out.empty() || from == byId.end())
                continue;
            if (l.via == MILL)
            {
                if (from->second->page != HERBS)
                    continue;
                std::uint32_t const first = *std::min_element(out.begin(), out.end());
                from->second->set = first;
                for (std::uint32_t id : out)
                    byId[id]->set = first;
            }
            else
                for (std::uint32_t id : out)
                {
                    Material const*& ore = oreOf[id];
                    if (!ore || std::pair{ from->second->itemLevel, from->first } < std::pair{ ore->itemLevel, ore->id })
                        ore = from->second;
                }
        }
        for (auto const& [id, ore] : oreOf)
            if (Material& gem = *byId[id]; !gem.parent && gem.page == GEMS && gem.expansion == ore->expansion)
                gem.set = ore->id;

        // Two sections the data tells: fish with the oils made from them, and herbs that no pigment comes from.
        for (Material& m : materials)
            if (m.page == FISH && m.parent && m.group == NO_GROUP)
                m.group = byId[m.parent]->group = OILS;
        for (Material& m : materials)
            if (m.page == HERBS && m.group == NO_GROUP && m.expansion != UNRELEASED && !m.set && !m.parent && !Has(m.name, " Ink") && !Starts(m.name, "Ink ") && !Has(m.name, " Pigment"))
                m.group = UNMILLED;
    }

    // What goes along with an ingredient and never turns into anything itself: Coal, Elemental Flux, and the salts.
    inline constexpr std::uint32_t ALONG[] = { 3857, 18567, 4289, 8150, 15409 };

    // The ingredients that turn into what a way makes (Chris, 2026-12-29): the main one, or each part of an alloy. Empty for a way that is no direct conversion: its item is one more thing its ingredients are reagents for, as it is for the ones left out here.
    // In: smelting, cloth, leather, and hides; pigments to inks; fish to oil; stones to grinding stones; essences, shards, motes, crystallized ones, and every transmute. Out: rods, engineering and jeweler's parts, powders, vellums, and dyes.
    // places: the page and group of every material.
    inline std::vector<std::uint32_t> TurnsInto(Way const& w, std::map<std::uint32_t, std::pair<Page, Group>> const& places)
    {
        std::vector<std::uint32_t> out;
        auto const place = [&places](std::uint32_t id)
        {
            auto const itr = places.find(id);
            return itr == places.end() ? std::pair{ NO_PAGE, NO_GROUP } : itr->second;
        };
        auto const [page, group] = place(w.out);
        if (w.via == CRAFT)
        {
            switch (w.skill)
            {
                case 165: case 186: case 197: break;                            // Leatherworking, Mining, Tailoring
                case 164: if (page != STONE) return out; break;                 // Blacksmithing: grinding stones
                case 171: if (page != FISH) return out; break;                  // Alchemy: oils
                case 333: if (group == RODS) return out; break;                 // Enchanting: shards, thorium, and leather
                case 773: if (page != HERBS || group == PARCHMENT) return out; break;   // Inscription: inks
                default: return out;
            }
        }
        for (auto const& [in, count] : w.in)
            if (std::find(std::begin(MAIN_INPUT), std::end(MAIN_INPUT), std::pair{ w.out, in }) != std::end(MAIN_INPUT))
                return { in };
        for (auto const& [in, count] : w.in)
            if (place(in).first == page && std::find(std::begin(ALONG), std::end(ALONG), in) == std::end(ALONG))
                out.push_back(in);
        if (out.empty())
            for (auto const& [in, count] : w.in)
                out.push_back(in);
        return out;
    }

    // What a recipe or combine makes, as far as the levels ask.
    struct Product
    {
        bool gear = false;              // a weapon or armor
        std::uint32_t level = 0;        // the level it needs, 0 for none
    };

    // Which levels each material is for (Chris, 2026-12-26), after Arrange. The middle half of the levels that the weapons and armor made from it need; what is made from fewer than MIN_PRODUCTS of them also counts what it is turned into (an ore its bar's). Without that many, everything else made from it counts too, and last the item's own level. The median picks the band.
    // Things that stand in one row stay in one band where the levels say little: a combine (lesser and greater essences), an item with nothing but its own level, and what is milled (herbs, their pigments, and the inks: the herbs' middle).
    // ways: every one, those of finished goods too. products: whatever a way makes.
    inline void SetLevels(std::vector<Material>& materials, std::vector<Way> const& ways, std::map<std::uint32_t, Product> const& products)
    {
        constexpr std::size_t MIN_PRODUCTS = 3;
        std::map<std::uint32_t, Material*> byId;
        for (Material& m : materials)
            byId[m.id] = &m;
        std::map<std::uint32_t, std::vector<std::uint32_t>> makes;      // material -> finished goods
        std::map<std::uint32_t, std::set<std::uint32_t>> becomes;       // material -> materials
        std::set<std::pair<std::uint32_t, std::uint32_t>> combined;     // from, to
        // What stands on Crafting Supplies is a finished good that a recipe happens to take: a herb is for the levels of its potions.
        auto finished = [&byId](std::uint32_t id) { auto const itr = byId.find(id); return itr == byId.end() || itr->second->page == SUPPLIES; };
        for (Way const& w : ways)
            for (auto const& [in, count] : w.in)
                if (!byId.count(in) || in == w.out)
                    continue;
                else if (finished(w.out))
                    makes[in].push_back(w.out);
                else if (w.via != TRANSMUTE)
                {
                    becomes[in].insert(w.out);
                    if (w.via == COMBINE)
                        combined.emplace(in, w.out);
                }

        // The levels of what is made from an item, gear or the rest; path: the items on the way here, so that nothing runs in a circle.
        auto levels = [&](auto const& self, std::uint32_t id, bool gear, std::vector<std::uint32_t>& path) -> std::vector<std::uint32_t>
        {
            std::vector<std::uint32_t> out;
            for (std::uint32_t made : makes[id])
                if (auto const itr = products.find(made); itr != products.end() && itr->second.gear == gear && itr->second.level)
                    out.push_back(itr->second.level);
            if (out.size() >= MIN_PRODUCTS || std::find(path.begin(), path.end(), id) != path.end())
                return out;
            path.push_back(id);
            for (std::uint32_t next : becomes[id])
            {
                std::vector<std::uint32_t> const more = self(self, next, gear, path);
                out.insert(out.end(), more.begin(), more.end());
            }
            path.pop_back();
            return out;
        };

        std::map<std::uint32_t, std::uint32_t> middle;      // the median, 0 when nothing tells
        std::set<std::uint32_t> guessed;                    // by the item's own level, or by nothing
        auto bandOf = [](Expansion expansion, std::uint32_t level)
        {
            if (!level)
                return ANY_LEVEL;
            return expansion == NORTHREND ? LEVELS_68 : expansion == OUTLAND ? LEVELS_58 : Band(std::min<std::uint32_t>(LEVELS_51, (level + 9) / 10));
        };
        for (Material& m : materials)
        {
            // Nothing is made from it: no levels to show, and its own level only says on which page of the order by level it stands.
            if (m.expansion == UNRELEASED)
            {
                m.band = bandOf(ExpansionOf(m), m.itemLevel > 1 ? m.itemLevel : 0);
                continue;
            }
            std::vector<std::uint32_t> path;
            std::vector<std::uint32_t> all = levels(levels, m.id, true, path);
            if (all.size() < MIN_PRODUCTS)
            {
                std::vector<std::uint32_t> const rest = levels(levels, m.id, false, path);
                all.insert(all.end(), rest.begin(), rest.end());
            }
            if (all.empty())
            {
                guessed.insert(m.id);
                if (m.itemLevel > 1)    // 1 is no level, only the lowest there is
                    all.push_back(m.itemLevel);
            }
            if (all.empty())
                continue;
            std::sort(all.begin(), all.end());
            std::uint32_t const least = m.expansion == NORTHREND ? 68 : m.expansion == OUTLAND ? 58 : 1;
            std::uint32_t const most = m.expansion == NORTHREND ? 80 : m.expansion == OUTLAND ? 70 : 60;
            m.low = std::clamp(all[all.size() / 4], least, most);
            m.high = std::clamp(all[all.size() * 3 / 4], least, most);
            middle[m.id] = std::clamp(all[all.size() / 2], least, most);
            m.band = bandOf(m.expansion, middle[m.id]);
        }

        // Milled together: one band for the herbs and what they give.
        std::map<std::uint32_t, std::vector<std::uint32_t>> herbs;
        for (Material const& m : materials)
            if (m.page == HERBS && m.set && m.set != m.id && middle.count(m.id) && !Has(m.name, " Pigment"))
                herbs[m.set].push_back(middle[m.id]);
        for (Material& m : materials)
            if (auto const itr = m.page == HERBS && m.set ? herbs.find(m.set) : herbs.end(); itr != herbs.end())
            {
                std::sort(itr->second.begin(), itr->second.end());
                m.band = bandOf(m.expansion, itr->second[itr->second.size() / 2]);
            }

        // Then down the rows, from the start of each.
        std::map<std::uint32_t, std::vector<Material*>> behind;
        std::vector<Material*> open;
        for (Material& m : materials)
            if (m.parent)
                behind[m.parent].push_back(&m);
            else
                open.push_back(&m);
        while (!open.empty())
        {
            Material const* const from = open.back();
            open.pop_back();
            for (Material* m : behind[from->id])
            {
                bool const milled = m->page == HERBS && (from->set || Has(from->name, " Ink"));
                if (guessed.count(m->id))
                {
                    m->low = from->low;
                    m->high = from->high;
                }
                if (milled || guessed.count(m->id) || combined.count({ from->id, m->id }))
                    m->band = from->band;
                open.push_back(m);
            }
        }
    }
}

#endif
