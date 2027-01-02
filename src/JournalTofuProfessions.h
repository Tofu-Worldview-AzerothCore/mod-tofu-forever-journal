/*
 * mod-forever-journal, Tofu Worldview fork: the server's recipes by profession, the one list that the Professions tab shows and the profession achievements count (Chris, 2026-12-26; claude/cj/professions.md). Built once at startup from the server's own data (JournalTofuProfessions.cpp), read-only after it, so any thread may read it.
 *
 * A character knows a recipe or doesn't; nothing here is stored. What an account knows is the union of what its characters know at that moment (Journal::Account, KIND_SPELL), so a recipe leaves the count when its character unlearns the profession, moves to another account, or is deleted.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_PROFESSIONS_H
#define MOD_JOURNAL_TOFU_PROFESSIONS_H

#include "Define.h"
#include <string>
#include <vector>

class Player;
struct ItemTemplate;

namespace Journal::Recipes
{
    // The Professions tab's subtabs.
    enum Group : uint8 { PRIMARY = 1, SECONDARY = 2, OTHER = 3 };

    // Skill lines (SkillLine.dbc).
    enum Skill : uint32
    {
        POISONS        = 40,    // no recipe in 3.3.5a: the poisons a rogue buys, each usable from a level on
        FIRST_AID      = 129,
        BLACKSMITHING  = 164,
        LEATHERWORKING = 165,
        ALCHEMY        = 171,
        HERBALISM      = 182,
        COOKING        = 185,
        MINING         = 186,
        TAILORING      = 197,
        ENGINEERING    = 202,
        ENCHANTING     = 333,
        FISHING        = 356,
        SKINNING       = 393,
        LOCKPICKING    = 633,
        JEWELCRAFTING  = 755,
        RIDING         = 762,
        INSCRIPTION    = 773,
        RUNEFORGING    = 776,
    };

    struct Profession { uint32 skill; Group group; };

    // The professions with recipes, in the order of the tab.
    constexpr Profession PROFESSIONS[] =
    {
        { ALCHEMY, PRIMARY }, { BLACKSMITHING, PRIMARY }, { ENCHANTING, PRIMARY }, { ENGINEERING, PRIMARY }, { INSCRIPTION, PRIMARY }, { JEWELCRAFTING, PRIMARY }, { LEATHERWORKING, PRIMARY }, { MINING, PRIMARY }, { TAILORING, PRIMARY },
        { COOKING, SECONDARY }, { FIRST_AID, SECONDARY },
        { RUNEFORGING, OTHER }, { POISONS, OTHER },
    };

    // The professions of the tab with a skill and no recipes.
    constexpr Profession GATHERING[] = { { HERBALISM, PRIMARY }, { SKINNING, PRIMARY }, { FISHING, SECONDARY } };

    // Every specialization, in the order the tab shows them. One character may have all of them.
    struct Specialization { uint32 skill; uint32 spell; };
    constexpr Specialization SPECIALIZATIONS[] =
    {
        { ALCHEMY, 28672 }, { ALCHEMY, 28677 }, { ALCHEMY, 28675 },     // Transmutation, Elixir, and Potion Master
        { BLACKSMITHING, 9788 }, { BLACKSMITHING, 9787 }, { BLACKSMITHING, 17041 }, { BLACKSMITHING, 17040 }, { BLACKSMITHING, 17039 },   // Armorsmith, Weaponsmith, Master Axesmith, Hammersmith, and Swordsmith
        { ENGINEERING, 20219 }, { ENGINEERING, 20222 },                 // Gnomish and Goblin Engineer
        { LEATHERWORKING, 10656 }, { LEATHERWORKING, 10658 }, { LEATHERWORKING, 10660 },   // Dragonscale, Elemental, and Tribal
        { TAILORING, 26798 }, { TAILORING, 26801 }, { TAILORING, 26797 },   // Mooncloth, Shadoweave, and Spellfire
    };

    constexpr int8 BOTH_TEAMS = -1;

    // One way a recipe reaches a character: a row of SkillLineAbility.dbc. A mask of 0 is everyone.
    struct Way
    {
        uint32 raceMask = 0;
        uint32 classMask = 0;
        bool automatic = false;     // learned on its own with the skill
    };

    // Why nobody can learn a recipe (Chris, 2026-12-26: tracked, never counted).
    enum class Missing : uint8
    {
        NOT = 0,
        TEACHER = 1,    // no trainer, item, or quest teaches it
        ITEM = 2,       // its recipe item exists, but nothing gives it
        UNLISTED = 3,   // no profession has it: it has no SkillLineAbility row
        CRAFT = 4,      // its craft is gone from the game's data, and only the item is left
    };
    // What such a recipe would make.
    enum class Product : uint8
    {
        FINISHED = 1,   // an item or enchant with its own data
        EMPTY = 2,      // a name and a picture: it does nothing
        MIXED_UP = 3,   // points at something else than its name says
    };

    struct Recipe
    {
        uint32 spell = 0;
        uint32 item = 0;            // the item it makes; 0 for none (an enchant, a research spell, a rune)
        uint32 count = 1;           // how many one craft makes
        uint32 learnAt = 0;         // the skill it can be learned at, by its trainer, its recipe item, or its discovery
        uint32 yellow = 0;
        uint32 gray = 0;
        int8 team = BOTH_TEAMS;     // TeamId when the other faction's characters cannot learn it
        uint8 era = 0;              // the progression stage it opens at
        uint32 discoveredBy = 0;    // the spell whose casts discover it (skill_discovery_template), with discovery set
        bool discovery = false;
        Missing missing = Missing::NOT;
        Product product = Product::FINISHED;
        std::vector<Way> ways;
        std::string reagents;       // <item>*<count> joined by '/', or empty
        std::string kind;           // what it makes, for the tab's groups: KindOf in JournalTofuProfessions.cpp
        uint8 expansion = 0;        // 0 Classic, 1 The Burning Crusade, 2 Wrath of the Lich King, by its skill and materials
        uint32 station = 0;         // SpellFocusObject.dbc, 0 for none
        std::string tools;          // c<TotemCategory.dbc id> and i<item> joined by '/', or empty
        uint32 homeTheme = 0;       // the one heading it stands under by source (Sources::HomeOf), 0 for none
        uint32 homeSub = 0;
        uint8 food = 0;             // what a dish does (Food in JournalTofuProfessions.cpp), 0 for anything else

        // Whether a character of this race and class could learn it.
        bool For(uint32 raceMask, uint32 classMask) const;
    };

    // What a set of recipes is made of.
    enum class Part : uint8 { ALL, NEUTRAL, FACTION };

    // A profession's recipes, by the skill they are learned at, then by spell; the ones nobody can learn included. Empty before startup and for another skill.
    std::vector<Recipe> const& Of(uint32 skill);
    // The spells of a profession that count: every one somebody can learn here.
    std::vector<uint32> Countable(uint32 skill, Part part = Part::ALL);
    // The recipe of a spell, or nullptr.
    Recipe const* Find(uint32 spell);
    // The profession of a recipe's spell, 0 for none.
    uint32 SkillOf(uint32 spell);
    // Whether a recipe is listed as one nobody can learn (MISSING in JournalTofuProfessions.cpp). The list alone, so it can be asked before the recipes are built; the source lookup does.
    bool ListedMissing(uint32 spell);
    // A rogue's poison: a consumable for rogues alone that puts a temporary enchant on a weapon.
    bool IsPoison(ItemTemplate const& item);
}

namespace Journal::Compendium
{
    // A trade good whose use only turns count of it into made of another: a mote, an essence, a crystallized or eternal one.
    struct Conversion
    {
        uint32 item = 0;
        uint32 count = 0;
        uint32 out = 0;
        uint32 made = 1;
        uint32 spell = 0;
    };

    // All of them, by item (JournalTofuCompendium.cpp). Empty before startup.
    std::vector<Conversion> const& Conversions();
}

// The Compendium, the tab's fourth subtab (JournalTofuCompendium.cpp); AddJournalTofuProfessions calls it.
void AddJournalTofuCompendium();

#endif
