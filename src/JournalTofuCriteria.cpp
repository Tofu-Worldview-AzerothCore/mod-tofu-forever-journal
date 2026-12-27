/*
 * mod-forever-journal, Tofu Worldview fork: how the criteria of an achievement are shown (JournalTofuCriteria.h, claude/cj/achievements.md, Criteria). JournalTofuAchievements.cpp sends it with ACHW and ACH.
 *
 * Released under the MIT License.
 */

#include "JournalTofuCriteria.h"
#include "Journal.h"
#include "JournalTofuGoals.h"
#include "AchievementMgr.h"
#include "DBCFileLoader.h"
#include "DBCStores.h"
#include "DatabaseEnv.h"
#include "DisableMgr.h"
#include "Field.h"
#include "Log.h"
#include "ObjectMgr.h"
#include "QueryResult.h"
#include "SpellInfo.h"
#include "SpellMgr.h"
#include "World.h"
#include <algorithm>
#include <array>
#include <map>
#include <set>
#include <string_view>
#include <tuple>
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace
{
    using namespace Journal;

    constexpr uint32 CATEGORY_PVP = 95;

    // Names by criterion. The data has a developer's note, a wrong text, or nothing for these (Chris, 2026-12-26).
    std::unordered_map<uint32, char const*> const LABELS =
    {
        { 20136, "Kill: Lord Kazzak, before stage 8" }, // Memories of Fel, Frost and Fire
        { 5601, "Pick up: The enemy flag at its base" }, { 5602, "Capture: The flag within 75 seconds" }, { 5603, "Pick up: The enemy flag at its base" }, { 7769, "Capture: The flag within 75 seconds" }, // Quick Cap
        { 1802, "Capture: The flag 3 times without dying" }, { 1824, "Win: Warsong Gulch" }, // Ironman
        { 5605, "Kill: The carrier of the Horde flag" }, { 5606, "Kill: The carrier of the Alliance flag" }, // Save The Day
        { 3693, "Capture: The flag while your side holds all 4 bases" }, // Storm Glory
        { 6800, "Kill: A mounted player in the Field of Strife" }, // The Sickly Gazelle
        { 2400, "Deal damage in: Alterac Valley" }, { 2401, "Deal damage in: Arathi Basin" }, { 2402, "Deal damage in: Warsong Gulch" }, { 2403, "Deal damage in: Eye of the Storm" }, { 5076, "Deal damage in: Strand of the Ancients" }, { 12379, "Deal damage in: Isle of Conquest" }, // Damage Control
        { 3364, "Heal in: Alterac Valley" }, { 3365, "Heal in: Arathi Basin" }, { 3366, "Heal in: Eye of the Storm" }, { 3367, "Heal in: Warsong Gulch" }, { 5077, "Heal in: Strand of the Ancients" }, { 12378, "Heal in: Isle of Conquest" },
        { 1820, "Earn honorable kills in: Arathi Basin" }, { 1821, "Earn honorable kills in: Alterac Valley" }, { 1822, "Earn honorable kills in: Eye of the Storm" }, { 1823, "Earn honorable kills in: Warsong Gulch" }, { 12579, "Earn honorable kills in: Isle of Conquest" }, // The Grim Reaper
        { 3368, "Land killing blows in: Alterac Valley" }, { 3369, "Land killing blows in: Arathi Basin" }, { 3370, "Land killing blows in: Eye of the Storm" }, { 3371, "Land killing blows in: Warsong Gulch" }, { 7623, "Land killing blows in: Strand of the Ancients" }, { 12578, "Land killing blows in: Isle of Conquest" }, // Wrecking Ball
        { 3684, "Land a killing blow: While under Berserking" }, // Bloodthirsty Berserker
        { 3826, "Earn honorable kills: As a Little Helper" }, { 3827, "Earn honorable kills: As a Little Helper" }, { 3828, "Earn honorable kills: As a Little Helper" }, { 3829, "Earn honorable kills: As a Little Helper" }, // With a Little Helper from My Friends
        { 5272, "Throw a snowball at: Cairne Bloodhoof" }, { 9838, "Throw a snowball at: Cairne Bloodhoof" }, { 9839, "Throw a snowball at: Cairne Bloodhoof" }, // Scrooge
        { 10441, "Throw a snowball at: King Magni Bronzebeard" }, { 10442, "Throw a snowball at: King Magni Bronzebeard" }, { 10443, "Throw a snowball at: King Magni Bronzebeard" },
        { 4112, "Dance: In Dalaran" }, // Disturbing the Peace
        { 977, "Reach Exalted: One faction" }, // Somebody Likes Me
        { 2341, "Visit: A barber shop" }, // Shave and a Haircut
        { 2358, "Roll: 100 on Greed, item level 185 or higher" }, { 2412, "Roll: 100 on Need, item level 185 or higher" }, // Greedy, Needy
        { 3879, "Kill: A player under Berserking" }, { 3880, "Kill: A player under Speed" }, // Take a Chill Pill, Not So Fast
        { 8758, "Win: Within 4 minutes" }, { 8759, "Win: Within 4 minutes" }, // Storm the Beach
        { 5258, "Set off: Landmines" }, // Mine Sweeper
        { 6261, "Dance with: Another snowman in Dalaran" }, // A Frosty Shake
        { 7704, "Kill: Players from a vehicle or cannon in Wintergrasp" }, // Vehicular Gnomeslaughter
        { 9858, "Kiss: A player in an Elegant Dress" }, // Blushing Bride
        { 9598, "Reach: Level 40" }, { 9619, "Learn: Dual Talent Specialization" }, // Dual Talent Specialization
        { 9798, "Win: A mounted duel" }, // Tilted!
        { 10619, "Destroy: A turret of Flame Leviathan" }, { 10620, "Destroy: A turret of Flame Leviathan" }, // Take Out Those Turrets
        { 10066, "Kill: Dark Rune Guardians with Flame Breath" }, { 10067, "Kill: Dark Rune Guardians with Flame Breath" }, // Iron Dwarf, Medium Rare
        { 10305, "Defeat: Thorim, unhurt by Lightning Charge" }, { 10309, "Defeat: Thorim, unhurt by Lightning Charge" }, // Don't Stand in the Lightning
        { 10720, "Kill: All three Elders within 15 seconds" }, { 10721, "Kill: All three Elders within 15 seconds" }, // Lumberjacked
        { 10394, "Kill: Freya's adds within 10 seconds" }, { 10395, "Kill: Freya's adds within 10 seconds" }, { 10396, "Kill: Freya's adds within 10 seconds" }, { 10397, "Kill: Freya's adds within 10 seconds" }, // Deforestation
        { 10187, "Kiss: Sara" }, { 10189, "Kiss: Sara" }, // Kiss and Make Up
        { 10450, "Defeat: Mimiron" }, { 10463, "Defeat: Mimiron" }, // Firefighter
        { 11778, "Defeat: Twin Val'kyr" }, { 12258, "Defeat: Twin Val'kyr" }, { 11818, "Defeat: Twin Val'kyr" }, { 11860, "Defeat: Twin Val'kyr" }, // Salt and Pepper
        { 13033, "Defeat: Blood Prince Council" }, { 13034, "Defeat: Blood Prince Council" }, { 12969, "Defeat: Blood Prince Council" }, { 13032, "Defeat: Blood Prince Council" }, // The Orb Whisperer
        { 11128, "Kill: 40 Wild Turkeys in a row" }, // The Turkinator
        { 11168, "Throw: Cranberry Chutney" }, { 11178, "Throw: Pumpkin Pie" }, { 11179, "Throw: Spice Bread Stuffing" }, { 11180, "Throw: Candied Sweet Potatoes" }, { 11181, "Throw: Slow-Roasted Turkey" }, // "FOOD FIGHT!"
        { 11803, "Defeat: Faction Champions within 60 seconds" }, { 11804, "Defeat: Faction Champions within 60 seconds" }, { 11799, "Defeat: Faction Champions within 60 seconds" }, { 11800, "Defeat: Faction Champions within 60 seconds" }, // Resilience Will Fix It
        { 11789, "Defeat: The Black Knight" }, // I've Had Worse
        { 12280, "Defeat: Acidmaw and Dreadscale within 10 seconds" }, { 12281, "Defeat: Acidmaw and Dreadscale within 10 seconds" }, { 12278, "Defeat: Acidmaw and Dreadscale within 10 seconds" }, { 12279, "Defeat: Acidmaw and Dreadscale within 10 seconds" }, // Not One, But Two Jormungars
        { 12018, "Defeat: Archavon, Emalon, and Koralon within 60 seconds" }, { 12019, "Defeat: Archavon, Emalon, and Koralon within 60 seconds" }, // Earth, Wind & Fire
        { 12756, "Escape from: The Lich King" }, // We're Not Retreating; We're Advancing in a Different Direction.
        { 12778, "Defeat: Deathbringer Saurfang" }, { 13035, "Defeat: Deathbringer Saurfang" }, { 13036, "Defeat: Deathbringer Saurfang" }, { 13037, "Defeat: Deathbringer Saurfang" }, // I've Gone and Made a Mess
        { 12978, "Defeat: Valithria Dreamwalker" }, { 12979, "Defeat: Valithria Dreamwalker" }, { 12971, "Defeat: Valithria Dreamwalker" }, { 12980, "Defeat: Valithria Dreamwalker" }, // Portal Jockey
        { 10742, "Complete: Daily quests for the Venomhide Hatchling" }, // Venomhide Ravasaur
        { 420, "Defend: 50 towers" }, // Tower Defense
        { 978, "Reach Exalted: 5 factions" }, // 5 Exalted Reputations
        { 979, "Reach Exalted: 10 factions" }, // 10 Exalted Reputations
        { 980, "Reach Exalted: 15 factions" }, // 15 Exalted Reputations
        { 981, "Reach Exalted: 20 factions" }, // 20 Exalted Reputations
        { 984, "Reach Exalted: 25 factions" }, // 25 Exalted Reputations
        { 985, "Reach Exalted: 30 factions" }, // 30 Exalted Reputations
        { 2428, "Reach Exalted: 35 factions" }, // 35 Exalted Reputations
        { 2429, "Reach Exalted: 40 factions" }, // 40 Exalted Reputations
        { 3209, "Turn into: Bat" }, { 3210, "Turn into: Ghost" }, { 3211, "Turn into: Leper Gnome" }, { 3212, "Turn into: Ninja" }, { 3213, "Turn into: Pirate" }, { 3214, "Turn into: Skeleton" }, { 3215, "Turn into: Wisp" }, // The Masquerade
        { 3353, "Capture: The flag 3 times without dying" }, // Bound for Glory
        { 3822, "Be: The last man standing" }, // Last Man Standing
        { 3931, "Kiss: Sraaz" }, { 4227, "Throw rose petals at: Jeremiah Payson" }, { 3929, "Kiss: Jeremiah Payson" }, { 12859, "Throw rose petals at: Sraaz" }, // Flirt With Disaster
        { 6799, "Use: First Aid on a player below 5% health" }, // Ultimate Triage
        { 9058, "Log in: During the 4th anniversary event" }, // WoW's 4th Anniversary
        { 10405, "Destroy: An Assault Bot" }, // Not-So-Friendly Fire (25 player)
        { 10406, "Destroy: An Assault Bot" }, // Not-So-Friendly Fire (10 player)
        { 10858, "Kill: Steelforged Defenders" }, // Dwarfageddon (10 player)
        { 10860, "Kill: Steelforged Defenders" }, // Dwarfageddon (25 player)
        { 12066, "Use: Bombs on enemy gates" }, // A-bomb-inable
        { 12067, "Use: Bombs on enemy gates" }, // A-bomb-ination
        { 12114, "Destroy: Vehicles" }, { 12068, "Kill: Players" }, // Mowed Down
        { 12116, "Kill: Swarm Scarabs" }, // The Traitor King (10 player)
        { 12132, "Disarm: Bombs" }, // Cut the Blue Wire... No the Red Wire!
        { 12183, "Kill: Players" }, // Glaive Grave
        { 12198, "Kill: Swarm Scarabs" }, // The Traitor King (25 player)
        { 12562, "Log in: During the 5th anniversary event" }, // WoW's 5th Anniversary
        { 6626, "Set out a Great Feast in: Alterac Valley" }, { 6627, "Set out a Great Feast in: Arathi Basin" }, { 6628, "Set out a Great Feast in: Warsong Gulch" }, { 6629, "Set out a Great Feast in: Strand of the Ancients" }, { 6630, "Set out a Great Feast in: Eye of the Storm" }, // Dinner Impossible
        { 7177, "Kill Ley-Guardian Eregos on: Amber Drake" }, { 7178, "Kill Ley-Guardian Eregos on: Emerald Drake" }, { 7179, "Kill Ley-Guardian Eregos on: Ruby Drake" }, // Experienced Drake Rider
        { 10046, "Defeat Flame Leviathan in: Salvaged Chopper" }, { 10049, "Defeat Flame Leviathan in: Salvaged Chopper" }, { 10047, "Defeat Flame Leviathan in: Salvaged Siege Engine" }, { 10050, "Defeat Flame Leviathan in: Salvaged Siege Engine" }, { 10048, "Defeat Flame Leviathan in: Salvaged Demolisher" }, { 10051, "Defeat Flame Leviathan in: Salvaged Demolisher" }, // Three Car Garage
        { 10543, "Defeat Mimiron unhurt by: A Proximity Mine" }, { 10546, "Defeat Mimiron unhurt by: A Proximity Mine" }, { 10544, "Defeat Mimiron unhurt by: A Rocket Strike" }, { 10547, "Defeat Mimiron unhurt by: A Rocket Strike" }, { 10545, "Defeat Mimiron unhurt by: A Bomb Bot" }, { 10548, "Defeat Mimiron unhurt by: A Bomb Bot" }, // Set Up Us the Bomb
        { 3622, "Fish up: The Lurker Below" }, { 6798, "Earn: An honorable kill" }, { 10304, "Defeat: Thorim while buffed with Aura of Celerity" },
        // The client shows these with another achievement's name.
        { 6624, "Our Daily Bread" }, { 6625, "Our Daily Bread" }, { 5666, "Master Angler of Azeroth" }, { 11258, "Now We're Cookin'" }, { 11267, "Now We're Cookin'" },
        { 10031, "The Siege of Ulduar (25 player)" }, { 10032, "The Antechamber of Ulduar (25 player)" }, { 10033, "The Keepers of Ulduar (25 player)" }, { 10034, "The Descent into Madness (25 player)" },
    };

    // What to do for the criteria of one achievement, where the kind of criterion doesn't say it (a spell, an emote, a player). The text or the name of the criterion follows.
    std::unordered_map<uint32, char const*> const ACTIONS =
    {
        { 388, "Kill 50 enemy players in" }, { 1006, "Kill 50 enemy players in" }, // City Defender
        { 604, "Kill 5 enemy players in" }, // Wrath of the Alliance
        { 603, "Kill 5 enemy players in" }, // Wrath of the Horde
        { 2199, "Kill 10 enemy players in" }, // Wintergrasp Ranger
        { 213, "Kill" }, // Stormtrooper
        { 206, "Kill" }, { 1252, "Kill" }, // Supreme Defender
        { 3855, "Kill" }, // Glaive Grave
        { 3850, "Kill" }, // Mowed Down
        { 1183, "Drink" }, // Brew of the Year
        { 283, "Turn into" }, // The Masquerade
        { 1777, "Cook" }, { 1778, "Cook" }, { 1779, "Cook" }, // The Northrend Gourmet
        { 1800, "Cook" }, // The Outland Gourmet
        { 1688, "Cook" }, // The Winter Veil Gourmet
        { 3558, "Pass" }, // Sharing is Caring
        { 3576, "Cook" }, { 3577, "Cook" }, // Now We're Cookin'
        { 1701, "Eat" }, // Be Mine!
        { 144, "Fish up" }, // The Lurker Above
        { 1254, "Kill" }, // Friend or Fowl?
        { 409, "Be" }, // Last Man Standing
        { 2836, "Defeat the champion of" }, // Lance a Lot
        { 3802, "Defeat the memory of" }, // Argent Confessor
        { 3847, "Drive" }, // Four Car Garage
        { 3856, "Destroy" }, { 4256, "Destroy" }, // Demolition Derby
        { 3854, "Enter" }, // Back Door Job
        { 2419, "Let your pet meet another rabbit in" }, { 2497, "Let your pet meet another rabbit in" }, // Spring Fling
        { 2436, "Lay petals in" }, // Desert Rose
        { 1801, "Brew" }, // Captain Rumsey's Lager
        { 288, "Get" }, // Out With It
        { 277, "Eat" }, // 'Tis the Season
        { 291, "Turn into a pumpkin" }, // Check Your Head
        { 2422, "Give bunny ears to" }, // Shake Your Bunny-Maker
        { 3559, "Shoot" }, // Turkey Lurkey
        { 1699, "Throw rose petals at" }, // Fistful of Love
        { 1687, "Throw snowflakes at" }, // Let It Snow
        { 4436, "Shoot" }, { 4437, "Shoot" }, // BB King
        { 1685, "Use mistletoe on" }, { 1686, "Use mistletoe on" }, // Bros. Before Ho Ho Ho's
        { 1279, "Woo" }, { 1280, "Woo" }, // Flirt With Disaster
        { 141, "Use" }, // Ultimate Triage
        { 272, "Juggle" }, // Torch Juggler
        { 3556, "Feast in" }, { 3557, "Feast in" }, // Pilgrim's Paunch
        { 3580, "Sit at a table in" }, { 3581, "Sit at a table in" }, // Pilgrim's Peril
        { 1291, "Enjoy" }, // Lonely?
        { 2927, "Survive" }, { 2928, "Survive" }, // Hot Pocket
        { 3015, "See the vision of" }, { 3016, "See the vision of" }, // In His House He Waits Dreaming
        { 1206, "/love" }, // To All The Squirrels I've Loved Before
        { 2557, "/love" }, // To All The Squirrels Who Shared My Life
        { 1704, "/pity in" }, // I Pitied The Fool
        { 1956, "Read" }, // Higher Learning
        { 1244, "Read" }, // Well Read
        { 964, "Fall" }, // Going Down?
        { 1260, "Fall" }, // Drunken Stupor
        { 3848, "Use" }, // A-bomb-inable
        { 3849, "Use" }, // A-bomb-ination
        { 3852, "Disarm" }, // Cut the Blue Wire... No the Red Wire!
        { 3097, "Kill" }, { 3098, "Kill" }, // Dwarfageddon
        { 3800, "Kill" }, { 3816, "Kill" }, // The Traitor King
        { 4535, "Defeat" }, { 4611, "Defeat" }, // Full House
        { 2995, "Kill" }, { 3138, "Kill" }, // Not-So-Friendly Fire
        { 557, "Equip a superior" }, // Superior
        { 556, "Equip an epic" }, // Epic
        { 150, "Fish in" }, // The Fishing Diplomat
        { 2398, "Log in" }, // WoW's 4th Anniversary
        { 4400, "Log in" }, // WoW's 5th Anniversary
        { 4496, "Reach" }, // It's Over Nine Thousand!
        { 260, "Brew" }, // Charming
    };

    // First words of a stock text that are the action.
    constexpr char const* VERBS[] = { "Pick up", "Allow", "Assault", "Attack", "Become", "Capture", "Catch", "Claim", "Close", "Complete", "Create", "Dance", "Defeat", "Defend", "Deliver", "Destroy", "Disarm", "Eat", "Force", "Gain", "Get", "Hug", "Kill", "Lay", "Loot", "Make", "Obtain", "Plant", "Purchase", "Reach", "Rescue", "Return", "Survive", "Take", "Win" };

    // The length of the action a text starts with, 0 for none.
    std::size_t VerbOf(std::string const& text)
    {
        for (std::string_view const verb : VERBS)
            if (text.size() > verb.size() + 1 && text.compare(0, verb.size(), verb) == 0 && text[verb.size()] == ' ')
                return verb.size();
        return 0;
    }

    std::string Upper(std::string text)
    {
        if (!text.empty() && text[0] >= 'a' && text[0] <= 'z')
            text[0] -= 32;
        return text;
    }

    constexpr uint32 FIRST_OF_OURS = 60010; // criteria from here on are the server's own (tools/tofu-achievements/ranges.tsv), whose texts are written that way

    // "Action: target" already.
    bool IsWhole(std::string const& text)
    {
        std::size_t const at = text.find(": ");
        return at != std::string::npos && at > 1 && at <= 40;
    }

    std::string Action(AchievementCriteriaEntry const* c)
    {
        if (auto itr = ACTIONS.find(c->referredAchievement); itr != ACTIONS.end())
            return itr->second;
        switch (c->requiredType)
        {
            case ACHIEVEMENT_CRITERIA_TYPE_KILL_CREATURE: return "Kill";
            case ACHIEVEMENT_CRITERIA_TYPE_WIN_BG:
            case ACHIEVEMENT_CRITERIA_TYPE_WIN_ARENA:
            case ACHIEVEMENT_CRITERIA_TYPE_WIN_RATED_ARENA:
            case ACHIEVEMENT_CRITERIA_TYPE_WIN_DUEL: return "Win";
            case ACHIEVEMENT_CRITERIA_TYPE_REACH_LEVEL:
            case ACHIEVEMENT_CRITERIA_TYPE_HIGHEST_PERSONAL_RATING:
            case ACHIEVEMENT_CRITERIA_TYPE_HIGHEST_TEAM_RATING: return "Reach";
            case ACHIEVEMENT_CRITERIA_TYPE_COMPLETE_ACHIEVEMENT: return "Earn";
            case ACHIEVEMENT_CRITERIA_TYPE_COMPLETE_QUEST: return "Complete the quest";
            case ACHIEVEMENT_CRITERIA_TYPE_COMPLETE_QUEST_COUNT:
            case ACHIEVEMENT_CRITERIA_TYPE_COMPLETE_DAILY_QUEST_DAILY:
            case ACHIEVEMENT_CRITERIA_TYPE_COMPLETE_DAILY_QUEST: return "Complete";
            case ACHIEVEMENT_CRITERIA_TYPE_COMPLETE_QUESTS_IN_ZONE: return "Complete the quests of";
            case ACHIEVEMENT_CRITERIA_TYPE_COMPLETE_BATTLEGROUND:
            case ACHIEVEMENT_CRITERIA_TYPE_PLAY_ARENA: return "Play";
            case ACHIEVEMENT_CRITERIA_TYPE_FALL_WITHOUT_DYING: return "Fall";
            case ACHIEVEMENT_CRITERIA_TYPE_HONORABLE_KILL_AT_AREA: return "Earn honorable kills in";
            case ACHIEVEMENT_CRITERIA_TYPE_EARN_HONORABLE_KILL:
            case ACHIEVEMENT_CRITERIA_TYPE_HONORABLE_KILL: return "Earn";
            case ACHIEVEMENT_CRITERIA_TYPE_HK_CLASS:
            case ACHIEVEMENT_CRITERIA_TYPE_HK_RACE:
            case ACHIEVEMENT_CRITERIA_TYPE_SPECIAL_PVP_KILL: return "Kill a player";
            case ACHIEVEMENT_CRITERIA_TYPE_REACH_SKILL_LEVEL:
            case ACHIEVEMENT_CRITERIA_TYPE_LEARN_SKILL_LEVEL: return "Raise";
            case ACHIEVEMENT_CRITERIA_TYPE_LEARN_SPELL:
            case ACHIEVEMENT_CRITERIA_TYPE_LEARN_SKILLLINE_SPELLS:
            case ACHIEVEMENT_CRITERIA_TYPE_LEARN_SKILL_LINE: return "Learn";
            case ACHIEVEMENT_CRITERIA_TYPE_OWN_ITEM: return "Own";
            case ACHIEVEMENT_CRITERIA_TYPE_LOOT_ITEM: return "Loot";
            case ACHIEVEMENT_CRITERIA_TYPE_EQUIP_ITEM: return "Equip";
            case ACHIEVEMENT_CRITERIA_TYPE_USE_ITEM:
            {
                ItemTemplate const* proto = sObjectMgr->GetItemTemplate(c->use_item.itemID);
                return proto && proto->Class == ITEM_CLASS_CONSUMABLE && proto->SubClass == ITEM_SUBCLASS_FOOD ? "Eat or drink" : "Use";
            }
            case ACHIEVEMENT_CRITERIA_TYPE_USE_GAMEOBJECT: return "Use";
            case ACHIEVEMENT_CRITERIA_TYPE_FISH_IN_GAMEOBJECT: return "Fish in";
            case ACHIEVEMENT_CRITERIA_TYPE_LOOT_TYPE: return "Fish up";
            case ACHIEVEMENT_CRITERIA_TYPE_EXPLORE_AREA: return "Explore";
            case ACHIEVEMENT_CRITERIA_TYPE_OWN_RANK: return "Reach the rank";
            case ACHIEVEMENT_CRITERIA_TYPE_BUY_BANK_SLOT: return "Buy";
            case ACHIEVEMENT_CRITERIA_TYPE_GAIN_REPUTATION: return "Reach " + Criteria::StandingName(c->gain_reputation.reputationAmount) + " with";
            case ACHIEVEMENT_CRITERIA_TYPE_GAIN_EXALTED_REPUTATION: return "Reach Exalted";
            case ACHIEVEMENT_CRITERIA_TYPE_EQUIP_EPIC_ITEM: return "Equip";
            case ACHIEVEMENT_CRITERIA_TYPE_MONEY_FROM_QUEST_REWARD: return "Earn";
            case ACHIEVEMENT_CRITERIA_TYPE_ON_LOGIN: return "Hold the title";
            case ACHIEVEMENT_CRITERIA_TYPE_LOOT_MONEY: return "Loot";
            case ACHIEVEMENT_CRITERIA_TYPE_EARN_ACHIEVEMENT_POINTS: return "Earn";
            case ACHIEVEMENT_CRITERIA_TYPE_USE_LFD_TO_GROUP_WITH_PLAYERS: return "Group through the Dungeon Finder";
            case ACHIEVEMENT_CRITERIA_TYPE_CAST_SPELL:
            case ACHIEVEMENT_CRITERIA_TYPE_CAST_SPELL2: return "Use";
            case ACHIEVEMENT_CRITERIA_TYPE_BE_SPELL_TARGET:
            case ACHIEVEMENT_CRITERIA_TYPE_BE_SPELL_TARGET2: return "Defeat"; // nearly all are bosses that a spell credits
            case ACHIEVEMENT_CRITERIA_TYPE_KNOWN_FACTIONS: return "Meet";
            default: return "Complete";
        }
    }

    // Options without a source here, each among others that have one (Chris, 2026-12-26).
    std::unordered_set<uint32> const NO_SOURCE =
    {
        5276, // The Old Gnome and the Sea: Barrelhead Goby School
        6207, // Have Keg, Will Travel: Brewfest Kodo
        2897, 2898, 2922, 2932, 12599, // Ten Tabards and Twenty-Five Tabards (621, 1020, and 1021)
        4851, 4939, 769, 770, 794, 795, 6250, 6252, 8739, 11223, // 694, 693, 700, 701, 1689, and 3618
        6460, 6473, 6523, 6526, 6542, 6570, 6919, 6986, 7028, 7045, 7099, 7108, 7110, 7951, 7988, 8709, // Tastes Like Chicken (347 and 1832)
        6452, 6942, 6946, 6954, 8871, 8999, 9000, 9013, // It's Happy Hour Somewhere (346 and 1833)
    };

    // Achievements only a Progression character can earn, and the stage at which even that ends (Chris, 2026-12-26).
    std::map<uint32, uint8> const GONE_AT = { { 425, 13 }, { 430, 13 }, { 432, 18 }, { 533, 13 }, { 684, 13 }, { 879, 2 }, { 2019, 16 }, { 2079, 8 }, { 2116, 7 }, { 2456, 13 }, { 9391, 8 }, { 60388, 8 }, { 61600, 2 }, { 61601, 2 }, { 61659, 13 }, { 61855, 13 }, { 61856, 13 } };

    // Pairs that count as one although the five opposing champions have other names on each side: both Trials of the Champion.
    std::map<uint32, uint32> const SAME_BY_HAND = { { 4296, 3778 }, { 4298, 4297 } };

    std::unordered_map<uint32, std::string> sTexts;
    std::set<uint32> sSame;

    // A criterion as text, for comparing two achievements; one that asks for a merged achievement reads as its partner's.
    using Conditions = std::unordered_map<uint32, std::vector<std::string>>;
    std::string Print(AchievementCriteriaEntry const* c, Conditions const& conditions, std::map<uint32, uint32> const& partner)
    {
        uint32 asset = c->raw.field3;
        if (c->requiredType == ACHIEVEMENT_CRITERIA_TYPE_COMPLETE_ACHIEVEMENT)
            if (auto itr = partner.find(asset); itr != partner.end())
                asset = itr->second;
        std::string out = std::to_string(c->requiredType) + ":" + std::to_string(asset) + ":" + std::to_string(c->raw.count) + ":" + std::to_string(c->timeLimit);
        if (auto itr = conditions.find(c->ID); itr != conditions.end())
            for (std::string const& d : itr->second)
                out += "|" + d;
        return out;
    }

    std::vector<std::string> PrintAll(AchievementEntry const* ach, Conditions const& conditions, std::map<uint32, uint32> const& partner)
    {
        std::vector<std::string> out;
        if (AchievementCriteriaEntryList const* criteria = sAchievementMgr->GetAchievementCriteriaByAchievement(ach->refAchievement ? ach->refAchievement : ach->ID))
            for (AchievementCriteriaEntry const* c : *criteria)
                out.push_back(Print(c, conditions, partner));
        std::sort(out.begin(), out.end());
        return out;
    }

    bool IsPvp(uint32 category)
    {
        for (uint8 depth = 0; depth < 8; ++depth)
        {
            if (category == CATEGORY_PVP)
                return true;
            AchievementCategoryEntry const* entry = sAchievementCategoryStore.LookupEntry(category);
            if (!entry || entry->parentCategory < 0 || uint32(entry->parentCategory) == category)
                return false;
            category = uint32(entry->parentCategory);
        }
        return false;
    }

    // Finds the achievements that are the very same for both factions. A meta over merged ones is compared after them, so this runs until nothing new is found.
    void FindSame()
    {
        sSame.clear();
        Conditions conditions;
        if (QueryResult result = WorldDatabase.Query("SELECT criteria_id, type, value1, value2, ScriptName FROM achievement_criteria_data ORDER BY criteria_id, type, value1, value2, ScriptName"))
        {
            do
            {
                Field* f = result->Fetch();
                conditions[f[0].Get<uint32>()].push_back(std::to_string(f[1].Get<uint32>()) + "," + std::to_string(f[2].Get<uint32>()) + "," + std::to_string(f[3].Get<uint32>()) + "," + f[4].Get<std::string>());
            } while (result->NextRow());
        }
        // Same name, category, and points on both sides, one of each.
        std::map<std::tuple<std::string, uint32, uint32>, std::array<std::vector<AchievementEntry const*>, 2>> named;
        for (uint32 id = 0; id < sAchievementStore.GetNumRows(); ++id)
            if (AchievementEntry const* ach = sAchievementStore.LookupEntry(id))
                if ((ach->requiredFaction == 0 || ach->requiredFaction == 1) && !(ach->flags & (ACHIEVEMENT_FLAG_HIDDEN | ACHIEVEMENT_FLAG_COUNTER)) && !Goals::IsChallenge(id) && !IsPvp(ach->categoryId))
                    named[{ DbcString(ach->name), ach->categoryId, ach->points }][ach->requiredFaction].push_back(ach);
        std::map<uint32, uint32> partner; // Alliance achievement -> Horde achievement
        for (auto const& [horde, alliance] : SAME_BY_HAND)
            if (sAchievementStore.LookupEntry(horde) && sAchievementStore.LookupEntry(alliance))
                partner[alliance] = horde;
        for (bool found = true; found;)
        {
            found = false;
            for (auto const& [key, sides] : named)
            {
                if (sides[0].size() != 1 || sides[1].size() != 1)
                    continue;
                AchievementEntry const* horde = sides[0].front();
                AchievementEntry const* alliance = sides[1].front();
                if (partner.count(alliance->ID) || horde->count != alliance->count || horde->flags != alliance->flags)
                    continue;
                std::vector<std::string> const a = PrintAll(alliance, conditions, partner);
                if (!a.empty() && a == PrintAll(horde, conditions, partner))
                {
                    partner[alliance->ID] = horde->ID;
                    found = true;
                }
            }
        }
        for (auto const& [alliance, horde] : partner)
            sSame.insert({ alliance, horde });
    }

    void LoadTexts()
    {
        sTexts.clear();
        // id, 8 numbers, 16 names and their mask, 4 numbers, the order: AchievementCriteriafmt in the core's DBCfmt.h.
        constexpr char FORMAT[] = "niiiiiiiixxxxxxxxxxxxxxxxxiiiix";
        constexpr std::size_t FIRST_NAME = 9;
        std::string const path = sWorld->GetDataPath() + "dbc/Achievement_Criteria.dbc";
        DBCFileLoader file;
        if (file.Load(path.c_str(), FORMAT))
        {
            for (uint32 i = 0; i < file.GetNumRows(); ++i)
            {
                DBCFileLoader::Record const row = file.getRecord(i);
                if (char const* text = row.getString(FIRST_NAME); text && *text)
                    sTexts[row.getUInt(0)] = text;
            }
        }
        else
            LOG_ERROR("module", "Journal: could not read {}; criteria without a name show their achievement's name.", path);
        if (QueryResult result = WorldDatabase.Query("SELECT `ID`, `Description_Lang_enUS` FROM `achievement_criteria_dbc`"))
        {
            do
            {
                Field* f = result->Fetch();
                sTexts[f[0].Get<uint32>()] = f[1].IsNull() ? "" : f[1].Get<std::string>();
            } while (result->NextRow());
        }
    }
}

namespace Journal::Criteria
{
    std::string StandingName(uint32 amount)
    {
        // Reputation totals from neutral 0 (ReputationMgr.h): friendly 3000, honored 9000, revered 21000, exalted 42000.
        if (amount >= 42000) return "Exalted";
        if (amount >= 21000) return "Revered";
        if (amount >= 9000) return "Honored";
        if (amount >= 3000) return "Friendly";
        return std::to_string(amount) + " reputation";
    }

    void Load()
    {
        LoadTexts();
        FindSame();
    }

    std::string Label(uint32 criterion)
    {
        auto itr = LABELS.find(criterion);
        return itr != LABELS.end() ? itr->second : "";
    }

    std::string Sentence(AchievementCriteriaEntry const* c, std::string const& name, bool isText)
    {
        if ((LABELS.count(c->ID) || c->ID >= FIRST_OF_OURS || (c->requiredType == ACHIEVEMENT_CRITERIA_TYPE_KILL_CREATURE && Goals::IsMadeUpAsset(c->kill_creature.creatureID))) && isText && IsWhole(name))
            return name;
        if (c->requiredType == ACHIEVEMENT_CRITERIA_TYPE_REACH_LEVEL)
            return "Reach: Level " + std::to_string(c->reach_level.level);
        if (isText && !ACTIONS.count(c->referredAchievement))
            if (std::size_t const verb = VerbOf(name))
                return name.substr(0, verb) + ": " + Upper(name.substr(verb + 1));
        return Action(c) + ": " + Upper(name);
    }

    std::string KillText(uint32 criterion)
    {
        std::string const text = Text(criterion);
        return VerbOf(text) ? text : "";
    }

    std::string Text(uint32 criterion)
    {
        auto itr = sTexts.find(criterion);
        if (itr == sTexts.end())
            return "";
        std::string text = itr->second;
        text.erase(0, text.find_first_not_of(" \t\r\n"));
        text.erase(text.find_last_not_of(" \t\r\n") + 1);
        return text.find_first_not_of("0123456789") == std::string::npos ? "" : text; // a bare number is a developer's spell id
    }

    bool IsPlaceholder(std::string const& name)
    {
        return name.find("NPC Equip") != std::string::npos || name.find("QUEST FLAG") != std::string::npos;
    }

    bool IsOff(uint32 criterion)
    {
        return sDisableMgr->IsDisabledFor(DISABLE_TYPE_ACHIEVEMENT_CRITERIA, criterion, nullptr);
    }

    bool HasNoSource(uint32 criterion)
    {
        return NO_SOURCE.count(criterion) > 0;
    }

    uint32 TaughtBy(uint32 item)
    {
        ItemTemplate const* proto = sObjectMgr->GetItemTemplate(item);
        if (!proto)
            return 0;
        for (_Spell const& spell : proto->Spells)
            if (spell.SpellId > 0 && spell.SpellTrigger == ITEM_SPELLTRIGGER_LEARN_SPELL_ID)
                return uint32(spell.SpellId);
        // An item whose use is the mount or pet itself.
        return proto->Spells[0].SpellId > 0 ? uint32(proto->Spells[0].SpellId) : 0;
    }

    uint8 GoneAt(uint32 achievement)
    {
        auto itr = GONE_AT.find(achievement);
        return itr != GONE_AT.end() ? itr->second : 0;
    }

    bool IsSame(uint32 achievement)
    {
        return sSame.count(achievement) > 0;
    }
}
