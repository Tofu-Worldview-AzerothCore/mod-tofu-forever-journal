/*
 * mod-forever-journal, Tofu Worldview fork: crafting from the Professions tab, poisons, and the tab's Overview (Chris, 2026-12-26; claude/cj/professions/crafting.md). Addon side: addon/Journal/TofuProfessions.lua and TofuProfessionOverview.lua.
 *
 * Crafting: the server casts the recipe for the character with Player::CastSpell, not triggered, so the core checks the crafting station, the tools, the reagents in the bags, and the room for what is made as for any cast. Only the test that the character has the spell is missing there (it is in the packet handler), and that is the point: a recipe any character of the account knows will do, but in the character view. Refused: a recipe past the character's progression stage, runes, and research. A character on a challenge may borrow too; what it makes carries its own name, so Self-Made lets it be worn.
 *
 * Tools: with core patch 0012 and Tofu.Crafting.CrafterTools = 1 (worldserver.conf) the tools of a borrowed craft are looked for where its crafter keeps them (Chris, 2027-01-01): worn, in its bags, or on its key ring, never in its bank; in memory when it is online, else as saved. A tool that asks for a skill, as the rods do, asks for the crafter's. The core asks HasTool at the start and at the end of the cast. Without the patch or the key the core looks at the caster's own, as it always does for a craft of the caster's.
 *
 * Conversions: a mote, an essence, or a crystallized one is turned into what it makes by using the item (Player::CastItemUseSpell, as a right click ends up), so the core takes the charge and the reagents. Which items do that and nothing else: Compendium::Conversions.
 *
 * Credit: a craft counts for one character of the view that knows the recipe, the asking one included. Which one is the player's choice, one of four:
 *   d, this character: the asking one when it knows the recipe and has its tools, else as for f (Chris, 2027-01-01).
 *   s, most skill-ups: whoever the recipe is orange or yellow for, then whoever it is green for, then everyone else; one at its skill cap is among everyone else.
 *   i, most items: whoever has the specialization that makes more of it or a perfect one; with nobody like that, as for s.
 *   f, first to learn.
 * With the crafter's tools asked for, one that has them comes before one that doesn't, whatever the rule; a picked name stays.
 * Ties go to the character that learned the recipe first. A borrowed craft is as if that character had made it: its specialization is rolled for what goes into the caster's bags, it may win the skill point and discover something, and its achievements count it, while the caster's own progress on the profession achievements and on criteria for casting that spell is refused. The caster's own specialization still works, and then the other one isn't rolled as well. The crafter is offline as a rule (one account), so its skill point is rolled when the craft is made, waits in the points table, and counts at once when the next crafter is chosen and wherever the tab shows a skill (Crafting::SkillValues); the point, a discovery, and the achievements come at its next login. An online one gets all of it on the world thread between two map updates. Nothing it could discover is taught to the caster. A socket enchant runs no crafting hook in the core, so it counts for nobody's crafting.
 *
 * Runes: only a character that knows the rune itself, so a Death Knight that was taught it; never borrowed.
 *
 * Enchants that ask for a profession's skill (rings, sockets, tinkers, embroideries, fur linings, a scribe's inscriptions) are refused on a character without it: the core would take the materials and the old enchant, and the new one would do nothing.
 *
 * Who learned a recipe first: the learned table has the date of every recipe learned since it exists. A recipe with no date was known before that, so it comes first; among those the highest skill in the profession, then the oldest character.
 *
 * Poisons: rogues made them until Wrath took the skill out, and the client's spell data no longer has the recipes. So the server takes the materials and gives the poison itself, by the recipes of the original game before stage 8 and The Burning Crusade's from there (MATERIALS, from the spell data of those two versions). From stage 13 on, and for everyone outside Progression, a poison costs its vendor price instead. A character of any class can do it once a rogue of the view has the poison's level.
 *
 *   CRF:<req>:<spell>:<view>[<credit>][:<where>:<bag>:<slot>]   -> CRFR:<req>:<ok or err>:<text>:<extra>:<skill>:<max skill>:<chance>, CRFE, sent when the cast has ended
 *       credit: d, s, i, or f as above, or =<name> for one character the player picked; s without one, and when the picked one isn't in the view or doesn't know the recipe. Character view has the asking character alone.
 *       where P: the item to enchant is in the backpack (bag 0) or a bag (1 to 4), slot from 1; E: it is worn, slot as the client counts, 1 to 19. A vellum is enchanted the same way.
 *       text: for ok the character that gets the credit, or - for the caster itself; for err why not. extra: how many more its specialization made, 1 for a perfect gem
 *       skill, max skill: the crafter's in the profession, with what this craft gave; chance: of a skill point from its next craft of this recipe, in tenths of a percent, 0 at the skill cap. All 0 for err
 *   CRFW:<req>:<spell>:<view>[<credit>]   -> CRFWR:<req>:<ok or err>:<name or why not>:<1 for the asking character>:<why>:<skill>:<max skill>:<specialization spell or 0>:<chance as in CRFR>:<tools>, CRFWE   who a craft would count for now
 *       tools: - when it needs none; else c (the crafter's are looked at) or m (the asking character's), and 1 or 0 for each tool of the recipe, in the order of PROFL's, for there or missing
 *       why: p the player's pick, m the asking character knows it and has the tools, i its specialization, o orange or yellow, g green, f it learned the recipe first
 *   CRFX:<req>                                         -> CRFXR:<req>:ok, CRFXE   breaks off the craft under way, as the client does for Escape; that craft's own answer says so
 *   CRFC:<req>                                         -> CRFCR:<req>:<rows>, CRFCD rows, CRFCE   C,<item>,<how many it takes>,<item made>,<how many>: what using an item does when it only turns it into another
 *   CRFU:<req>:<item>                                  -> as CRF, when the use is over   uses such an item once
 *   CRFP:<req>:<item>:<count>:<view>                   -> CRFPR:<req>:<ok or err>:<text>, CRFPE   makes or buys poisons
 *   CRFO:<req>                                         -> CRFOR:<req>:<rows>:<primary professions a character can have>:<seconds to the daily reset>, CRFOD rows, CRFOE
 *       C,<guid>,<name>,<class>,<team A/H>,<level>,<race>,<gender>       a character of the account, the asking one first; the rows after count these from 1
 *       P,<character>,<skill>,<value>,<max>
 *       B,<character>,<bonus>,<have>,<of>,<skill needed>,<equipment slots without it joined by '/', or ->,<enchantments in use that only the profession can have, joined by '/', or ->    bonus: enum Bonus
 *       O,<bonus>,<equipment slot, or 0 for any>,<recipe>,<item it makes, 0 for an enchant>,<enchantment>,<learned at>,<what it does>    one of the choices for a bonus: every recipe somebody can learn whose enchantment asks for the profession's skill
 *       D,<character>,<skill>,<quests joined by '/'>     profession dailies done since the last reset
 *       Q,<quest>,<title>,<who it is for: Quests::WhoFields>                                a quest of the D rows
 *
 * Another online character's gear and dailies are those of its last save; the asking one's are live.
 *
 * Threads: commands and the credit run on the world thread; the hooks and the queries' answers on map threads. sLock guards what they share and is never held during a cast.
 *
 * Released under the MIT License.
 */

#include "JournalTofuCrafting.h"

#include "AllSpellScript.h"
#include "Journal.h"
#include "JournalAccount.h"
#include "JournalSources.h"
#include "JournalTofu.h"
#include "JournalTofuGoals.h"
#include "JournalTofuGoalsProfessions.h"
#include "JournalTofuProfessions.h"
#include "JournalTofuWorld.h"
#include "Bag.h"
#include "Config.h"
#include "DBCStores.h"
#include "DatabaseEnv.h"
#include "GameTime.h"
#include "Item.h"
#include "Log.h"
#include "ObjectAccessor.h"
#include "ObjectMgr.h"
#include "Player.h"
#include "PlayerScript.h"
#include "QuestDef.h"
#include "Random.h"
#include "ScriptMgr.h"
#include "SkillDiscovery.h"
#include "Spell.h"
#include "SpellInfo.h"
#include "SpellMgr.h"
#include "StringConvert.h"
#include "Tokenize.h"
#include "World.h"
#include "WorldScript.h"
#include "WorldSession.h"
#include <algorithm>
#include <array>
#include <atomic>
#include <functional>
#include <map>
#include <mutex>
#include <set>
#include <shared_mutex>
#include <string>
#include <unordered_map>
#include <vector>

#ifdef TOFU_CORE_PATCH_0012_CRAFTER_TOOLS   // mod-forever-journal.cmake looks for the patch
extern bool (*TofuHasTool)(Player const* caster, SpellInfo const* spell, uint32 tool, bool category);    // Spell.cpp
#endif

namespace
{
    using namespace Journal;

    constexpr char const* LEARNED = "`mod_forever_journal_tofu_professions_learned`";
    constexpr char const* CREDIT = "`mod_forever_journal_tofu_professions_credit`";
    constexpr char const* POINTS_TABLE = "`mod_forever_journal_tofu_professions_points`";
    constexpr Milliseconds WATCH = 250ms;           // how often a craft under way is looked at
    constexpr uint32 MAX_POISONS = 100;             // of one request

    // -------------------------------------------------------------------------
    // poisons

    struct Material { uint32 item; uint32 count; };
    struct PoisonRecipe
    {
        uint32 item;
        std::array<Material, 3> classic;    // empty: not in the original game
        std::array<Material, 3> tbc;
    };

    // Reagents of the poison spells of 1.12.1 and 2.4.3, as CMaNGOS publishes them (mangos-classic and mangos-tbc, sql/base/dbc/original_data/Spell.sql, read 2026-12-26).
    constexpr PoisonRecipe MATERIALS[] =
    {
        { 6947, { { { 2928, 1 }, { 3371, 1 } } }, { { { 2928, 1 }, { 3371, 1 } } } },                               // Instant Poison
        { 6949, { { { 2928, 3 }, { 3372, 1 } } }, { { { 2928, 1 }, { 3372, 1 } } } },                               // Instant Poison II
        { 6950, { { { 8924, 1 }, { 3372, 1 } } }, { { { 8924, 2 }, { 3372, 1 } } } },                               // Instant Poison III
        { 8926, { { { 8924, 2 }, { 8925, 1 } } }, { { { 8924, 1 }, { 8925, 1 } } } },                               // Instant Poison IV
        { 8927, { { { 8924, 3 }, { 8925, 1 } } }, { { { 8924, 2 }, { 8925, 1 } } } },                               // Instant Poison V
        { 8928, { { { 8924, 4 }, { 8925, 1 } } }, { { { 8924, 2 }, { 8925, 1 } } } },                               // Instant Poison VI
        { 21927, { }, { { { 2931, 1 }, { 8925, 1 } } } },                                                           // Instant Poison VII
        { 3775, { { { 2930, 1 }, { 3371, 1 } } }, { { { 2930, 1 }, { 3371, 1 } } } },                               // Crippling Poison
        { 5237, { { { 2928, 1 }, { 2930, 1 }, { 3371, 1 } } }, { { { 2928, 1 }, { 3371, 1 } } } },                  // Mind-numbing Poison
        { 2892, { { { 5173, 1 }, { 3372, 1 } } }, { { { 5173, 1 }, { 3372, 1 } } } },                               // Deadly Poison
        { 2893, { { { 5173, 2 }, { 3372, 1 } } }, { { { 5173, 2 }, { 3372, 1 } } } },                               // Deadly Poison II
        { 8984, { { { 5173, 3 }, { 8925, 1 } } }, { { { 5173, 1 }, { 8925, 1 } } } },                               // Deadly Poison III
        { 8985, { { { 5173, 5 }, { 8925, 1 } } }, { { { 5173, 2 }, { 8925, 1 } } } },                               // Deadly Poison IV
        { 20844, { { { 5173, 7 }, { 8925, 1 } } }, { { { 5173, 2 }, { 8925, 1 } } } },                              // Deadly Poison V
        { 22053, { }, { { { 2931, 1 }, { 8925, 1 } } } },                                                           // Deadly Poison VI
        { 22054, { }, { { { 2931, 1 }, { 8925, 1 } } } },                                                           // Deadly Poison VII
        { 10918, { { { 2930, 1 }, { 5173, 1 }, { 3372, 1 } } }, { { { 2930, 1 }, { 3372, 1 } } } },                 // Wound Poison
        { 10920, { { { 2930, 1 }, { 5173, 2 }, { 3372, 1 } } }, { { { 2930, 1 }, { 5173, 1 }, { 3372, 1 } } } },    // Wound Poison II
        { 10921, { { { 8923, 1 }, { 5173, 2 }, { 8925, 1 } } }, { { { 8923, 1 }, { 8925, 1 } } } },                 // Wound Poison III
        { 10922, { { { 8923, 2 }, { 5173, 2 }, { 8925, 1 } } }, { { { 8923, 1 }, { 5173, 1 }, { 8925, 1 } } } },    // Wound Poison IV
        { 22055, { }, { { { 8923, 2 }, { 8925, 1 } } } },                                                           // Wound Poison V
        { 21835, { }, { { { 2931, 1 }, { 5173, 1 }, { 8925, 1 } } } },                                              // Anesthetic Poison
    };

    PoisonRecipe const* FindPoison(uint32 item)
    {
        for (PoisonRecipe const& p : MATERIALS)
            if (p.item == item)
                return &p;
        return nullptr;
    }

    // What a poison takes at a stage; nullptr when it is bought or not in the game yet.
    std::array<Material, 3> const* MaterialsAt(uint32 item, uint8 stage)
    {
        PoisonRecipe const* p = Crafting::MakesPoisons(stage) ? FindPoison(item) : nullptr;
        if (!p)
            return nullptr;
        auto const& list = stage < Era::TBC ? p->classic : p->tbc;
        return list[0].item ? &list : nullptr;
    }

    // -------------------------------------------------------------------------
    // a craft under way

    // Who a craft counts for.
    struct Crafter
    {
        uint32 guid = 0;        // 0 for the caster itself
        std::string name;
        uint32 skill = 0;       // SkillLine.dbc
        uint32 value = 0;       // with the points that wait for its login
        uint32 max = 0;
        uint32 learned = 0;     // 0: before the table existed
        bool extra = false;     // has the specialization that makes more of it
        bool perfect = false;   // has the one that makes a perfect gem of it
        std::string tools;      // '1' or '0' for each tool the recipe asks for (ToolsOf); empty for none

        bool HasTools() const { return tools.find('0') == std::string::npos; }
    };

    struct Craft
    {
        std::string req;
        uint32 spell = 0;
        Crafter by;
        uint32 serial = 0;
        bool made = false;      // the core's crafting hook has run for it
        uint32 item = 0;        // what the core made, and how many
        uint32 count = 0;
        bool byTools = false;   // the crafter's tools are asked for, not the caster's
    };

    // A specialization's extra items (skill_extra_item_template) and perfect gems (skill_perfect_item_template). The core keeps its copies to itself and asks the caster's spells. Written at startup.
    struct Extra { uint32 needs; float chance; int32 most; };
    struct Perfect { uint32 needs; float chance; uint32 item; };
    std::unordered_map<uint32, Extra> sExtras;
    std::unordered_map<uint32, Perfect> sPerfects;

    struct Owed
    {
        Crafter by;
        uint32 spell;
        bool crafted;           // with the crafting hook, which a socket enchant never runs
        bool point;             // won a skill point
    };

    std::mutex sLock;
    std::unordered_map<uint32, Craft> sCrafts;      // by the caster's guid
    std::vector<Owed> sOwed;                        // credit to hand out on the world thread
    std::atomic<uint32> sUnderWay = 0;              // how many are in sCrafts, so that the hooks of everyone else return at once
    std::atomic<uint32> sOwing = 0;
    uint32 sSerial = 0;

    // value, max, and chance: the crafter's skill after the craft, and its chance of a point from the next one.
    void Answer(Player* player, std::string const& req, bool ok, std::string const& text, uint32 extra = 0, uint32 value = 0, uint32 max = 0, int32 chance = 0)
    {
        Send(player, "CRFR:" + req + ":" + (ok ? "ok" : "err") + ":" + Escape(text, 160) + ":" + std::to_string(extra) + ":" + std::to_string(value) + ":" + std::to_string(max) + ":" + std::to_string(chance));
        Send(player, "CRFE:" + req);
    }

    // Takes a craft out; false when it is gone or another one.
    bool Drop(uint32 guid, uint32 serial, Craft& out)
    {
        std::lock_guard<std::mutex> guard(sLock);
        auto const itr = sCrafts.find(guid);
        if (itr == sCrafts.end() || (serial && itr->second.serial != serial))
            return false;
        out = std::move(itr->second);
        sCrafts.erase(itr);
        --sUnderWay;
        return true;
    }

    // Whether the character is casting a recipe that isn't its own, and whether the item is made already.
    bool Borrowing(Player* player, uint32& spell, bool* made = nullptr)
    {
        if (!sUnderWay)
            return false;
        std::lock_guard<std::mutex> guard(sLock);
        auto const itr = sCrafts.find(player->GetGUID().GetCounter());
        if (itr == sCrafts.end() || !itr->second.by.guid)
            return false;
        spell = itr->second.spell;
        if (made)
            *made = itr->second.made;
        return true;
    }

    // -------------------------------------------------------------------------
    // tools

    // Whether a borrowed craft asks for its crafter's tools.
    bool CrafterTools()
    {
#ifdef TOFU_CORE_PATCH_0012_CRAFTER_TOOLS
        return sConfigMgr->GetOption<bool>("Tofu.Crafting.CrafterTools", false, false);
#else
        return false;
#endif
    }

#ifdef TOFU_CORE_PATCH_0012_CRAFTER_TOOLS
    // What Spell::CheckItems asks for each tool of every cast. For a craft with the crafter's tools, what Choose found; else what the core asks without this.
    bool HasTool(Player const* caster, SpellInfo const* spell, uint32 tool, bool category)
    {
        if (sUnderWay)
        {
            std::lock_guard<std::mutex> guard(sLock);
            auto const itr = sCrafts.find(caster->GetGUID().GetCounter());
            if (itr != sCrafts.end() && itr->second.byTools && itr->second.spell == spell->Id)
                return itr->second.by.HasTools();
        }
        return category ? caster->HasItemTotemCategory(tool) : caster->HasItemCount(tool);
    }
#endif

    struct Tool { uint32 id; bool category; };

    // In the order of Recipes::Recipe::tools.
    std::vector<Tool> ToolsOf(SpellInfo const* info)
    {
        std::vector<Tool> out;
        for (uint32 category : info->TotemCategory)
            if (category)
                out.push_back({ category, true });
        for (uint32 item : info->Totem)
            if (item)
                out.push_back({ item, false });
        return out;
    }

    // The tools of a character that is online, each there or not as the core would say.
    std::string ToolsNow(Player const* player, std::vector<Tool> const& tools)
    {
        std::string out;
        for (Tool const& t : tools)
            out += (t.category ? player->HasItemTotemCategory(t.id) : player->HasItemCount(t.id)) ? '1' : '0';
        return out;
    }

    // The items that are a tool: itself, or all of its category, as Player::IsTotemCategoryCompatiableWith has it but for the skill an item asks for.
    std::vector<ItemTemplate const*> ItemsOf(Tool const& tool)
    {
        std::vector<ItemTemplate const*> out;
        if (!tool.category)
        {
            if (ItemTemplate const* item = sObjectMgr->GetItemTemplate(tool.id))
                out.push_back(item);
            return out;
        }
        // Only some forty items have a category, and they are looked up once.
        static std::vector<ItemTemplate const*> const all = []
        {
            std::vector<ItemTemplate const*> found;
            for (auto const& [id, item] : *sObjectMgr->GetItemTemplateStore())
                if (item.TotemCategory)
                    found.push_back(&item);
            return found;
        }();
        TotemCategoryEntry const* wanted = sTotemCategoryStore.LookupEntry(tool.id);
        for (ItemTemplate const* item : all)
            if (TotemCategoryEntry const* has = sTotemCategoryStore.LookupEntry(item->TotemCategory); has && wanted && has->categoryType == wanted->categoryType && (has->categoryMask & wanted->categoryMask) == wanted->categoryMask)
                out.push_back(item);
        return out;
    }

    // Two columns of a query on `characters` c: the tools a character carries or wears, and its skills that one of them asks for, as <item or skill>*<1 or value> joined by ','. The places are those of Player::HasItemCount without the bank.
    std::string ToolColumns(std::vector<Tool> const& tools)
    {
        std::set<uint32> items, skills;
        for (Tool const& t : tools)
            for (ItemTemplate const* item : ItemsOf(t))
            {
                items.insert(item->ItemId);
                if (item->RequiredSkill)
                    skills.insert(item->RequiredSkill);
            }
        auto const list = [](std::set<uint32> const& ids)
        {
            std::string out;
            for (uint32 id : ids)
                out += (out.empty() ? "" : ",") + std::to_string(id);
            return out.empty() ? std::string("0") : out;
        };
        return Acore::StringFormat("(SELECT GROUP_CONCAT(DISTINCT ii.`itemEntry`, '*1') FROM `character_inventory` ci JOIN `item_instance` ii ON ii.`guid` = ci.`item` LEFT JOIN `character_inventory` b ON ci.`bag` <> 0 AND b.`guid` = ci.`guid` AND b.`item` = ci.`bag` AND b.`bag` = 0 WHERE ci.`guid` = c.`guid` AND ii.`itemEntry` IN ({}) AND ((ci.`bag` = 0 AND (ci.`slot` < {} OR (ci.`slot` >= {} AND ci.`slot` < {}))) OR (b.`slot` >= {} AND b.`slot` < {}))), (SELECT GROUP_CONCAT(k.`skill`, '*', k.`value`) FROM `character_skills` k WHERE k.`guid` = c.`guid` AND k.`skill` IN ({}))",
            list(items), uint32(INVENTORY_SLOT_ITEM_END), uint32(KEYRING_SLOT_START), uint32(CURRENCYTOKEN_SLOT_END), uint32(INVENTORY_SLOT_BAG_START), uint32(INVENTORY_SLOT_BAG_END), list(skills));
    }

    // What those columns say of each tool.
    std::string ToolsSaved(std::vector<Tool> const& tools, std::string const& carried, std::string const& skills)
    {
        auto const read = [](std::string const& text)
        {
            std::map<uint32, uint32> out;
            for (std::string_view pair : Acore::Tokenize(text, ',', false))
                if (std::size_t const at = pair.find('*'); at != std::string_view::npos)
                    out[Acore::StringTo<uint32>(pair.substr(0, at)).value_or(0)] = Acore::StringTo<uint32>(pair.substr(at + 1)).value_or(0);
            return out;
        };
        std::map<uint32, uint32> const has = read(carried), values = read(skills);
        std::string out;
        for (Tool const& t : tools)
        {
            std::vector<ItemTemplate const*> const items = ItemsOf(t);
            out += std::any_of(items.begin(), items.end(), [&](ItemTemplate const* item)
            {
                if (!has.count(item->ItemId))
                    return false;
                // The core asks for the skill of a tool it looks up by category only.
                auto const value = values.find(item->RequiredSkill);
                return !t.category || !item->RequiredSkill || (value != values.end() && value->second >= item->RequiredSkillRank);
            }) ? '1' : '0';
        }
        return out;
    }

    std::string LacksTools(Crafter const& c) { return c.name + " doesn't have the tool for it in its bags."; }

    std::string Why(SpellCastResult result)
    {
        switch (result)
        {
            case SPELL_FAILED_REQUIRES_SPELL_FOCUS:   return "You are not at the right crafting station.";
            case SPELL_FAILED_REAGENTS:               return "The materials are not in your bags.";
            case SPELL_FAILED_TOTEMS:
            case SPELL_FAILED_TOTEM_CATEGORY:         return "You need the right tool in your bags.";
            case SPELL_FAILED_MOVING:                 return "Stand still to craft.";
            case SPELL_FAILED_AFFECTING_COMBAT:       return "You can't craft that in combat.";
            case SPELL_FAILED_NOT_MOUNTED:            return "Get off your mount first.";
            case SPELL_FAILED_NOT_SHAPESHIFT:         return "You can't craft in this form.";
            case SPELL_FAILED_SPELL_IN_PROGRESS:      return "You are already casting something.";
            case SPELL_FAILED_CASTER_DEAD:            return "You are dead.";
            case SPELL_FAILED_NOT_READY:              return "That recipe is on cooldown.";
            case SPELL_FAILED_TOO_MANY_OF_ITEM:       return "You can't carry more of that item.";
            case SPELL_FAILED_EQUIPPED_ITEM_CLASS:
            case SPELL_FAILED_BAD_TARGETS:            return "That enchant doesn't go on that item.";
            case SPELL_FAILED_LOWLEVEL:               return "That item's level is too low for the enchant.";
            case SPELL_FAILED_ON_USE_ENCHANT:         return "That item already has an effect you can use.";
            case SPELL_FAILED_DONT_REPORT:            return "There is no room in your bags for it.";
            default:                                  return "It can't be crafted right now.";
        }
    }

    // What the player picked to enchant.
    struct Target
    {
        char where = 0;     // 0: nothing
        uint32 bag = 0;
        uint32 slot = 0;
    };

    Item* ItemAt(Player* player, Target const& t)
    {
        if (!t.where || !t.slot)
            return nullptr;
        if (t.where == 'E')
            return t.slot <= EQUIPMENT_SLOT_END ? player->GetItemByPos(INVENTORY_SLOT_BAG_0, uint8(t.slot - 1)) : nullptr;
        if (t.where != 'P')
            return nullptr;
        if (!t.bag)
            return t.slot <= INVENTORY_SLOT_ITEM_END - INVENTORY_SLOT_ITEM_START ? player->GetItemByPos(INVENTORY_SLOT_BAG_0, uint8(INVENTORY_SLOT_ITEM_START + t.slot - 1)) : nullptr;
        if (t.bag > INVENTORY_SLOT_BAG_END - INVENTORY_SLOT_BAG_START || t.slot > MAX_BAG_SIZE)
            return nullptr;
        return player->GetItemByPos(uint8(INVENTORY_SLOT_BAG_START + t.bag - 1), uint8(t.slot - 1));
    }

    bool Enchants(SpellInfo const* info)
    {
        return info->HasEffect(SPELL_EFFECT_ENCHANT_ITEM) || info->HasEffect(SPELL_EFFECT_ENCHANT_ITEM_PRISMATIC) || info->HasEffect(SPELL_EFFECT_ENCHANT_ITEM_TEMPORARY);
    }

    // The enchants a profession keeps for itself: anyone can put one on, but it does nothing on a character without the skill. Empty when it works for this one.
    std::string LacksSkillFor(Player* player, SpellInfo const* info)
    {
        for (SpellEffectInfo const& effect : info->GetEffects())
        {
            if (!effect.IsEffect(SPELL_EFFECT_ENCHANT_ITEM) && !effect.IsEffect(SPELL_EFFECT_ENCHANT_ITEM_PRISMATIC))
                continue;
            SpellItemEnchantmentEntry const* enchant = sSpellItemEnchantmentStore.LookupEntry(effect.MiscValue);
            if (enchant && enchant->requiredSkill && player->GetSkillValue(enchant->requiredSkill) < enchant->requiredSkillValue)
            {
                SkillLineEntry const* line = sSkillLineStore.LookupEntry(enchant->requiredSkill);
                return std::string("That enchant only works on a character with ") + (line ? line->name[0] : "the profession") + " " + std::to_string(enchant->requiredSkillValue) + ".";
            }
        }
        return "";
    }

    bool CanAct(Player* player) { return player->IsInWorld() && !player->IsBeingTeleported(); }

    // A cast that fails at its end (away from the station, a material gone) calls no hook, so a craft is over once the character no longer casts it.
    void Watch(Player* player, uint32 guid, uint32 serial, uint32 spell)
    {
        player->m_Events.AddEventAtOffset([player, guid, serial, spell]()
        {
            Spell const* cast = player->GetCurrentSpell(CURRENT_GENERIC_SPELL);
            if (cast && cast->GetSpellInfo()->Id == spell && cast->getState() != SPELL_STATE_FINISHED)
            {
                {
                    std::lock_guard<std::mutex> guard(sLock);
                    auto const itr = sCrafts.find(guid);
                    if (itr == sCrafts.end() || itr->second.serial != serial)
                        return;
                }
                Watch(player, guid, serial, spell);
                return;
            }
            Craft craft;
            if (Drop(guid, serial, craft))
                Answer(player, craft.req, false, "The craft was interrupted.");
        }, WATCH);
    }

    // Notes the craft that is about to start; 0 when one is under way.
    uint32 Begin(Player* player, std::string const& req, uint32 spell, Crafter const& by)
    {
        std::lock_guard<std::mutex> guard(sLock);
        auto [itr, added] = sCrafts.try_emplace(player->GetGUID().GetCounter());
        if (!added)
            return 0;
        itr->second = { req, spell, by, ++sSerial, false, 0, 0, by.guid && CrafterTools() };
        ++sUnderWay;
        return sSerial;
    }

    void Start(Player* player, std::string const& req, uint32 spell, Target const& target, Crafter const& by)
    {
        SpellInfo const* info = sSpellMgr->GetSpellInfo(spell);
        if (!info)
        {
            Answer(player, req, false, Why(SPELL_FAILED_UNKNOWN));
            return;
        }
        Item* item = nullptr;
        if (Enchants(info))
        {
            item = ItemAt(player, target);
            if (!item)
            {
                Answer(player, req, false, "Pick the item to enchant first.");
                return;
            }
            if (item->IsInTrade())
            {
                Answer(player, req, false, "That item is in a trade.");
                return;
            }
            if (std::string const lacks = LacksSkillFor(player, info); !lacks.empty())
            {
                Answer(player, req, false, lacks);
                return;
            }
        }
        // The core would break the other cast off instead of refusing this one, because this one has no cast count from the client.
        if (!CanAct(player) || player->IsNonMeleeSpellCast(false, false, true))
        {
            Answer(player, req, false, Why(SPELL_FAILED_SPELL_IN_PROGRESS));
            return;
        }
        uint32 const guid = player->GetGUID().GetCounter();
        uint32 const serial = Begin(player, req, spell, by);
        if (!serial)
        {
            Answer(player, req, false, Why(SPELL_FAILED_SPELL_IN_PROGRESS));
            return;
        }
        SpellCastTargets targets;
        if (item)
            targets.SetItemTarget(item);
        else
            targets.SetUnitTarget(player);
        SpellCastResult const result = player->CastSpell(targets, info, nullptr, TRIGGERED_NONE);
        if (result != SPELL_CAST_OK)
        {
            Craft craft;
            if (Drop(guid, serial, craft))
                Answer(player, req, false, craft.byTools && (result == SPELL_FAILED_TOTEMS || result == SPELL_FAILED_TOTEM_CATEGORY) ? LacksTools(craft.by) : Why(result));
            return;
        }
        Watch(player, guid, serial, spell);
    }

    // Uses an item that turns into another one, once, with the tests of WorldSession::HandleUseItemOpcode that matter for it.
    void HandleUse(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 entry = 0;
        if (args.size() < 3 || !ParseUInt(args[2], entry))
        {
            SendError(player, req, "bad");
            return;
        }
        std::vector<Compendium::Conversion> const& all = Compendium::Conversions();
        auto const c = std::find_if(all.begin(), all.end(), [entry](Compendium::Conversion const& x) { return x.item == entry; });
        SpellInfo const* info = c == all.end() ? nullptr : sSpellMgr->GetSpellInfo(c->spell);
        if (!info)
            return Answer(player, req, false, "That item doesn't turn into anything.");
        if (!CanAct(player) || player->m_mover != player || player->IsNonMeleeSpellCast(false, false, true))
            return Answer(player, req, false, Why(SPELL_FAILED_SPELL_IN_PROGRESS));
        if (!player->IsAlive())
            return Answer(player, req, false, Why(SPELL_FAILED_CASTER_DEAD));
        if (player->IsInCombat() && !info->CanBeUsedInCombat())
            return Answer(player, req, false, Why(SPELL_FAILED_AFFECTING_COMBAT));
        Item* item = player->GetItemByEntry(entry);
        if (!item || !player->HasItemCount(entry, c->count))
            return Answer(player, req, false, Why(SPELL_FAILED_REAGENTS));
        if (item->IsInTrade())
            return Answer(player, req, false, "That item is in a trade.");
        if (player->CanUseItem(item) != EQUIP_ERR_OK)
            return Answer(player, req, false, "This character can't use that item.");
        uint32 const made = c->out, count = c->made, spell = info->Id, guid = player->GetGUID().GetCounter();
        uint32 const serial = Begin(player, req, spell, {});
        if (!serial)
            return Answer(player, req, false, Why(SPELL_FAILED_SPELL_IN_PROGRESS));
        SpellCastTargets targets;   // none, as the client sends it
        if (!sScriptMgr->OnItemUse(player, item, targets))
            player->CastItemUseSpell(item, targets, 0, 0);
        // The item may be gone now. A use without a cast time is over and has answered; one that was refused left no cast, and the core told the client why.
        Spell const* cast = player->GetCurrentSpell(CURRENT_GENERIC_SPELL);
        if (cast && cast->GetSpellInfo()->Id == spell && cast->getState() != SPELL_STATE_FINISHED)
            return Watch(player, guid, serial, spell);
        Craft craft;
        if (!Drop(guid, serial, craft))
            return;
        ItemPosCountVec dest;
        bool const room = player->CanStoreNewItem(NULL_BAG, NULL_SLOT, dest, made, count) == EQUIP_ERR_OK;
        Answer(player, req, false, room ? "That item can't be used right now." : Why(SPELL_FAILED_DONT_REPORT));
    }

    void HandleConversions(Player* player, std::string const& req)
    {
        std::vector<std::string> rows;
        for (Compendium::Conversion const& c : Compendium::Conversions())
            rows.push_back("C," + std::to_string(c.item) + "," + std::to_string(c.count) + "," + std::to_string(c.out) + "," + std::to_string(c.made));
        Send(player, "CRFCR:" + req + ":" + std::to_string(rows.size()));
        if (!rows.empty())
            SendRows(player, "CRFCD:" + req, rows);
        Send(player, "CRFCE:" + req);
    }

    // How likely a skill point is: 2 for orange and yellow, 1 for green, 0 for gray and at the cap. The bands of core patch 0002.
    int Colour(Crafter const& c, Recipes::Recipe const& r)
    {
        if (c.value >= c.max || c.value >= r.gray)
            return 0;
        return c.value < (r.yellow + r.gray) / 2 ? 2 : 1;
    }

    // The chance of a skill point in tenths of a percent, as Player::UpdateCraftSkill works it out.
    int32 PointChance(uint32 value, uint32 yellow, uint32 gray)
    {
        int32 const best = sWorld->getIntConfig(CONFIG_SKILL_CHANCE_ORANGE) * 10, worst = sWorld->getIntConfig(CONFIG_SKILL_CHANCE_GREY) * 10;
        if (value >= gray)
            return worst;
        if (sConfigMgr->GetOption<bool>("Tofu.Crafting.FourBandSkillChance", false, false))
            return value >= (gray + yellow) / 2 ? sWorld->getIntConfig(CONFIG_SKILL_CHANCE_GREEN) * 10 : value >= yellow ? sWorld->getIntConfig(CONFIG_SKILL_CHANCE_YELLOW) * 10 : best;
        if (gray <= yellow || value <= yellow)
            return best;
        return worst + int32(int64(gray - value) * (best - worst) / (gray - yellow));
    }

    // The chance a craft of a recipe has for somebody with this skill: none at the cap.
    int32 ChanceFor(Recipes::Recipe const* recipe, uint32 value, uint32 max)
    {
        return recipe && value && value < max ? PointChance(value, recipe->yellow, recipe->gray) : 0;
    }

    uint32 SkillOf(uint32 spell)
    {
        uint32 skill = 0;
        SkillLineAbilityMapBounds const bounds = sSpellMgr->GetSkillLineAbilityMapBounds(spell);
        for (auto itr = bounds.first; itr != bounds.second; ++itr)
            skill = itr->second->SkillLine;
        return skill;
    }

    // The credit choices, by their letter on the wire.
    constexpr char MOST_SKILL = 's';
    constexpr char MOST_ITEMS = 'i';
    constexpr char FIRST = 'f';
    constexpr char MINE = 'd';      // the asking character, when it knows the recipe and has the tools; else FIRST
    constexpr char PICKED = '=';

    // The view and credit field of CRF and CRFW: a view, and a credit letter or =<name>.
    bool IsHow(std::string_view how) { return how.size() == 1 || how.size() == 2 || (how.size() > 2 && how.size() <= 2 + 4 * MAX_PLAYER_NAME && how[1] == PICKED); }
    std::string_view PickedName(std::string_view how) { return how.size() > 2 && how[1] == PICKED ? how.substr(2) : std::string_view(); }

    // Whether a should have the craft rather than b.
    bool Before(char credit, Recipes::Recipe const& r, Crafter const& a, Crafter const& b)
    {
        if (credit == MOST_ITEMS && (a.extra || a.perfect) != (b.extra || b.perfect))
            return a.extra || a.perfect;
        if (credit != FIRST && credit != MINE)
            if (int const x = Colour(a, r), y = Colour(b, r); x != y)
                return x > y;
        if (a.learned != b.learned)
            return a.learned < b.learned;
        return a.value != b.value ? a.value > b.value : a.guid < b.guid;
    }

    // Finds who a craft would count for, and hands it on with the player, or with why nobody can make it. The guid is the asking character's own when it is that one. Not called when the player is gone.
    using Chosen = std::function<void(Player*, Crafter const&, std::string const&)>;
    void Choose(Player* player, uint32 spell, std::string_view how, Chosen done)
    {
        Recipes::Recipe const* recipe = Recipes::Find(spell);
        SpellInfo const* info = sSpellMgr->GetSpellInfo(spell);
        if (!recipe || !info)
            return done(player, {}, "The server doesn't know that recipe.");
        Account::View const view = Account::ViewFromLetter(how.empty() ? 'C' : how[0], Account::View::CHARACTER);
        char const credit = how.size() > 1 && (how[1] == MOST_ITEMS || how[1] == FIRST || how[1] == MINE) ? how[1] : MOST_SKILL;
        std::string const picked(PickedName(how));
        uint32 const skill = SkillOf(spell);
        std::string alone;  // why no other character can make it
        if (view == Account::View::CHARACTER)
            alone = "This character doesn't know that recipe. Switch the view to Account to use another character's.";
        else if (skill == Recipes::RUNEFORGING)
            alone = "Only a Death Knight who knows that rune can engrave it.";
        else if (!recipe->item && !Enchants(info))
            alone = "Only recipes that make an item or an enchant can be used by another character.";
        else if (Era::Locked(player, recipe->era))
            alone = "Your progression has not reached that recipe yet.";

        auto const extra = sExtras.find(spell);
        auto const perfect = sPerfects.find(spell);
        uint32 const extraNeeds = extra == sExtras.end() ? 0 : extra->second.needs, perfectNeeds = perfect == sPerfects.end() ? 0 : perfect->second.needs;
        Crafter self;
        self.guid = player->GetGUID().GetCounter();
        self.name = player->GetName();
        self.skill = skill;
        self.value = player->GetPureSkillValue(skill);
        self.max = player->GetPureMaxSkillValue(skill);
        self.extra = extraNeeds && player->HasSpell(extraNeeds);
        self.perfect = perfectNeeds && player->HasSpell(perfectNeeds);
        bool const knows = player->HasActiveSpell(spell);
        std::vector<Tool> const tools = ToolsOf(info);
        self.tools = ToolsNow(player, tools);
        if (!alone.empty())
            return knows ? done(player, self, "") : done(player, {}, alone);

        // What the account's other characters in the world have with them, read here because the answers of the queries come on a map's thread.
        std::map<uint32, std::string> online;
        if (!tools.empty())
        {
            std::shared_lock<std::shared_mutex> guard(*HashMapHolder<Player>::GetLock());
            for (auto const& [id, other] : ObjectAccessor::GetPlayers())
                if (other && other != player && other->IsInWorld() && other->GetSession() && other->GetSession()->GetAccountId() == player->GetSession()->GetAccountId())
                    online[id.GetCounter()] = ToolsNow(other, tools);
        }

        std::vector<uint32> wanted = { spell };
        for (uint32 needs : { extraNeeds, perfectNeeds })
            if (needs)
                wanted.push_back(needs);
        Account::Load(player, { { Account::KIND_SPELL, wanted } }, [=](Player* viewer, Account::Snapshot const& snap)
        {
            if (!viewer)
                return;
            auto has = [&snap](uint32 id, uint32 guid)
            {
                std::vector<Account::Done> const* who = id ? snap.Who(Account::KIND_SPELL, id) : nullptr;
                return who && std::any_of(who->begin(), who->end(), [guid](Account::Done const& d) { return d.guid == guid; });
            };
            std::map<uint32, Crafter> who;
            std::string guids;
            for (Account::Character const& ch : snap.characters)
                if (ch.guid == self.guid ? knows : snap.InView(ch.guid, view) && has(spell, ch.guid))
                {
                    Crafter c = self;
                    if (ch.guid != self.guid)
                    {
                        c = {};
                        c.guid = ch.guid;
                        c.name = ch.name;
                        c.skill = skill;
                        c.tools = std::string(tools.size(), '0');    // until its row says otherwise
                        c.extra = has(extraNeeds, ch.guid);
                        c.perfect = has(perfectNeeds, ch.guid);
                    }
                    who[ch.guid] = c;
                    guids += (guids.empty() ? "" : ",") + std::to_string(ch.guid);
                }
            if (who.empty())
                return done(viewer, {}, "Nobody in this view knows that recipe.");
            WorldSession* session = viewer->GetSession();
            ObjectGuid const asked = viewer->GetGUID();
            session->GetQueryProcessor().AddCallback(CharacterDatabase.AsyncQuery(Acore::StringFormat("SELECT CAST(c.`guid` AS UNSIGNED), CAST(COALESCE(l.`learned`, 0) AS UNSIGNED), CAST(COALESCE(s.`value`, 0) AS UNSIGNED), CAST(COALESCE(s.`max`, 0) AS UNSIGNED), CAST(COALESCE(p.`points`, 0) AS UNSIGNED), {} FROM `characters` c LEFT JOIN {} l ON l.`guid` = c.`guid` AND l.`spell` = {} LEFT JOIN `character_skills` s ON s.`guid` = c.`guid` AND s.`skill` = {} LEFT JOIN {} p ON p.`guid` = c.`guid` AND p.`skill` = {} WHERE c.`guid` IN ({})", tools.empty() ? std::string("NULL, NULL") : ToolColumns(tools), LEARNED, spell, skill, POINTS_TABLE, skill, guids))
                .WithCallback([=](QueryResult result) mutable
                {
                    Player* current = session->GetPlayer();
                    if (!current || current->GetGUID() != asked)
                        return;
                    if (result)
                        do
                        {
                            Field* f = result->Fetch();
                            auto const itr = who.find(uint32(f[0].Get<uint64>()));
                            if (itr == who.end())
                                continue;
                            Crafter& c = itr->second;
                            c.learned = uint32(f[1].Get<uint64>());
                            if (c.guid == self.guid)
                                continue;
                            c.max = uint32(f[3].Get<uint64>());
                            c.value = std::min(c.max, uint32(f[2].Get<uint64>()) + uint32(f[4].Get<uint64>()) * sWorld->getIntConfig(CONFIG_SKILL_GAIN_CRAFTING));
                            auto const now = online.find(c.guid);
                            c.tools = now != online.end() ? now->second : ToolsSaved(tools, f[5].IsNull() ? "" : f[5].Get<std::string>(), f[6].IsNull() ? "" : f[6].Get<std::string>());
                        } while (result->NextRow());
                    Crafter const* best = nullptr;
                    for (auto const& [guid, c] : who)
                        if (!picked.empty() && c.name == picked)
                        {
                            best = &c;
                            break;
                        }
                        else if (credit == MINE && c.guid == self.guid && c.HasTools())
                        {
                            best = &c;
                            break;
                        }
                        else if (!best || (CrafterTools() && c.HasTools() != best->HasTools() ? c.HasTools() : Before(credit, *recipe, c, *best)))
                            best = &c;
                    done(current, *best, "");
                }));
        });
    }

    void HandleCraft(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 spell = 0;
        Target target;
        if (args.size() < 4 || !ParseUInt(args[2], spell) || !IsHow(args[3]) || (args.size() > 4 && (args.size() < 7 || args[4].size() != 1 || !ParseUInt(args[5], target.bag) || !ParseUInt(args[6], target.slot))))
        {
            SendError(player, req, "bad");
            return;
        }
        if (args.size() > 4)
            target.where = args[4][0];
        Choose(player, spell, args[3], [req, spell, target](Player* current, Crafter const& c, std::string const& refused)
        {
            if (!refused.empty())
                return Answer(current, req, false, refused);
            bool const own = c.guid == current->GetGUID().GetCounter();
            if (!own && !c.HasTools() && CrafterTools())
                return Answer(current, req, false, LacksTools(c));
            Start(current, req, spell, target, own ? Crafter() : c);
        });
    }

    void HandleWho(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 spell = 0;
        if (args.size() < 4 || !ParseUInt(args[2], spell) || !IsHow(args[3]))
        {
            SendError(player, req, "bad");
            return;
        }
        bool const items = args[3].size() > 1 && args[3][1] == MOST_ITEMS, mine = args[3].size() > 1 && args[3][1] == MINE, first = mine || (args[3].size() > 1 && args[3][1] == FIRST);
        Choose(player, spell, args[3], [req, spell, items, mine, first, picked = std::string(PickedName(args[3]))](Player* current, Crafter const& c, std::string const& refused)
        {
            if (!refused.empty())
                Send(current, "CRFWR:" + req + ":err:" + Escape(refused, 160) + ":0:-:0:0:0:0:-");
            else
            {
                Recipes::Recipe const* recipe = Recipes::Find(spell);
                int const colour = recipe ? Colour(c, *recipe) : 0;
                bool const special = c.extra || c.perfect;
                bool const own = c.guid == current->GetGUID().GetCounter();
                char const why = !picked.empty() && c.name == picked ? 'p' : items && special ? 'i' : mine && own && c.HasTools() ? 'm' : first || !colour ? 'f' : colour == 2 ? 'o' : 'g';
                SpellInfo const* info = sSpellMgr->GetSpellInfo(spell);
                std::string const tools = c.tools.empty() || !info ? "-" : !own && CrafterTools() ? "c" + c.tools : "m" + ToolsNow(current, ToolsOf(info));
                uint32 const needs = c.extra ? sExtras.at(spell).needs : c.perfect ? sPerfects.at(spell).needs : 0;
                Send(current, "CRFWR:" + req + ":ok:" + Escape(c.name, 24) + ":" + (own ? "1" : "0") + ":" + why + ":" + std::to_string(c.value) + ":" + std::to_string(c.max) + ":" + std::to_string(needs) + ":" + std::to_string(ChanceFor(recipe, c.value, c.max)) + ":" + tools);
            }
            Send(current, "CRFWE:" + req);
        });
    }

    // -------------------------------------------------------------------------
    // a crafter's specialization

    // Puts count more of an item into the bags, as Spell::DoCreateItem does; how many had room.
    uint32 Store(Player* player, uint32 item, uint32 count)
    {
        ItemPosCountVec dest;
        uint32 left = 0;
        InventoryResult const result = player->CanStoreNewItem(NULL_BAG, NULL_SLOT, dest, item, count, &left);
        if (result != EQUIP_ERR_OK)
        {
            if (result != EQUIP_ERR_INVENTORY_FULL && result != EQUIP_ERR_CANT_CARRY_MORE_OF_THIS)
                return 0;
            count -= std::min(count, left);
        }
        Item* made = count && !dest.empty() ? player->StoreNewItem(dest, item, true) : nullptr;
        if (!made)
            return 0;
        if (made->GetTemplate()->HasSignature())
            made->SetGuidValue(ITEM_FIELD_CREATOR, player->GetGUID());
        player->SendNewItem(made, count, true, true);
        sScriptMgr->OnPlayerCreateItem(player, made, count);
        return count;
    }

    // What the crafter's specialization adds to a borrowed craft. The core has rolled for the caster's own, so that one is left alone. The craft is out of sCrafts by now.
    uint32 Specialize(Player* player, Craft const& craft)
    {
        if (!craft.by.guid || !craft.item || !craft.count)
            return 0;
        if (auto const itr = sPerfects.find(craft.spell); craft.by.perfect && itr != sPerfects.end() && !player->HasSpell(itr->second.needs) && player->HasItemCount(craft.item, craft.count) && roll_chance_f(itr->second.chance))
        {
            player->DestroyItemCount(craft.item, craft.count, true);
            if (uint32 const stored = Store(player, itr->second.item, craft.count))
                return stored;
            Store(player, craft.item, craft.count);
            return 0;
        }
        if (auto const itr = sExtras.find(craft.spell); craft.by.extra && itr != sExtras.end() && !player->HasSpell(itr->second.needs))
        {
            int32 times = 0;
            while (times < itr->second.most && roll_chance_f(itr->second.chance))
                ++times;
            return times ? Store(player, craft.item, craft.count * uint32(times)) : 0;
        }
        return 0;
    }

    // -------------------------------------------------------------------------
    // credit

    // The achievements of crafts made with a character's recipe, and what they discover. Its skill points are apart, because they are rolled when the craft is made.
    void GiveCredit(Player* owner, uint32 spell, uint32 count)
    {
        SkillLineAbilityMapBounds const bounds = sSpellMgr->GetSkillLineAbilityMapBounds(spell);
        SpellInfo const* info = sSpellMgr->GetSpellInfo(spell);
        if (bounds.first == bounds.second || !info)
            return;
        SkillLineAbilityEntry const* ability = bounds.first->second;
        for (uint32 i = 0; i < count; ++i)
        {
            if (info->Mechanic == MECHANIC_DISCOVERY)
                if (uint32 const found = GetSkillDiscoverySpell(ability->SkillLine, spell, owner))
                    owner->learnSpell(found);
            uint32 gain = 0;    // the hook may change it; no skill point comes of it
            sScriptMgr->OnPlayerUpdateCraftingSkill(owner, ability, owner->GetPureSkillValue(ability->SkillLine), gain);
            owner->UpdateAchievementCriteria(ACHIEVEMENT_CRITERIA_TYPE_CAST_SPELL, spell);
            owner->UpdateAchievementCriteria(ACHIEVEMENT_CRITERIA_TYPE_CAST_SPELL2, spell);
        }
    }

    void GivePoints(Player* owner, uint32 skill, uint32 points)
    {
        for (uint32 i = 0; i < points; ++i)
            owner->UpdateSkillPro(uint16(skill), 1000, sWorld->getIntConfig(CONFIG_SKILL_GAIN_CRAFTING));
    }

    void Settle()
    {
        std::vector<Owed> owed;
        {
            std::lock_guard<std::mutex> guard(sLock);
            owed.swap(sOwed);
            sOwing = 0;
        }
        for (Owed const& o : owed)
        {
            Player* owner = ObjectAccessor::FindConnectedPlayer(ObjectGuid::Create<HighGuid::Player>(o.by.guid));
            // Its own borrowed craft would refuse the progress: next time.
            if (uint32 busy = 0; owner && Borrowing(owner, busy))
            {
                std::lock_guard<std::mutex> guard(sLock);
                sOwed.push_back(o);
                ++sOwing;
                continue;
            }
            bool const here = owner && owner->IsInWorld();
            if (!o.crafted)
            {
                if (here)
                {
                    owner->UpdateAchievementCriteria(ACHIEVEMENT_CRITERIA_TYPE_CAST_SPELL, o.spell);
                    owner->UpdateAchievementCriteria(ACHIEVEMENT_CRITERIA_TYPE_CAST_SPELL2, o.spell);
                }
                continue;
            }
            if (here)
            {
                GiveCredit(owner, o.spell, 1);
                GivePoints(owner, o.by.skill, o.point);
                continue;
            }
            CharacterDatabase.Execute(Acore::StringFormat("INSERT INTO {} (`guid`, `spell`, `count`) VALUES ({}, {}, 1) ON DUPLICATE KEY UPDATE `count` = `count` + 1", CREDIT, o.by.guid, o.spell));
            if (o.point)
                CharacterDatabase.Execute(Acore::StringFormat("INSERT INTO {} (`guid`, `skill`, `points`) VALUES ({}, {}, 1) ON DUPLICATE KEY UPDATE `points` = `points` + 1", POINTS_TABLE, o.by.guid, o.by.skill));
        }
    }

    void PayAtLogin(Player* player)
    {
        WorldSession* session = player->GetSession();
        ObjectGuid const asked = player->GetGUID();
        session->GetQueryProcessor().AddCallback(CharacterDatabase.AsyncQuery(Acore::StringFormat("SELECT CAST(1 AS UNSIGNED), CAST(`spell` AS UNSIGNED), CAST(`count` AS UNSIGNED) FROM {} WHERE `guid` = {} UNION ALL SELECT CAST(2 AS UNSIGNED), CAST(`skill` AS UNSIGNED), CAST(`points` AS UNSIGNED) FROM {} WHERE `guid` = {}", CREDIT, asked.GetCounter(), POINTS_TABLE, asked.GetCounter()))
            .WithCallback([session, asked](QueryResult result)
            {
                Player* current = session->GetPlayer();
                if (!result || !current || current->GetGUID() != asked)
                    return;
                uint32 total = 0, won = 0;
                do
                {
                    bool const points = (*result)[0].Get<uint64>() == 2;
                    uint32 const id = uint32((*result)[1].Get<uint64>()), count = uint32((*result)[2].Get<uint64>());
                    char const* table = points ? POINTS_TABLE : CREDIT;
                    char const* key = points ? "`skill`" : "`spell`";
                    char const* amount = points ? "`points`" : "`count`";
                    // Less what is paid here: another craft may have been added since it was read.
                    CharacterDatabaseTransaction trans = CharacterDatabase.BeginTransaction();
                    trans->Append(Acore::StringFormat("UPDATE {0} SET {1} = {1} - {2} WHERE `guid` = {3} AND {4} = {5} AND {1} >= {2}", table, amount, count, asked.GetCounter(), key, id));
                    trans->Append(Acore::StringFormat("DELETE FROM {} WHERE `guid` = {} AND {} = {} AND {} = 0", table, asked.GetCounter(), key, id, amount));
                    CharacterDatabase.CommitTransaction(trans);
                    if (points)
                        GivePoints(current, id, count);
                    else
                        GiveCredit(current, id, count);
                    (points ? won : total) += count;
                } while (result->NextRow());
                // The tables no longer have it, so a crash before the next save would lose it.
                current->SaveToDB(false, false);
                LOG_INFO("module", "mod-forever-journal: {} got credit for {} crafts other characters made with its recipes, and {} skill points", current->GetName(), total, won);
            }));
    }

    // -------------------------------------------------------------------------
    // making and buying poisons

    void HandlePoison(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 item = 0, count = 0;
        if (args.size() < 5 || !ParseUInt(args[2], item) || !ParseUInt(args[3], count) || args[4].size() != 1 || !count || count > MAX_POISONS)
        {
            SendError(player, req, "bad");
            return;
        }
        Account::View const view = Account::ViewFromLetter(args[4][0], Account::View::CHARACTER);
        Account::Load(player, {}, [req, item, count, view](Player* viewer, Account::Snapshot const& snap)
        {
            if (!viewer)
                return;
            auto answer = [viewer, &req](bool ok, std::string const& text)
            {
                Send(viewer, "CRFPR:" + req + ":" + (ok ? "ok" : "err") + ":" + Escape(text, 160));
                Send(viewer, "CRFPE:" + req);
            };
            ItemTemplate const* proto = sObjectMgr->GetItemTemplate(item);
            if (!proto || !Recipes::IsPoison(*proto))
                return answer(false, "That is no poison.");
            bool const own = viewer->getClass() == CLASS_ROGUE && viewer->GetLevel() >= proto->RequiredLevel;
            bool const other = std::any_of(snap.characters.begin(), snap.characters.end(), [&](Account::Character const& ch) { return ch.cls == CLASS_ROGUE && ch.level >= proto->RequiredLevel && snap.InView(ch.guid, view); });
            if (!own && !other)
                return answer(false, "It takes a rogue of level " + std::to_string(proto->RequiredLevel) + " in this view.");
            uint8 const stage = Era::State(viewer);
            if (Era::Locked(viewer, Crafting::PoisonEra(item)))
                return answer(false, "Your progression has not reached that poison yet.");
            if (!CanAct(viewer))
                return answer(false, "You can't do that right now.");
            if (!viewer->IsAlive())
                return answer(false, "You are dead.");
            if (viewer->IsInCombat())
                return answer(false, "You can't do that in combat.");

            std::array<Material, 3> const* materials = MaterialsAt(item, stage);
            uint32 const cost = materials ? 0 : Crafting::PoisonPrice(item) * count;
            if (materials)
            {
                for (Material const& m : *materials)
                    if (m.item && !viewer->HasItemCount(m.item, m.count * count))
                        return answer(false, "The materials are not in your bags.");
            }
            else if (!viewer->HasEnoughMoney(cost))
                return answer(false, "You don't have enough gold.");
            ItemPosCountVec dest;
            if (viewer->CanStoreNewItem(NULL_BAG, NULL_SLOT, dest, item, count) != EQUIP_ERR_OK)
                return answer(false, "There is no room in your bags for it.");

            // The poison goes in first: the place found for it may not be there once the materials are gone from their stacks.
            Item* made = viewer->StoreNewItem(dest, item, true);
            if (!made)
                return answer(false, "There is no room in your bags for it.");
            if (materials)
            {
                for (Material const& m : *materials)
                    if (m.item)
                        viewer->DestroyItemCount(m.item, m.count * count, true);
            }
            else
                viewer->ModifyMoney(-int32(cost));
            viewer->SendNewItem(made, count, !materials, bool(materials));
            answer(true, materials ? "made" : "bought");
        });
    }

    // -------------------------------------------------------------------------
    // the Overview

    // What only a character with the profession has. The addon names them by number (TofuProfessionOverview.lua): add at the end.
    enum Bonus : uint8
    {
        GEMS = 1,       // Jewelcrafting: three gems of its own
        SOCKETS,        // Blacksmithing: a socket in bracers and gloves
        RINGS,          // Enchanting: both rings
        TINKERS,        // Engineering: cloak, gloves, belt, boots
        SHOULDERS,      // Inscription
        FUR,            // Leatherworking: bracers
        LEGS,           // Leatherworking: any leg armor; no stronger than the one sold, but a reminder (Chris)
        CLOAK,          // Tailoring
        MIXOLOGY,       // Alchemy, passive
        TOUGHNESS,      // Mining, by rank
        ANATOMY,        // Skinning, by rank
        LIFEBLOOD,      // Herbalism, by rank
    };

    // One worn item: its enchantments by EnchantmentSlot.
    using Worn = std::array<std::array<uint32, MAX_INSPECTED_ENCHANTMENT_SLOT>, EQUIPMENT_SLOT_END>;

    bool Of(uint32 enchantment, uint32 skill)
    {
        SpellItemEnchantmentEntry const* e = enchantment ? sSpellItemEnchantmentStore.LookupEntry(enchantment) : nullptr;
        return e && e->requiredSkill == skill;
    }

    // The equipment slots whose enchantments the bonuses look at, and the inventory type an enchant for each asks for.
    struct Place { Bonus bonus; uint32 skill; uint8 slot; InventoryType type; };
    constexpr Place PLACES[] =
    {
        { SOCKETS, Recipes::BLACKSMITHING, EQUIPMENT_SLOT_WRISTS, INVTYPE_WRISTS }, { SOCKETS, Recipes::BLACKSMITHING, EQUIPMENT_SLOT_HANDS, INVTYPE_HANDS },
        { RINGS, Recipes::ENCHANTING, EQUIPMENT_SLOT_FINGER1, INVTYPE_FINGER },
        { TINKERS, Recipes::ENGINEERING, EQUIPMENT_SLOT_BACK, INVTYPE_CLOAK }, { TINKERS, Recipes::ENGINEERING, EQUIPMENT_SLOT_HANDS, INVTYPE_HANDS }, { TINKERS, Recipes::ENGINEERING, EQUIPMENT_SLOT_WAIST, INVTYPE_WAIST }, { TINKERS, Recipes::ENGINEERING, EQUIPMENT_SLOT_FEET, INVTYPE_FEET },
        { SHOULDERS, Recipes::INSCRIPTION, EQUIPMENT_SLOT_SHOULDERS, INVTYPE_SHOULDERS },
        { FUR, Recipes::LEATHERWORKING, EQUIPMENT_SLOT_WRISTS, INVTYPE_WRISTS }, { LEGS, Recipes::LEATHERWORKING, EQUIPMENT_SLOT_LEGS, INVTYPE_LEGS },
        { CLOAK, Recipes::TAILORING, EQUIPMENT_SLOT_BACK, INVTYPE_CLOAK },
    };

    // The O rows: what a character of the profession can choose from, worked out from the recipes once.
    std::vector<std::string> const& Choices()
    {
        static std::vector<std::string> const rows = []
        {
            std::vector<std::string> out;
            auto add = [&out](Bonus bonus, uint32 slot, Recipes::Recipe const& r, uint32 item, uint32 enchantment)
            {
                SpellItemEnchantmentEntry const* e = sSpellItemEnchantmentStore.LookupEntry(enchantment);
                char const* does = e ? e->description[LOCALE_enUS] : nullptr;
                out.push_back("O," + std::to_string(uint32(bonus)) + "," + std::to_string(slot) + "," + std::to_string(r.spell) + "," + std::to_string(item) + "," + std::to_string(enchantment) + "," + std::to_string(r.learnAt) + "," + (does && *does ? Escape(does, 60) : std::string("-")));
            };
            for (Recipes::Recipe const& r : Recipes::Of(Recipes::JEWELCRAFTING))
                if (ItemTemplate const* gem = r.missing == Recipes::Missing::NOT ? sObjectMgr->GetItemTemplate(r.item) : nullptr)
                    if (GemPropertiesEntry const* cut = gem->GemProperties ? sGemPropertiesStore.LookupEntry(gem->GemProperties) : nullptr)
                        if (Of(cut->spellitemenchantement, Recipes::JEWELCRAFTING))
                            add(GEMS, 0, r, r.item, cut->spellitemenchantement);
            for (Place const& place : PLACES)
                for (Recipes::Recipe const& r : Recipes::Of(place.skill))
                    if (SpellInfo const* info = r.missing == Recipes::Missing::NOT ? sSpellMgr->GetSpellInfo(r.spell) : nullptr)
                        for (SpellEffectInfo const& eff : info->Effects)
                            if ((eff.Effect == SPELL_EFFECT_ENCHANT_ITEM || eff.Effect == SPELL_EFFECT_ENCHANT_ITEM_PRISMATIC) && (info->EquippedItemInventoryTypeMask & (1 << place.type)) && Of(uint32(eff.MiscValue), place.skill))
                                add(place.bonus, uint32(place.slot) + 1, r, 0, uint32(eff.MiscValue));
            return out;
        }();
        return rows;
    }

    void AddBonuses(std::vector<std::string>& rows, std::size_t at, Worn const& worn, std::map<uint32, std::pair<uint32, uint32>> const& skills)
    {
        auto value = [&skills](uint32 skill) { auto const itr = skills.find(skill); return itr == skills.end() ? 0u : itr->second.first; };
        auto add = [&](Bonus bonus, uint32 have, uint32 of, uint32 needs, std::string const& without, std::string const& used = "")
        {
            rows.push_back("B," + std::to_string(at) + "," + std::to_string(uint32(bonus)) + "," + std::to_string(have) + "," + std::to_string(of) + "," + std::to_string(needs) + "," + (without.empty() ? "-" : without) + "," + (used.empty() ? "-" : used));
        };
        // Equipment slots whose enchantment slot should have one that needs the skill (0: any at all).
        auto slots = [&](Bonus bonus, uint32 needs, std::vector<uint8> const& where, EnchantmentSlot enchantment, uint32 skill)
        {
            uint32 have = 0;
            std::string without, used;
            for (uint8 slot : where)
                if (uint32 const id = worn[slot][enchantment]; skill ? Of(id, skill) : id != 0)
                {
                    ++have;
                    used += (used.empty() ? "" : "/") + std::to_string(id);
                }
                else
                    without += (without.empty() ? "" : "/") + std::to_string(uint32(slot) + 1);
            add(bonus, have, uint32(where.size()), needs, without, used);
        };
        if (value(Recipes::JEWELCRAFTING))
        {
            uint32 gems = 0;
            std::string used;
            for (auto const& item : worn)
                for (uint8 s : { SOCK_ENCHANTMENT_SLOT, SOCK_ENCHANTMENT_SLOT_2, SOCK_ENCHANTMENT_SLOT_3 })
                    if (Of(item[s], Recipes::JEWELCRAFTING))
                    {
                        ++gems;
                        used += (used.empty() ? "" : "/") + std::to_string(item[s]);
                    }
            add(GEMS, std::min<uint32>(gems, 3), 3, 350, "", used);
        }
        if (value(Recipes::BLACKSMITHING))
            slots(SOCKETS, 400, { EQUIPMENT_SLOT_WRISTS, EQUIPMENT_SLOT_HANDS }, PRISMATIC_ENCHANTMENT_SLOT, Recipes::BLACKSMITHING);
        if (value(Recipes::ENCHANTING))
            slots(RINGS, 400, { EQUIPMENT_SLOT_FINGER1, EQUIPMENT_SLOT_FINGER2 }, PERM_ENCHANTMENT_SLOT, Recipes::ENCHANTING);
        if (value(Recipes::ENGINEERING))
            slots(TINKERS, 350, { EQUIPMENT_SLOT_BACK, EQUIPMENT_SLOT_HANDS, EQUIPMENT_SLOT_WAIST, EQUIPMENT_SLOT_FEET }, PERM_ENCHANTMENT_SLOT, Recipes::ENGINEERING);
        if (value(Recipes::INSCRIPTION))
            slots(SHOULDERS, 400, { EQUIPMENT_SLOT_SHOULDERS }, PERM_ENCHANTMENT_SLOT, Recipes::INSCRIPTION);
        if (value(Recipes::LEATHERWORKING))
        {
            slots(FUR, 400, { EQUIPMENT_SLOT_WRISTS }, PERM_ENCHANTMENT_SLOT, Recipes::LEATHERWORKING);
            slots(LEGS, 1, { EQUIPMENT_SLOT_LEGS }, PERM_ENCHANTMENT_SLOT, 0);
        }
        if (value(Recipes::TAILORING))
            slots(CLOAK, 400, { EQUIPMENT_SLOT_BACK }, PERM_ENCHANTMENT_SLOT, Recipes::TAILORING);
        if (uint32 const v = value(Recipes::ALCHEMY))
            add(MIXOLOGY, v >= 50, 1, 50, "");
        for (auto const& [skill, bonus] : std::initializer_list<std::pair<uint32, Bonus>>{ { Recipes::MINING, TOUGHNESS }, { Recipes::SKINNING, ANATOMY }, { Recipes::HERBALISM, LIFEBLOOD } })
            if (uint32 const v = value(skill))
                add(bonus, std::min<uint32>(v / 75, 6), 6, 75, "");
    }

    // The profession of a daily, by its quest sort: Cooking, Fishing, and Jewelcrafting are the ones with dailies in 3.3.5a.
    uint32 DailyOf(uint32 quest)
    {
        Quest const* q = sObjectMgr->GetQuestTemplate(quest);
        if (!q || !q->IsDaily())
            return 0;
        switch (q->GetZoneOrSort())
        {
            case -QUEST_SORT_COOKING:       return Recipes::COOKING;
            case -QUEST_SORT_FISHING:       return Recipes::FISHING;
            case -QUEST_SORT_JEWELCRAFTING: return Recipes::JEWELCRAFTING;
            default:                        return 0;
        }
    }

    std::vector<uint32> const& ProfessionSkills()
    {
        static std::vector<uint32> const list = { Recipes::ALCHEMY, Recipes::BLACKSMITHING, Recipes::ENCHANTING, Recipes::ENGINEERING, Recipes::HERBALISM, Recipes::INSCRIPTION, Recipes::JEWELCRAFTING, Recipes::LEATHERWORKING, Recipes::MINING, Recipes::SKINNING, Recipes::TAILORING, Recipes::COOKING, Recipes::FIRST_AID, Recipes::FISHING };
        return list;
    }

    // What the Overview shows of one character.
    struct Sheet
    {
        std::map<uint32, std::pair<uint32, uint32>> skills;
        Worn worn = {};
        std::map<uint32, std::vector<uint32>> dailies;
    };

    Sheet Live(Player* player)
    {
        Sheet sheet;
        for (uint32 skill : ProfessionSkills())
            if (player->HasSkill(skill))
                sheet.skills[skill] = { player->GetPureSkillValue(skill), player->GetPureMaxSkillValue(skill) };
        for (uint8 slot = 0; slot < EQUIPMENT_SLOT_END; ++slot)
            if (Item* item = player->GetItemByPos(INVENTORY_SLOT_BAG_0, slot))
                for (uint8 s = 0; s < MAX_INSPECTED_ENCHANTMENT_SLOT; ++s)
                    sheet.worn[slot][s] = item->GetEnchantmentId(EnchantmentSlot(s));
        return sheet;
    }

    void HandleOverview(Player* player, std::string const& req)
    {
        Account::Load(player, {}, [req](Player* viewer, Account::Snapshot const& snap)
        {
            if (!viewer)
                return;
            std::string guids, skills;
            for (Account::Character const& ch : snap.characters)
                guids += (guids.empty() ? "" : ",") + std::to_string(ch.guid);
            for (uint32 skill : ProfessionSkills())
                skills += (skills.empty() ? "" : ",") + std::to_string(skill);
            WorldSession* session = viewer->GetSession();
            ObjectGuid const asked = viewer->GetGUID();
            std::string const sql = Acore::StringFormat("SELECT CAST(1 AS UNSIGNED), v.`guid`, v.`skill`, v.`value`, v.`max`, '' FROM ({1}) v "
                "UNION ALL SELECT CAST(2 AS UNSIGNED), CAST(ci.`guid` AS UNSIGNED), CAST(ci.`slot` AS UNSIGNED), CAST(0 AS UNSIGNED), CAST(0 AS UNSIGNED), ii.`enchantments` FROM `character_inventory` ci JOIN `item_instance` ii ON ii.`guid` = ci.`item` WHERE ci.`guid` IN ({0}) AND ci.`bag` = 0 AND ci.`slot` < {2} "
                "UNION ALL SELECT CAST(3 AS UNSIGNED), CAST(`guid` AS UNSIGNED), CAST(`quest` AS UNSIGNED), CAST(0 AS UNSIGNED), CAST(0 AS UNSIGNED), '' FROM `character_queststatus_daily` WHERE `guid` IN ({0})", guids, Crafting::SkillValues(guids, skills), uint32(EQUIPMENT_SLOT_END));
            session->GetQueryProcessor().AddCallback(CharacterDatabase.AsyncQuery(sql).WithCallback([session, asked, req, characters = snap.characters](QueryResult result)
            {
                Player* current = session->GetPlayer();
                if (!current || current->GetGUID() != asked)
                    return;
                uint32 const me = asked.GetCounter();
                std::unordered_map<uint32, Sheet> sheets;
                if (result)
                    do
                    {
                        Field* f = result->Fetch();
                        uint32 const guid = uint32(f[1].Get<uint64>()), id = uint32(f[2].Get<uint64>());
                        Sheet& sheet = sheets[guid];
                        switch (f[0].Get<uint64>())
                        {
                            case 1:
                                sheet.skills[id] = { uint32(f[3].Get<uint64>()), uint32(f[4].Get<uint64>()) };
                                break;
                            case 2:
                            {
                                // Three numbers for each enchantment slot: the enchantment, its duration, its charges.
                                std::string const text = f[5].Get<std::string>();
                                std::vector<std::string_view> const tokens = Acore::Tokenize(text, ' ', false);
                                for (uint8 s = 0; id < EQUIPMENT_SLOT_END && s < MAX_INSPECTED_ENCHANTMENT_SLOT && std::size_t(s) * 3 < tokens.size(); ++s)
                                    sheet.worn[id][s] = Acore::StringTo<uint32>(tokens[std::size_t(s) * 3]).value_or(0);
                                break;
                            }
                            default:
                                if (guid != me)
                                    if (uint32 const skill = DailyOf(id))
                                        sheet.dailies[skill].push_back(id);
                        }
                    } while (result->NextRow());
                sheets[me] = Live(current);
                for (auto const& [id, quest] : sObjectMgr->GetQuestTemplates())
                    if (uint32 const skill = DailyOf(id))
                        if (current->IsDailyQuestDone(id))
                            sheets[me].dailies[skill].push_back(id);

                std::vector<std::string> rows = Choices();
                std::map<uint32, std::string> titles;
                for (std::size_t i = 0; i < characters.size(); ++i)
                {
                    Account::Character const& ch = characters[i];
                    rows.push_back("C," + std::to_string(ch.guid) + "," + Escape(ch.name, 24) + "," + std::to_string(uint32(ch.cls)) + "," + (ch.team == TEAM_HORDE ? "H" : "A") + "," + std::to_string(uint32(ch.level)) + "," + std::to_string(uint32(ch.race)) + "," + std::to_string(uint32(ch.gender)));
                }
                for (std::size_t i = 0; i < characters.size(); ++i)
                {
                    auto const itr = sheets.find(characters[i].guid);
                    if (itr == sheets.end())
                        continue;
                    Sheet const& sheet = itr->second;
                    std::string const at = std::to_string(i + 1);
                    for (auto const& [skill, value] : sheet.skills)
                        rows.push_back("P," + at + "," + std::to_string(skill) + "," + std::to_string(value.first) + "," + std::to_string(value.second));
                    AddBonuses(rows, i + 1, sheet.worn, sheet.skills);
                    for (auto const& [skill, quests] : sheet.dailies)
                    {
                        std::string list;
                        for (uint32 quest : quests)
                        {
                            list += (list.empty() ? "" : "/") + std::to_string(quest);
                            if (Quest const* q = sObjectMgr->GetQuestTemplate(quest))
                                titles[quest] = q->GetTitle();
                        }
                        rows.push_back("D," + at + "," + std::to_string(skill) + "," + list);
                    }
                }
                for (auto const& [quest, title] : titles)
                    rows.push_back("Q," + std::to_string(quest) + "," + Escape(title, 80) + "," + Quests::WhoFields(quest));
                int64 const reset = std::max<int64>(0, (sWorld->GetNextDailyQuestsResetTime() - GameTime::GetGameTime()).count());
                Send(current, "CRFOR:" + req + ":" + std::to_string(rows.size()) + ":" + std::to_string(sWorld->getIntConfig(CONFIG_MAX_PRIMARY_TRADE_SKILL)) + ":" + std::to_string(reset));
                SendRows(current, "CRFOD:" + req, rows);
                Send(current, "CRFOE:" + req);
            }));
        });
    }

    // Only a craft this file started: another cast is the client's to cancel.
    void HandleStop(Player* player, std::string const& req)
    {
        uint32 spell = 0;
        {
            std::lock_guard<std::mutex> guard(sLock);
            if (auto const itr = sCrafts.find(player->GetGUID().GetCounter()); itr != sCrafts.end())
                spell = itr->second.spell;
        }
        if (spell)
            player->InterruptNonMeleeSpells(false, spell, false, true);
        Send(player, "CRFXR:" + req + ":ok");
        Send(player, "CRFXE:" + req);
    }

    void HandleCrafting(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        if (command == "CRF")
            HandleCraft(player, req, args);
        else if (command == "CRFW")
            HandleWho(player, req, args);
        else if (command == "CRFP")
            HandlePoison(player, req, args);
        else if (command == "CRFO")
            HandleOverview(player, req);
        else if (command == "CRFX")
            HandleStop(player, req);
        else if (command == "CRFC")
            HandleConversions(player, req);
        else if (command == "CRFU")
            HandleUse(player, req, args);
        else
            SendError(player, req, "unknown");
    }

    // -------------------------------------------------------------------------
    // hooks

    class JournalTofuCraftingPlayer : public PlayerScript
    {
    public:
        JournalTofuCraftingPlayer() : PlayerScript("JournalTofuCraftingPlayer", { PLAYERHOOK_ON_LOGIN, PLAYERHOOK_ON_LOGOUT, PLAYERHOOK_ON_LEARN_SPELL, PLAYERHOOK_ON_FORGOT_SPELL, PLAYERHOOK_CAN_LEARN_SPELL, PLAYERHOOK_ON_UPDATE_CRAFTING_SKILL, PLAYERHOOK_ON_CREATE_ITEM, PLAYERHOOK_ON_CAN_UPDATE_SKILL, PLAYERHOOK_ON_BEFORE_CRITERIA_PROGRESS }) { }

        void OnPlayerLogin(Player* player) override
        {
            if (GetConfig().enabled && Account::Tracked(player))
                PayAtLogin(player);
        }

        void OnPlayerLogout(Player* player) override
        {
            Craft craft;
            if (sUnderWay)
                Drop(player->GetGUID().GetCounter(), 0, craft);
        }

        void OnPlayerLearnSpell(Player* player, uint32 spell) override
        {
            if (GetConfig().enabled && Recipes::Find(spell) && Account::Tracked(player))
                CharacterDatabase.Execute(Acore::StringFormat("INSERT IGNORE INTO {} (`guid`, `spell`, `learned`) VALUES ({}, {}, {})", LEARNED, player->GetGUID().GetCounter(), spell, uint32(GameTime::GetGameTime().count())));
        }

        void OnPlayerForgotSpell(Player* player, uint32 spell) override
        {
            if (GetConfig().enabled && Recipes::Find(spell) && Account::Tracked(player))
                CharacterDatabase.Execute(Acore::StringFormat("DELETE FROM {} WHERE `guid` = {} AND `spell` = {}", LEARNED, player->GetGUID().GetCounter(), spell));
        }

        // A discovery made with a borrowed recipe would teach the caster one of a profession it doesn't have.
        bool OnPlayerCanLearnSpell(Player* player, uint32 spell) override
        {
            uint32 borrowed = 0;
            bool made = false;
            if (!Borrowing(player, borrowed, &made) || made)
                return true;
            Recipes::Recipe const* recipe = Recipes::Find(spell);
            return !recipe || !recipe->discovery;
        }

        // Once for each craft that makes an item or puts a permanent enchant on one; the core has looked for a discovery by then.
        void OnPlayerUpdateCraftingSkill(Player* player, SkillLineAbilityEntry const* ability, uint32 /*level*/, uint32& /*gain*/) override
        {
            if (!sUnderWay || !ability)
                return;
            std::lock_guard<std::mutex> guard(sLock);
            auto const itr = sCrafts.find(player->GetGUID().GetCounter());
            if (itr != sCrafts.end() && itr->second.spell == ability->Spell)
                itr->second.made = true;
        }

        // The skill point of a borrowed craft is the crafter's, also when the caster has the profession.
        bool OnPlayerCanUpdateSkill(Player* player, uint32 /*skill*/) override
        {
            uint32 spell = 0;
            return !Borrowing(player, spell);
        }

        // What a borrowed craft made, for the crafter's specialization. A cast makes one kind of item.
        void OnPlayerCreateItem(Player* player, Item* item, uint32 count) override
        {
            if (!sUnderWay || !item)
                return;
            std::lock_guard<std::mutex> guard(sLock);
            auto const itr = sCrafts.find(player->GetGUID().GetCounter());
            if (itr == sCrafts.end() || !itr->second.by.guid)
                return;
            Recipes::Recipe const* recipe = Recipes::Find(itr->second.spell);
            if (!recipe || recipe->item != item->GetEntry())
                return;
            itr->second.item = item->GetEntry();
            itr->second.count += count;
        }

        bool OnPlayerBeforeCriteriaProgress(Player* player, AchievementCriteriaEntry const* criteria) override
        {
            if (!sUnderWay || !criteria)
                return true;
            uint32 spell = 0;
            if (criteria->requiredType == ACHIEVEMENT_CRITERIA_TYPE_CAST_SPELL || criteria->requiredType == ACHIEVEMENT_CRITERIA_TYPE_CAST_SPELL2)
                return !Borrowing(player, spell) || criteria->cast_spell.spellID != spell;
            return !ProfessionGoals::Is(criteria->referredAchievement) || !Borrowing(player, spell);
        }
    };

    // How a craft ends. Everyone's casts come here, so both ask sUnderWay first.
    class JournalTofuCraftingSpells : public AllSpellScript
    {
    public:
        JournalTofuCraftingSpells() : AllSpellScript("JournalTofuCraftingSpells", { ALLSPELLHOOK_ON_CAST_CANCEL, ALLSPELLHOOK_ON_CAST }) { }

        // The end of a cast that went through, after its effects and criteria.
        void OnSpellCast(Spell* /*spell*/, Unit* caster, SpellInfo const* info, bool /*skipCheck*/) override
        {
            Craft craft;
            Player* player = Take(caster, info, craft);
            if (!player)
                return;
            uint32 const extra = Specialize(player, craft);
            Recipes::Recipe const* recipe = Recipes::Find(craft.spell);
            uint32 value = craft.by.value, max = craft.by.max;
            if (craft.by.guid)
            {
                // Rolled here, so that the answer has the new skill.
                bool const point = craft.made && irand(1, 1000) <= ChanceFor(recipe, value, max);
                if (point)
                    value = std::min(max, value + sWorld->getIntConfig(CONFIG_SKILL_GAIN_CRAFTING));
                std::lock_guard<std::mutex> guard(sLock);
                sOwed.push_back({ craft.by, craft.spell, craft.made, point });
                ++sOwing;
            }
            else if (uint32 const skill = SkillOf(craft.spell))
            {
                value = player->GetPureSkillValue(skill);
                max = player->GetPureMaxSkillValue(skill);
            }
            Answer(player, craft.req, true, craft.by.name, extra, value, max, ChanceFor(recipe, value, max));
        }

        void OnSpellCastCancel(Spell* /*spell*/, Unit* caster, SpellInfo const* info, bool /*bySelf*/) override
        {
            Craft craft;
            if (Player* player = Take(caster, info, craft))
                Answer(player, craft.req, false, "The craft was interrupted.");
        }

    private:
        static Player* Take(Unit* caster, SpellInfo const* info, Craft& craft)
        {
            Player* player = sUnderWay && caster && info ? caster->ToPlayer() : nullptr;
            if (!player)
                return nullptr;
            uint32 const guid = player->GetGUID().GetCounter();
            uint32 serial = 0;
            {
                std::lock_guard<std::mutex> guard(sLock);
                auto const itr = sCrafts.find(guid);
                if (itr == sCrafts.end() || itr->second.spell != info->Id)
                    return nullptr;
                serial = itr->second.serial;
            }
            return Drop(guid, serial, craft) ? player : nullptr;
        }
    };

    class JournalTofuCraftingWorld : public WorldScript
    {
    public:
        JournalTofuCraftingWorld() : WorldScript("JournalTofuCraftingWorld", { WORLDHOOK_ON_STARTUP, WORLDHOOK_ON_UPDATE }) { }

        // Rows of characters that are gone.
        void OnStartup() override
        {
            if (!GetConfig().enabled)
                return;
            for (char const* table : { LEARNED, CREDIT, POINTS_TABLE })
                CharacterDatabase.Execute(Acore::StringFormat("DELETE t FROM {} t LEFT JOIN `characters` c ON c.`guid` = t.`guid` WHERE c.`guid` IS NULL", table));
            if (QueryResult result = WorldDatabase.Query("SELECT CAST(`spellId` AS UNSIGNED), CAST(`requiredSpecialization` AS UNSIGNED), `additionalCreateChance`, CAST(`additionalMaxNum` AS SIGNED) FROM `skill_extra_item_template`"))
                do
                    sExtras[uint32((*result)[0].Get<uint64>())] = { uint32((*result)[1].Get<uint64>()), (*result)[2].Get<float>(), int32((*result)[3].Get<int64>()) };
                while (result->NextRow());
            if (QueryResult result = WorldDatabase.Query("SELECT CAST(`spellId` AS UNSIGNED), CAST(`requiredSpecialization` AS UNSIGNED), `perfectCreateChance`, CAST(`perfectItemType` AS UNSIGNED) FROM `skill_perfect_item_template`"))
                do
                    sPerfects[uint32((*result)[0].Get<uint64>())] = { uint32((*result)[1].Get<uint64>()), (*result)[2].Get<float>(), uint32((*result)[3].Get<uint64>()) };
                while (result->NextRow());
        }

        void OnUpdate(uint32 /*diff*/) override
        {
            if (sOwing)
                Settle();
        }
    };
}

namespace Journal::Crafting
{
    bool MakesPoisons(uint8 stage) { return Era::On() && stage < Era::WOTLK; }

    uint8 PoisonEra(uint32 item)
    {
        PoisonRecipe const* p = FindPoison(item);
        if (!Era::On())
            return Era::CLASSIC;
        return !p ? Era::WOTLK : p->classic[0].item ? Era::CLASSIC : Era::TBC;
    }

    std::string PoisonMaterials(uint32 item, uint8 stage)
    {
        std::string out;
        if (std::array<Material, 3> const* list = MaterialsAt(item, stage))
            for (Material const& m : *list)
                if (m.item)
                    out += (out.empty() ? "" : "/") + std::to_string(m.item) + "*" + std::to_string(m.count);
        return out;
    }

    uint32 PoisonPrice(uint32 item)
    {
        ItemTemplate const* proto = sObjectMgr->GetItemTemplate(item);
        return proto ? uint32(std::max<int32>(0, proto->BuyPrice)) / std::max<uint32>(1, proto->BuyCount) : 0;
    }

    std::string SkillValues(std::string const& guids, std::string const& skills)
    {
        return Acore::StringFormat("SELECT CAST(s.`guid` AS UNSIGNED) AS `guid`, CAST(s.`skill` AS UNSIGNED) AS `skill`, CAST(GREATEST(s.`value`, LEAST(s.`max`, s.`value` + COALESCE(p.`points`, 0) * {})) AS UNSIGNED) AS `value`, CAST(s.`max` AS UNSIGNED) AS `max` FROM `character_skills` s LEFT JOIN {} p ON p.`guid` = s.`guid` AND p.`skill` = s.`skill` WHERE s.`guid` IN ({}) AND s.`skill` IN ({})", sWorld->getIntConfig(CONFIG_SKILL_GAIN_CRAFTING), POINTS_TABLE, guids, skills);
    }
}

void AddJournalTofuCrafting()
{
    Journal::RegisterCommand("CRF", HandleCrafting, 1.0f);
    new JournalTofuCraftingPlayer();
    new JournalTofuCraftingSpells();
    new JournalTofuCraftingWorld();
#ifdef TOFU_CORE_PATCH_0012_CRAFTER_TOOLS
    TofuHasTool = HasTool;
#endif
}
