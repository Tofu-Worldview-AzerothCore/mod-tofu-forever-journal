/*
 * mod-forever-journal, Tofu Worldview fork: crafting from the Professions tab, poisons, and the tab's Overview (Chris, 2026-12-26; claude/cj/professions/crafting.md). Addon side: addon/Journal/TofuProfessions.lua and TofuProfessionOverview.lua.
 *
 * Crafting: the server casts the recipe for the character with Player::CastSpell, not triggered, so the core checks the crafting station, the tools, the reagents in the bags, and the room for what is made as for any cast. Only the test that the character has the spell is missing there (it is in the packet handler), and that is the point: a recipe any character of the account knows will do, but in the character view. Refused: a recipe past the character's progression stage, runes, research, and any borrowed recipe on a character with a challenge, because Self-Made goes by the crafter's name on the item.
 *
 * Credit: a borrowed craft counts for the character that learned the recipe first, not for the one that cast it. While a borrowed cast runs, the caster's own progress on the profession achievements and on criteria for casting that spell is refused; the owner then gets the core's crafting hook and those criteria instead, on the world thread between two map updates, or at its next login from the credit table when it is offline. Nothing it could discover is taught to the caster. A socket enchant runs no crafting hook in the core, so it counts for nobody's crafting.
 *
 * Enchants that ask for a profession's skill (rings, sockets, tinkers, embroideries, fur linings, a scribe's inscriptions) are refused on a character without it: the core would take the materials and the old enchant, and the new one would do nothing.
 *
 * Who learned a recipe first: the learned table has the date of every recipe learned since it exists. A recipe with no date was known before that, so it comes first; among those the highest skill in the profession, then the oldest character.
 *
 * Poisons: rogues made them until Wrath took the skill out, and the client's spell data no longer has the recipes. So the server takes the materials and gives the poison itself, by the recipes of the original game before stage 8 and The Burning Crusade's from there (MATERIALS, from the spell data of those two versions). From stage 13 on, and for everyone outside Progression, a poison costs its vendor price instead. A character of any class can do it once a rogue of the view has the poison's level.
 *
 *   CRF:<req>:<spell>:<view>[:<where>:<bag>:<slot>]   -> CRFR:<req>:<ok or err>:<text>, CRFE, sent when the cast has ended
 *       where P: the item to enchant is in the backpack (bag 0) or a bag (1 to 4), slot from 1; E: it is worn, slot as the client counts, 1 to 19. A vellum is enchanted the same way.
 *       text: for ok the character that gets the credit, or - for the caster itself; for err why not
 *   CRFP:<req>:<item>:<count>:<view>                   -> CRFPR:<req>:<ok or err>:<text>, CRFPE   makes or buys poisons
 *   CRFO:<req>                                         -> CRFOR:<req>:<rows>:<primary professions a character can have>:<seconds to the daily reset>, CRFOD rows, CRFOE
 *       C,<guid>,<name>,<class>,<team A/H>,<level>       a character of the account, the asking one first; the rows after count these from 1
 *       P,<character>,<skill>,<value>,<max>
 *       B,<character>,<bonus>,<have>,<of>,<skill needed>,<equipment slots without it joined by '/', or ->    bonus: enum Bonus
 *       D,<character>,<skill>,<quests joined by '/'>     profession dailies done since the last reset
 *       Q,<quest>,<title>                                a quest of the D rows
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
#include "JournalTofuSlots.h"
#include "Bag.h"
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
#include "ScriptMgr.h"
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
#include <map>
#include <mutex>
#include <string>
#include <unordered_map>
#include <vector>

namespace
{
    using namespace Journal;

    constexpr char const* LEARNED = "`mod_forever_journal_tofu_professions_learned`";
    constexpr char const* CREDIT = "`mod_forever_journal_tofu_professions_credit`";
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

    struct Craft
    {
        std::string req;
        uint32 spell = 0;
        uint32 owner = 0;       // who knows the recipe, 0 for the caster itself
        std::string ownerName;
        uint32 serial = 0;
        bool made = false;      // the core's crafting hook has run for it
    };

    struct Owed
    {
        uint32 owner;
        uint32 spell;
        bool crafted;           // with the crafting hook, which a socket enchant never runs
    };

    std::mutex sLock;
    std::unordered_map<uint32, Craft> sCrafts;      // by the caster's guid
    std::vector<Owed> sOwed;                        // credit to hand out on the world thread
    std::atomic<uint32> sUnderWay = 0;              // how many are in sCrafts, so that the hooks of everyone else return at once
    std::atomic<uint32> sOwing = 0;
    uint32 sSerial = 0;

    void Answer(Player* player, std::string const& req, bool ok, std::string const& text)
    {
        Send(player, "CRFR:" + req + ":" + (ok ? "ok" : "err") + ":" + Escape(text, 160));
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
        if (itr == sCrafts.end() || !itr->second.owner)
            return false;
        spell = itr->second.spell;
        if (made)
            *made = itr->second.made;
        return true;
    }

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

    void Start(Player* player, std::string const& req, uint32 spell, Target const& target, uint32 owner, std::string const& ownerName)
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
        uint32 serial = 0;
        {
            std::lock_guard<std::mutex> guard(sLock);
            auto [itr, added] = sCrafts.try_emplace(guid);
            if (added)
            {
                serial = ++sSerial;
                itr->second = { req, spell, owner, ownerName, serial, false };
                ++sUnderWay;
            }
        }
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
                Answer(player, req, false, Why(result));
            return;
        }
        Watch(player, guid, serial, spell);
    }

    void HandleCraft(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 spell = 0;
        Target target;
        if (args.size() < 4 || !ParseUInt(args[2], spell) || args[3].size() != 1 || (args.size() > 4 && (args.size() < 7 || args[4].size() != 1 || !ParseUInt(args[5], target.bag) || !ParseUInt(args[6], target.slot))))
        {
            SendError(player, req, "bad");
            return;
        }
        if (args.size() > 4)
            target.where = args[4][0];
        Recipes::Recipe const* recipe = Recipes::Find(spell);
        SpellInfo const* info = sSpellMgr->GetSpellInfo(spell);
        if (!recipe || !info)
        {
            Answer(player, req, false, "The server doesn't know that recipe.");
            return;
        }
        if (player->HasActiveSpell(spell))
        {
            Start(player, req, spell, target, 0, "");
            return;
        }
        Account::View const view = Account::ViewFromLetter(args[3][0], Account::View::CHARACTER);
        uint32 skill = 0;
        SkillLineAbilityMapBounds const bounds = sSpellMgr->GetSkillLineAbilityMapBounds(spell);
        for (auto itr = bounds.first; itr != bounds.second; ++itr)
            skill = itr->second->SkillLine;
        std::string refused;
        if (view == Account::View::CHARACTER)
            refused = "This character doesn't know that recipe. Switch the view to Account to borrow it.";
        else if (skill == Recipes::RUNEFORGING)
            refused = "Runes can't be borrowed.";
        else if (!recipe->item && !Enchants(info))
            refused = "Only recipes that make an item or an enchant can be borrowed.";
        else if (Era::Locked(player, recipe->era))
            refused = "Your progression has not reached that recipe yet.";
        else if (std::string const names = Slots::BlockingChallenges(player); !names.empty())
            refused = "You can't borrow recipes while on a challenge (" + names + ").";
        if (!refused.empty())
        {
            Answer(player, req, false, refused);
            return;
        }
        Account::Load(player, { { Account::KIND_SPELL, { spell } } }, [req, spell, skill, target, view](Player* viewer, Account::Snapshot const& snap)
        {
            if (!viewer)
                return;
            std::map<uint32, std::string> names;
            std::string guids;
            if (std::vector<Account::Done> const* who = snap.Who(Account::KIND_SPELL, spell))
                for (Account::Done const& d : *who)
                    if (Account::Character const* ch = snap.Find(d.guid))
                    {
                        names[d.guid] = ch->name;
                        guids += (guids.empty() ? "" : ",") + std::to_string(d.guid);
                    }
            if (guids.empty() || !snap.Has(Account::KIND_SPELL, spell, view))
            {
                Answer(viewer, req, false, "Nobody in this view knows that recipe.");
                return;
            }
            WorldSession* session = viewer->GetSession();
            ObjectGuid const asked = viewer->GetGUID();
            session->GetQueryProcessor().AddCallback(CharacterDatabase.AsyncQuery(Acore::StringFormat("SELECT CAST(c.`guid` AS UNSIGNED) FROM `characters` c LEFT JOIN {} l ON l.`guid` = c.`guid` AND l.`spell` = {} LEFT JOIN `character_skills` s ON s.`guid` = c.`guid` AND s.`skill` = {} WHERE c.`guid` IN ({}) ORDER BY COALESCE(l.`learned`, 0), COALESCE(s.`value`, 0) DESC, c.`guid` LIMIT 1", LEARNED, spell, skill, guids))
                .WithCallback([session, asked, req, spell, target, names](QueryResult result)
                {
                    Player* current = session->GetPlayer();
                    if (!current || current->GetGUID() != asked)
                        return;
                    uint32 const owner = result ? uint32((*result)[0].Get<uint64>()) : names.begin()->first;
                    auto const itr = names.find(owner);
                    Start(current, req, spell, target, owner, itr != names.end() ? itr->second : "");
                }));
        });
    }

    // -------------------------------------------------------------------------
    // credit

    void GiveCredit(Player* owner, uint32 spell, uint32 count, bool crafted)
    {
        SkillLineAbilityMapBounds const bounds = sSpellMgr->GetSkillLineAbilityMapBounds(spell);
        if (bounds.first == bounds.second)
            return;
        SkillLineAbilityEntry const* ability = bounds.first->second;
        for (uint32 i = 0; i < count; ++i)
        {
            uint32 gain = 0;    // the hook may change it; no skill point comes of it
            if (crafted)
                sScriptMgr->OnPlayerUpdateCraftingSkill(owner, ability, owner->GetPureSkillValue(ability->SkillLine), gain);
            owner->UpdateAchievementCriteria(ACHIEVEMENT_CRITERIA_TYPE_CAST_SPELL, spell);
            owner->UpdateAchievementCriteria(ACHIEVEMENT_CRITERIA_TYPE_CAST_SPELL2, spell);
        }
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
            Player* owner = ObjectAccessor::FindConnectedPlayer(ObjectGuid::Create<HighGuid::Player>(o.owner));
            // Its own borrowed craft would refuse the progress: next time.
            if (uint32 busy = 0; owner && Borrowing(owner, busy))
            {
                std::lock_guard<std::mutex> guard(sLock);
                sOwed.push_back(o);
                ++sOwing;
                continue;
            }
            if (owner && owner->IsInWorld())
                GiveCredit(owner, o.spell, 1, o.crafted);
            else if (o.crafted)
                CharacterDatabase.Execute(Acore::StringFormat("INSERT INTO {} (`guid`, `spell`, `count`) VALUES ({}, {}, 1) ON DUPLICATE KEY UPDATE `count` = `count` + 1", CREDIT, o.owner, o.spell));
        }
    }

    void PayAtLogin(Player* player)
    {
        WorldSession* session = player->GetSession();
        ObjectGuid const asked = player->GetGUID();
        session->GetQueryProcessor().AddCallback(CharacterDatabase.AsyncQuery(Acore::StringFormat("SELECT CAST(`spell` AS UNSIGNED), CAST(`count` AS UNSIGNED) FROM {} WHERE `guid` = {}", CREDIT, asked.GetCounter()))
            .WithCallback([session, asked](QueryResult result)
            {
                Player* current = session->GetPlayer();
                if (!result || !current || current->GetGUID() != asked)
                    return;
                uint32 total = 0;
                do
                {
                    uint32 const spell = uint32((*result)[0].Get<uint64>()), count = uint32((*result)[1].Get<uint64>());
                    // Less what is paid here: another craft may have been added since it was read.
                    CharacterDatabaseTransaction trans = CharacterDatabase.BeginTransaction();
                    trans->Append(Acore::StringFormat("UPDATE {} SET `count` = `count` - {} WHERE `guid` = {} AND `spell` = {} AND `count` >= {}", CREDIT, count, asked.GetCounter(), spell, count));
                    trans->Append(Acore::StringFormat("DELETE FROM {} WHERE `guid` = {} AND `spell` = {} AND `count` = 0", CREDIT, asked.GetCounter(), spell));
                    CharacterDatabase.CommitTransaction(trans);
                    GiveCredit(current, spell, count, true);
                    total += count;
                } while (result->NextRow());
                LOG_INFO("module", "mod-forever-journal: {} got credit for {} crafts other characters made with its recipes", current->GetName(), total);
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
            if (!own)
                if (std::string const names = Slots::BlockingChallenges(viewer); !names.empty())
                    return answer(false, "You can't use another character's poisons while on a challenge (" + names + ").");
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

    void AddBonuses(std::vector<std::string>& rows, std::size_t at, Worn const& worn, std::map<uint32, std::pair<uint32, uint32>> const& skills)
    {
        auto value = [&skills](uint32 skill) { auto const itr = skills.find(skill); return itr == skills.end() ? 0u : itr->second.first; };
        auto add = [&](Bonus bonus, uint32 have, uint32 of, uint32 needs, std::string const& without)
        {
            rows.push_back("B," + std::to_string(at) + "," + std::to_string(uint32(bonus)) + "," + std::to_string(have) + "," + std::to_string(of) + "," + std::to_string(needs) + "," + (without.empty() ? "-" : without));
        };
        // Equipment slots whose enchantment slot should have one that needs the skill (0: any at all).
        auto slots = [&](Bonus bonus, uint32 needs, std::vector<uint8> const& where, EnchantmentSlot enchantment, uint32 skill)
        {
            uint32 have = 0;
            std::string without;
            for (uint8 slot : where)
                if (uint32 const id = worn[slot][enchantment]; skill ? Of(id, skill) : id != 0)
                    ++have;
                else
                    without += (without.empty() ? "" : "/") + std::to_string(uint32(slot) + 1);
            add(bonus, have, uint32(where.size()), needs, without);
        };
        if (value(Recipes::JEWELCRAFTING))
        {
            uint32 gems = 0;
            for (auto const& item : worn)
                for (uint8 s : { SOCK_ENCHANTMENT_SLOT, SOCK_ENCHANTMENT_SLOT_2, SOCK_ENCHANTMENT_SLOT_3 })
                    gems += Of(item[s], Recipes::JEWELCRAFTING);
            add(GEMS, std::min<uint32>(gems, 3), 3, 350, "");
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
            std::string const sql = Acore::StringFormat("SELECT CAST(1 AS UNSIGNED), CAST(`guid` AS UNSIGNED), CAST(`skill` AS UNSIGNED), CAST(`value` AS UNSIGNED), CAST(`max` AS UNSIGNED), '' FROM `character_skills` WHERE `guid` IN ({0}) AND `skill` IN ({1}) "
                "UNION ALL SELECT CAST(2 AS UNSIGNED), CAST(ci.`guid` AS UNSIGNED), CAST(ci.`slot` AS UNSIGNED), CAST(0 AS UNSIGNED), CAST(0 AS UNSIGNED), ii.`enchantments` FROM `character_inventory` ci JOIN `item_instance` ii ON ii.`guid` = ci.`item` WHERE ci.`guid` IN ({0}) AND ci.`bag` = 0 AND ci.`slot` < {2} "
                "UNION ALL SELECT CAST(3 AS UNSIGNED), CAST(`guid` AS UNSIGNED), CAST(`quest` AS UNSIGNED), CAST(0 AS UNSIGNED), CAST(0 AS UNSIGNED), '' FROM `character_queststatus_daily` WHERE `guid` IN ({0})", guids, skills, uint32(EQUIPMENT_SLOT_END));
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

                std::vector<std::string> rows;
                std::map<uint32, std::string> titles;
                for (std::size_t i = 0; i < characters.size(); ++i)
                {
                    Account::Character const& ch = characters[i];
                    rows.push_back("C," + std::to_string(ch.guid) + "," + Escape(ch.name, 24) + "," + std::to_string(uint32(ch.cls)) + "," + (ch.team == TEAM_HORDE ? "H" : "A") + "," + std::to_string(uint32(ch.level)));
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
                    rows.push_back("Q," + std::to_string(quest) + "," + Escape(title, 80));
                int64 const reset = std::max<int64>(0, (sWorld->GetNextDailyQuestsResetTime() - GameTime::GetGameTime()).count());
                Send(current, "CRFOR:" + req + ":" + std::to_string(rows.size()) + ":" + std::to_string(sWorld->getIntConfig(CONFIG_MAX_PRIMARY_TRADE_SKILL)) + ":" + std::to_string(reset));
                SendRows(current, "CRFOD:" + req, rows);
                Send(current, "CRFOE:" + req);
            }));
        });
    }

    void HandleCrafting(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        if (command == "CRF")
            HandleCraft(player, req, args);
        else if (command == "CRFP")
            HandlePoison(player, req, args);
        else if (command == "CRFO")
            HandleOverview(player, req);
        else
            SendError(player, req, "unknown");
    }

    // -------------------------------------------------------------------------
    // hooks

    class JournalTofuCraftingPlayer : public PlayerScript
    {
    public:
        JournalTofuCraftingPlayer() : PlayerScript("JournalTofuCraftingPlayer", { PLAYERHOOK_ON_LOGIN, PLAYERHOOK_ON_LOGOUT, PLAYERHOOK_ON_LEARN_SPELL, PLAYERHOOK_ON_FORGOT_SPELL, PLAYERHOOK_CAN_LEARN_SPELL, PLAYERHOOK_ON_UPDATE_CRAFTING_SKILL, PLAYERHOOK_ON_BEFORE_CRITERIA_PROGRESS }) { }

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
            if (craft.owner)
            {
                std::lock_guard<std::mutex> guard(sLock);
                sOwed.push_back({ craft.owner, craft.spell, craft.made });
                ++sOwing;
            }
            Answer(player, craft.req, true, craft.ownerName);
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
            for (char const* table : { LEARNED, CREDIT })
                CharacterDatabase.Execute(Acore::StringFormat("DELETE t FROM {} t LEFT JOIN `characters` c ON c.`guid` = t.`guid` WHERE c.`guid` IS NULL", table));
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
}

void AddJournalTofuCrafting()
{
    Journal::RegisterCommand("CRF", HandleCrafting, 1.0f);
    new JournalTofuCraftingPlayer();
    new JournalTofuCraftingSpells();
    new JournalTofuCraftingWorld();
}
