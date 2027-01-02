/*
 * mod-forever-journal, Tofu Worldview fork: the Stable (Collections, C16; claude/cj/collections/stable.md).
 *
 * Three things: unlimited stable room for hunter pets, the collection of pet looks, and what the Pet page asks of the pet that is out (autocast, its talents).
 *
 * THE STABLE SHELF. The core keeps 5 pets of a hunter in character_pet: the one with it (slot 0), a dismissed one (slot 100), and 4 in the stable (1 to 4). It deletes rows with any other slot at the next save, so more pets cannot wait there. They wait in mod_forever_journal_tofu_stable_pet, with their abilities and talents in mod_forever_journal_tofu_stable_spell.
 *
 * How a pet is never lost:
 *   1. A move is one transaction (MoveTransaction). It copies the pet to its new home and deletes the old row only through a join on the copy, so a pet that was not copied is not deleted, and MySQL applies the whole transaction or none of it. At every moment the pet is in exactly one of the two tables.
 *   2. Everything goes through the database's one async worker in the order it was asked for, so the move sees the pet as the core saved it just before. With more than one worker the order is not certain, and moves are off (sMovesOff).
 *   3. Memory follows the database, never the other way round: after the transaction the hunter's PetStable is read again from character_pet, as a login does.
 *   4. From the first check until then the hunter is frozen: its packets that could move, call, tame, or abandon a pet are dropped (CanPacketReceive), so nothing saves a pet in between. Logging out in between is safe: no pet is out, so the core saves none, and the next login reads what the database says.
 *   5. The core gives out pet numbers from MAX(character_pet.id) at startup and does not see the stored ones, so startup moves its counter past them; a number taken all the same gets the pet a new one when it comes out.
 *   6. When character_pet has a column this file does not copy (a core update), moves are off until it does.
 * tools/stable_moves_test.py runs the statements of MoveTransaction on a real database and kills the server at each of them.
 *
 * BETWEEN HUNTERS. A pet on the Stable Shelf can be taken out by any hunter of the account: the move writes the taker as its owner in the new row (storer and taker in MoveTransaction). Not a pet above the taker's level, because the core would lower it for good, and not across the line between challenge characters and free ones (ChallengeModes::canDealWith, the rule of trade and mail). Pets with another hunter or in its stable slots are only shown.
 *
 * LOOKS. A look is a model with its textures (mod_forever_journal_tofu_stable_look, tools/build_stable_data.py). It is collected while a hunter of the account has a pet with it, stored ones included. Listed: the looks of tameable beasts that stand somewhere players can go or that something calls (JournalTofuBeastList.h), any other look the account has, and the looks nobody can get, with the reason and in no total.
 *
 * Messages (Tofu list answers, src/JournalTofu.h):
 *   STB                         -> STBR:<req>:<rows>:<hunter 0/1>:<at a stable master 0/1>:<stable slots bought>:<exotic pets 0/1>:<why pets can't be moved, or ->
 *       P,<number>,<home>,<slot>,<creature to show: DISPLAY_CREATURES (Journal.h) and the display, or a real one>,<look>,<family>,<level>,<exotic 0/1>,<stored, unix time>,<name>     home: A with the hunter, D dismissed, S stable slot, J the Stable Shelf
 *       Q,<owner guid>,<the fields of P>  a pet of another hunter of the account; an addon from before these rows ignores them
 *       T,<number>,<spell>/<spell>...     the pet's talents, by the spell of every rank it has
 *       S,<number>,<happiness>,<experience>,<experience the next level takes>,<health>     how the pet is, of any of them; the core keeps no other figure of a pet that is away
 *       A,<number>,<spell>*<casts it by itself 0/1>/...     what the pet can cast; one with many has several rows
 *       H,<guid>,<team A or H>,<level>,<this character 0/1>,<may swap pets with this character 0/1>,<name>     every hunter of the account, in the order of the character list
 *   STBL                        -> STBLR:<req>:<rows>
 *       L,<look>,<family>,<era>,<exotic 0/1>,<listed 0/1>,<creature to show: DISPLAY_CREATURES (Journal.h) and the display, or a real one>,<name>,<who has it: 0 an ordinary beast, 1 only rares, 2 only elites, 3 only rares and elites>,<why nobody can get it, - when somebody can>
 *       O,<look>,<owner guid>,<team A or H>,<owner name>,<pet name>
 *       Z,<continent>,<zone, or map of an instance>,<name>,<look>/<look>...     where looks can be tamed; continent: E Eastern Kingdoms, K Kalimdor, O Outland, N Northrend, I an instance. A place with many looks has several rows
 *   STBW:<look>                 -> STBWR:<req>:<look>:<rows>: where to tame it
 *       C,<index>,<creature>,<level from>,<level to>,<rank>,<era>,<name>,<place>,<inside an instance 0/1>,<zone, or the Journal's id of the instance>,<spawns there>,<what calls it, - when it stands there>
 *   STBP:<look>:<index>         -> STBPR:<req>:<look>:<rows>: the spots of that creature in that zone, for Exploration's map; nothing inside an instance
 *       <x>_<y>_<x>_<y>...      in tenths of a percent of the zone's map; spots close together are one
 *   STBF                        -> STBFR:<req>:<rows>:<what it eats, CreatureFamily.dbc petFoodMask: a bit for each kind of food>: the food in the bags that the pet with this hunter eats, out or not
 *       <item>,<how many>,<kind of food, item_template.FoodType>,<happiness every 2 seconds; 0: too low for it>
 *   STBS:<pet>                  -> put a pet on the Stable Shelf
 *   STBT:<pet>:<slot>           -> take one out, whichever hunter of the account stored it: slot 0 to go with the hunter, 5 for the first free stable slot
 *   STBX:<stored pet>:<pet>     -> swap a stored pet with one of the other five
 *   STBA:<spell>                -> turn on the autocast of a spell of the pet that is out (also a warlock's demon and the like), for a spell dragged to the page's Active Spells: the client lets no addon do it
 *   STBU                        -> unlearn the talents of the hunter pet that is out, for free
 *       each of these answers <cmd>R:<req>:0:<ok or err>:<message>
 */

#include "Journal.h"
#include "JournalShared.h"
#include "JournalSources.h"
#include "JournalTofu.h"
#include "JournalTofuBeastList.h"
#include "JournalTofuSpawnEras.h"
#include "Bag.h"
#include "CellImpl.h"
#include "Config.h"
#include "Creature.h"
#include "DBCStores.h"
#include "DatabaseEnv.h"
#include "DisableMgr.h"
#include "GridNotifiers.h"
#include "GridNotifiersImpl.h"
#include "Item.h"
#include "Log.h"
#include "Map.h"
#include "MapMgr.h"
#include "ObjectMgr.h"
#include "Opcodes.h"
#include "Pet.h"
#include "PetPackets.h"
#include "Player.h"
#include "QueryResult.h"
#include "ScriptMgr.h"
#include "ScriptedGossip.h"
#include "SpellInfo.h"
#include "SpellMgr.h"
#include "StringFormat.h"
#include "World.h"
#include "WorldPacket.h"
#include "WorldSession.h"
#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdlib>
#include <functional>
#include <map>
#include <memory>
#include <mutex>
#include <set>
#include <string>
#include <tuple>
#include <unordered_map>
#include <unordered_set>
#include <vector>

#if __has_include("ChallengeModes.h")
#include "ChallengeModes.h"
#define TOFU_STABLE_HAS_CHALLENGES 1
#endif

namespace
{
    using namespace Journal;

    constexpr uint32 GM_ISLAND_ZONE = 876;
    constexpr uint32 TO_HUNTER = 0;                          // STBT's slot: with the hunter
    constexpr uint32 TO_FREE_SLOT = MAX_PET_STABLES + 1;     // STBT's slot: the first free stable slot
    constexpr uint32 GOSSIP_SENDER_STABLE = 0x54535442;      // "TSTB", no other script's
    constexpr uint32 GOSSIP_ACTION_OPEN = 1;

    // Why pets cannot be moved on this server, set at startup; empty when they can.
    std::string sMovesOff;

    // ---- looks ---------------------------------------------------------------------------------------

    struct Spot
    {
        uint32 map = 0;
        uint32 zone = 0;
        float x = 0.0f;
        float y = 0.0f;
    };

    // One creature in one place that has a look.
    struct Haunt
    {
        uint32 creature = 0;    // the one that stands there: on Heroic often another than the one the spawn names
        uint32 named = 0;       // the one the spawn names, which has the name
        uint32 zone = 0;    // 0 inside an instance
        uint32 map = 0;
        uint8 era = 0;
        bool heroic = false;    // only on Heroic
        std::vector<Spot> spots;
        char const* how = nullptr; // what calls it there, when it has no spawn
    };

    // Which of the beasts that stand in the world have a look.
    enum Scarce : uint8
    {
        SCARCE_NO       = 0,    // an ordinary one among them
        SCARCE_RARES    = 1,    // only rares and rare elites
        SCARCE_ELITES   = 2,    // only elites, rare elites and bosses among them
        SCARCE_BOTH     = 3,    // no ordinary one, but a rare that is no elite and an elite that is not rare
    };

    struct Look
    {
        uint32 id = 0;
        uint32 family = 0;
        std::string name;
        bool exotic = false;
        uint8 era = 0;          // the most open of its haunts
        uint8 scarce = 0;       // which beasts have it: Scarce
        std::vector<Haunt> haunts;
        char const* gone = nullptr; // why nobody can get it
    };

    std::map<uint32, Look> sLooks;                                          // look -> look
    std::map<std::pair<uint32, uint32>, uint32> sLookOf;                    // family, display -> look
    std::unordered_set<uint32> sTalentSpells;                               // every rank of every pet talent

    Scarce ScarceOf(std::vector<Haunt> const& haunts)
    {
        bool rares = !haunts.empty(), elites = !haunts.empty();
        for (Haunt const& haunt : haunts)
        {
            uint32 const rank = sObjectMgr->GetCreatureTemplate(haunt.creature)->rank;
            if (rank == CREATURE_ELITE_NORMAL)
                return SCARCE_NO;
            if (rank != CREATURE_ELITE_RARE && rank != CREATURE_ELITE_RAREELITE)
                rares = false;
            if (rank == CREATURE_ELITE_RARE)
                elites = false;
        }
        return haunts.empty() ? SCARCE_NO : rares ? SCARCE_RARES : elites ? SCARCE_ELITES : SCARCE_BOTH;
    }

    // The look of a pet; one the table does not know (another module's beast) gets the number the table would give it.
    uint32 LookOf(uint32 family, uint32 display)
    {
        auto itr = sLookOf.find({ family, display });
        return itr != sLookOf.end() ? itr->second : family * 1000000 + display;
    }

    // The creature the page shows for a look: one that is nothing but its lowest display (HandleCreatureRecords in Journal.cpp), because a client shows a creature by its first model alone and a beast can have several. The addon knows the size of the looks in the table only; for another, a creature that has it.
    uint32 ShownFor(uint32 look, uint32 creature)
    {
        return sLooks.count(look) ? DISPLAY_CREATURES + look % 1000000 : creature;
    }

    void LoadLooks()
    {
        sLooks.clear();
        sLookOf.clear();
        sTalentSpells.clear();
        for (uint32 i = 0; i < sTalentStore.GetNumRows(); ++i)
            if (TalentEntry const* talent = sTalentStore.LookupEntry(i))
                if (TalentTabEntry const* tab = sTalentTabStore.LookupEntry(talent->TalentTab))
                    if (tab->petTalentMask)
                        for (uint32 spell : talent->RankID)
                            if (spell)
                                sTalentSpells.insert(spell);

        if (QueryResult result = WorldDatabase.Query("SELECT CAST(Family AS UNSIGNED), CAST(Display AS UNSIGNED), CAST(Look AS UNSIGNED), Name FROM mod_forever_journal_tofu_stable_look"))
        {
            do
            {
                Field* f = result->Fetch();
                uint32 const family = uint32(f[0].Get<uint64>());
                uint32 const id = uint32(f[2].Get<uint64>());
                sLookOf[{ family, uint32(f[1].Get<uint64>()) }] = id;
                Look& look = sLooks[id];
                look.id = id;
                look.family = family;
                look.name = f[3].Get<std::string>();
            } while (result->NextRow());
        }
        if (sLooks.empty())
        {
            LOG_ERROR("module", "mod-forever-journal: mod_forever_journal_tofu_stable_look is empty or missing; the Stable tab lists no looks");
            return;
        }

        // The looks each tameable beast can stand in the world with: the core never picks a model of probability 0 while the beast has another.
        std::unordered_map<uint32, std::set<uint32>> looksOf;
        for (auto const& [entry, creature] : *sObjectMgr->GetCreatureTemplates())
        {
            if (!creature.IsTameable(true))
                continue;
            bool const chosen = std::any_of(creature.Models.begin(), creature.Models.end(), [](CreatureModel const& model) { return model.Probability > 0.0f; });
            for (CreatureModel const& model : creature.Models)
            {
                if (chosen && creature.Models.size() > 1 && model.Probability <= 0.0f)
                    continue;
                auto itr = sLookOf.find({ uint32(creature.family), model.CreatureDisplayID });
                if (itr != sLookOf.end())
                    looksOf[entry].insert(itr->second);
            }
        }

        std::unordered_set<uint32> disabled;
        if (QueryResult result = WorldDatabase.Query("SELECT CAST(entry AS UNSIGNED) FROM disables WHERE sourceType = {}", uint32(DISABLE_TYPE_MAP)))
            do
                disabled.insert(uint32(result->Fetch()[0].Get<uint64>()));
            while (result->NextRow());
        std::unordered_map<uint32, uint32> savedZones; // the Directory saves some
        if (QueryResult result = WorldDatabase.Query("SELECT CAST(guid AS UNSIGNED), CAST(zoneId AS UNSIGNED) FROM creature WHERE zoneId <> 0"))
            do
                savedZones[uint32(result->Fetch()[0].Get<uint64>())] = uint32(result->Fetch()[1].Get<uint64>());
            while (result->NextRow());

        uint32 read = 0;
        for (auto const& [spawnId, data] : sObjectMgr->GetAllCreatureData())
        {
            if (!data.spawnMask || disabled.count(data.mapid))
                continue;
            for (uint32 entry : { data.id, data.id2, data.id3 })
            {
                CreatureTemplate const* named = entry ? sObjectMgr->GetCreatureTemplate(entry) : nullptr;
                if (!named)
                    continue;
                static std::set<uint32> const none;
                auto const looksFor = [&](uint32 creature) -> std::set<uint32> const& { auto itr = looksOf.find(creature); return itr != looksOf.end() ? itr->second : none; };
                uint32 const heroic = named->DifficultyEntry[0] ? named->DifficultyEntry[0] : entry;
                if (looksFor(entry).empty() && looksFor(heroic).empty())
                    continue;
                MapEntry const* map = sMapStore.LookupEntry(data.mapid);
                bool const open = Shared::IsOpenMap(data.mapid);
                if (!map || (!open && !map->IsDungeon()))
                    continue;
                Spot spot;
                spot.map = data.mapid;
                spot.x = data.posX;
                spot.y = data.posY;
                if (open)
                {
                    auto saved = savedZones.find(uint32(spawnId));
                    if (saved != savedZones.end())
                        spot.zone = saved->second;
                    else
                    {
                        spot.zone = sMapMgr->GetZoneId(PHASEMASK_NORMAL, data.mapid, data.posX, data.posY, data.posZ);
                        if (++read % 50 == 0)
                            ++World::m_worldLoopCounter; // startup is not a freeze
                    }
                    if (spot.zone == GM_ISLAND_ZONE)
                        continue;
                }
                // The zone's or the map's stage, or a later one when the spawn's script or phase hides it until then. One that leaves again stays listed at the stage it comes at.
                uint8 era = open ? Era::Zone(spot.map, spot.zone) : Era::Map(spot.map);
                for (auto const& [from, until] : { Quests::SpawnEras(data.ScriptId ? data.ScriptId : named->ScriptID), Quests::PhaseEras(data.phaseMask, spot.zone), Shared::ErasOfPhases(data.phaseMask) })
                    era = std::max(era, from);
                auto const add = [&](uint32 creature, uint32 id, bool onHeroic)
                {
                    Look& look = sLooks[id];
                    if (look.haunts.empty() || era < look.era)
                        look.era = era;
                    if ((sObjectMgr->GetCreatureTemplate(creature)->type_flags & CREATURE_TYPE_FLAG_TAMEABLE_EXOTIC) != 0)
                        look.exotic = true;
                    auto haunt = std::find_if(look.haunts.begin(), look.haunts.end(), [&](Haunt const& h) { return h.creature == creature && h.map == spot.map && h.zone == spot.zone && h.heroic == onHeroic && h.era == era; });
                    if (haunt == look.haunts.end())
                    {
                        look.haunts.push_back({ creature, entry, spot.zone, spot.map, era, onHeroic, {}, nullptr });
                        haunt = look.haunts.end() - 1;
                    }
                    haunt->spots.push_back(spot);
                };
                bool const party = !open && !map->IsRaid();
                bool const normal = !party || (data.spawnMask & (1 << DUNGEON_DIFFICULTY_NORMAL)) != 0;
                if (normal)
                    for (uint32 id : looksFor(entry))
                        add(entry, id, false);
                // What Heroic adds: a look the beast never has on Normal.
                if (party && (data.spawnMask & (1 << DUNGEON_DIFFICULTY_HEROIC)) != 0)
                    for (uint32 id : looksFor(heroic))
                        if (!normal || !looksFor(entry).count(id))
                            add(heroic, id, true);
            }
        }

        // The beasts that something calls: a source like any other (Chris, 2026-12-31).
        for (BeastList::Called const& c : BeastList::CALLED)
        {
            auto itr = looksOf.find(c.creature);
            if (itr == looksOf.end())
            {
                LOG_ERROR("module", "mod-forever-journal: Stable: creature {} of JournalTofuBeastList.h is no tameable beast", c.creature);
                continue;
            }
            Spot spot;
            spot.map = c.map;
            spot.x = c.x;
            spot.y = c.y;
            spot.zone = Shared::ZoneAt(c.map, c.x, c.y, c.z);
            uint8 const era = spot.zone ? Era::Zone(spot.map, spot.zone) : Era::Map(spot.map);
            for (uint32 id : itr->second)
            {
                Look& look = sLooks[id];
                if (look.haunts.empty() || era < look.era)
                    look.era = era;
                if ((sObjectMgr->GetCreatureTemplate(c.creature)->type_flags & CREATURE_TYPE_FLAG_TAMEABLE_EXOTIC) != 0)
                    look.exotic = true;
                auto haunt = std::find_if(look.haunts.begin(), look.haunts.end(), [&](Haunt const& h) { return h.how && h.creature == c.creature && h.map == spot.map && h.zone == spot.zone; });
                if (haunt == look.haunts.end())
                {
                    look.haunts.push_back({ c.creature, c.creature, spot.zone, spot.map, era, false, {}, c.how });
                    haunt = look.haunts.end() - 1;
                }
                haunt->spots.push_back(spot);
            }
        }
        std::size_t gone = 0;
        for (BeastList::Gone const& g : BeastList::GONE)
        {
            auto itr = sLooks.find(g.look);
            if (itr == sLooks.end())
                LOG_ERROR("module", "mod-forever-journal: Stable: look {} of JournalTofuBeastList.h is not in mod_forever_journal_tofu_stable_look", g.look);
            else if (itr->second.haunts.empty())
            {
                itr->second.gone = g.why;
                ++gone;
            }
        }

        // Looks nothing in the world has, in case the account owns one.
        for (auto const& [entry, ids] : looksOf)
            if ((sObjectMgr->GetCreatureTemplate(entry)->type_flags & CREATURE_TYPE_FLAG_TAMEABLE_EXOTIC) != 0)
                for (uint32 id : ids)
                    if (sLooks[id].haunts.empty())
                        sLooks[id].exotic = true;

        uint32 listed = 0;
        for (auto& [id, look] : sLooks)
        {
            if (!look.haunts.empty())
                ++listed;
            look.scarce = ScarceOf(look.haunts);
            std::sort(look.haunts.begin(), look.haunts.end(), [](Haunt const& a, Haunt const& b)
            {
                CreatureTemplate const* ca = sObjectMgr->GetCreatureTemplate(a.creature);
                CreatureTemplate const* cb = sObjectMgr->GetCreatureTemplate(b.creature);
                return std::tie(a.era, ca->minlevel, a.creature, a.map, a.zone) < std::tie(b.era, cb->minlevel, b.creature, b.map, b.zone);
            });
        }
        LOG_INFO("server.loading", ">> mod-forever-journal: {} hunter pet looks to tame, {} nobody can get, {} known", listed, gone, sLooks.size());
    }

    // ---- who may move pets, and where ----------------------------------------------------------------

    class StableMasterCheck
    {
    public:
        explicit StableMasterCheck(Player* player) : _player(player) { }
        bool operator()(Creature* creature)
        {
            return creature->HasNpcFlag(UNIT_NPC_FLAG_STABLEMASTER) && _player->GetNPCIfCanInteractWith(creature->GetGUID(), UNIT_NPC_FLAG_STABLEMASTER);
        }

    private:
        Player* _player;
    };

    // The stock rule (WorldSession::CheckStableMaster): a stable master within reach, or Call Stabled Pet, or a game master.
    bool AtStableMaster(Player* player)
    {
        if (player->HasOpenStableAura() || player->IsGameMaster())
            return true;
        Creature* found = nullptr;
        StableMasterCheck check(player);
        Acore::CreatureSearcher<StableMasterCheck> searcher(player, found, check);
        Cell::VisitObjects(player, searcher, INTERACTION_DISTANCE * 3.0f); // the check itself measures the reach
        return found != nullptr;
    }

    // Empty when the character may move pets here and now.
    std::string WhyNot(Player* player)
    {
        if (player->getClass() != CLASS_HUNTER)
            return "Only hunters have pets to stable.";
        if (Shared::PlayedByBot(player))
            return "Bots can't use the Stable Shelf.";
        if (!sMovesOff.empty())
            return sMovesOff;
        if (!player->IsInWorld() || player->IsBeingTeleported())
            return "Try again in a moment.";
        if (!player->IsAlive())
            return "You can't do that while dead.";
        if (player->IsInCombat())
            return "You can't do that in combat.";
        if (player->InBattleground())
            return "You can't do that in a battleground or arena.";
        if (player->IsMounted() || player->IsInFlight() || player->GetVehicle() || player->GetTemporaryUnsummonedPetNumber())
            return "Dismount first.";
        if (!AtStableMaster(player))
            return "Visit a stable master to move pets.";
        return "";
    }

    // Whether a challenge lets this character have a pet that another one stored: challenge characters among themselves, free ones among themselves.
    bool MaySwapWith(Player* player, uint32 storer)
    {
#ifdef TOFU_STABLE_HAS_CHALLENGES
        return sChallengeModes->canDealWith(player, ObjectGuid::Create<HighGuid::Player>(storer));
#else
        (void)player;
        (void)storer;
        return true;
#endif
    }

    // ---- the freeze ----------------------------------------------------------------------------------

    std::mutex sFrozenLock;
    std::unordered_set<uint32> sFrozen;     // characters with a move under way
    std::atomic<uint32> sFrozenCount{ 0 };  // so that every other packet costs one read

    bool Freeze(uint32 guid)
    {
        std::lock_guard<std::mutex> guard(sFrozenLock);
        bool const added = sFrozen.insert(guid).second;
        sFrozenCount = uint32(sFrozen.size());
        return added;
    }

    void Thaw(uint32 guid)
    {
        std::lock_guard<std::mutex> guard(sFrozenLock);
        sFrozen.erase(guid);
        sFrozenCount = uint32(sFrozen.size());
    }

    bool IsFrozen(uint32 guid)
    {
        if (!sFrozenCount)
            return false;
        std::lock_guard<std::mutex> guard(sFrozenLock);
        return sFrozen.count(guid) > 0;
    }

    // ---- the move ------------------------------------------------------------------------------------

    // character_pet's columns less owner and slot, the same names in both tables; id first.
#define STABLE_COLUMNS "`entry`, `modelid`, `CreatedBySpell`, `PetType`, `level`, `exp`, `Reactstate`, `name`, `renamed`, `curhealth`, `curmana`, `curhappiness`, `savetime`, `abdata`"
    constexpr uint32 CHARACTER_PET_COLUMNS = 17;    // the 14 above, id, owner, and slot
    constexpr uint32 PET_SPELL_COLUMNS = 3;

    // in: a pet that leaves character_pet for the Stable Shelf (0 for none). out: one that leaves the Stable Shelf, where storer put it, for character_pet as owner's, with number, in slot (0 for none). The statements are read by tools/stable_moves_test.py: keep each on one line.
    CharacterDatabaseTransaction MoveTransaction(uint32 owner, uint32 in, uint32 out, uint32 storer, uint32 number, uint32 slot)
    {
        CharacterDatabaseTransaction trans = CharacterDatabase.BeginTransaction();
        if (in)
        {
            // [in]
            trans->Append(Acore::StringFormat("INSERT INTO `mod_forever_journal_tofu_stable_pet` (`id`, `owner`, `stored`, " STABLE_COLUMNS ") SELECT `id`, `owner`, UNIX_TIMESTAMP(), " STABLE_COLUMNS " FROM `character_pet` WHERE `id` = {} AND `owner` = {} AND `PetType` = 1", in, owner));
            trans->Append(Acore::StringFormat("DELETE k FROM `mod_forever_journal_tofu_stable_spell` k JOIN `character_pet` c ON c.`id` = k.`pet` WHERE k.`pet` = {} AND c.`owner` = {}", in, owner));
            trans->Append(Acore::StringFormat("INSERT INTO `mod_forever_journal_tofu_stable_spell` (`pet`, `spell`, `active`) SELECT p.`guid`, p.`spell`, p.`active` FROM `pet_spell` p JOIN `mod_forever_journal_tofu_stable_pet` s ON s.`id` = p.`guid` WHERE p.`guid` = {} AND s.`owner` = {}", in, owner));
            trans->Append(Acore::StringFormat("DELETE c FROM `character_pet` c JOIN `mod_forever_journal_tofu_stable_pet` s ON s.`id` = c.`id` AND s.`owner` = c.`owner` WHERE c.`id` = {} AND c.`owner` = {}", in, owner));
            trans->Append(Acore::StringFormat("DELETE p FROM `pet_spell` p JOIN `mod_forever_journal_tofu_stable_pet` s ON s.`id` = p.`guid` WHERE p.`guid` = {} AND s.`owner` = {}", in, owner));
            trans->Append(Acore::StringFormat("DELETE a FROM `pet_aura` a JOIN `mod_forever_journal_tofu_stable_pet` s ON s.`id` = a.`guid` WHERE a.`guid` = {} AND s.`owner` = {}", in, owner));
            trans->Append(Acore::StringFormat("DELETE d FROM `pet_spell_cooldown` d JOIN `mod_forever_journal_tofu_stable_pet` s ON s.`id` = d.`guid` WHERE d.`guid` = {} AND s.`owner` = {}", in, owner));
            // [/in]
        }
        if (out)
        {
            // Slots 0 and above 4 are one place to the core: it deletes the others there when it saves one.
            std::string const taken = slot > MAX_PET_STABLES ? std::string("(x.`slot` = 0 OR x.`slot` > 4)") : Acore::StringFormat("x.`slot` = {}", slot);
            // [out]
            trans->Append(Acore::StringFormat("INSERT INTO `character_pet` (`id`, `owner`, `slot`, " STABLE_COLUMNS ") SELECT {}, {}, {}, " STABLE_COLUMNS " FROM `mod_forever_journal_tofu_stable_pet` WHERE `id` = {} AND `owner` = {} AND NOT EXISTS (SELECT 1 FROM `character_pet` x WHERE x.`owner` = {} AND x.`PetType` = 1 AND {})", number, owner, slot, out, storer, owner, taken));
            trans->Append(Acore::StringFormat("DELETE p FROM `pet_spell` p JOIN `character_pet` c ON c.`id` = p.`guid` WHERE p.`guid` = {} AND c.`owner` = {}", number, owner));
            trans->Append(Acore::StringFormat("INSERT INTO `pet_spell` (`guid`, `spell`, `active`) SELECT c.`id`, k.`spell`, k.`active` FROM `mod_forever_journal_tofu_stable_spell` k JOIN `character_pet` c ON c.`id` = {} AND c.`owner` = {} WHERE k.`pet` = {}", number, owner, out));
            trans->Append(Acore::StringFormat("DELETE s FROM `mod_forever_journal_tofu_stable_pet` s JOIN `character_pet` c ON c.`id` = {} AND c.`owner` = {} AND c.`entry` = s.`entry` WHERE s.`id` = {} AND s.`owner` = {}", number, owner, out, storer));
            trans->Append(Acore::StringFormat("DELETE k FROM `mod_forever_journal_tofu_stable_spell` k LEFT JOIN `mod_forever_journal_tofu_stable_pet` s ON s.`id` = k.`pet` WHERE k.`pet` = {} AND s.`id` IS NULL", out));
            // [/out]
        }
        return trans;
    }

    // What a request asks for, once checked against memory.
    struct Move
    {
        std::string command;
        std::string req;
        uint32 in = 0;          // pet number that goes on the Stable Shelf
        uint32 out = 0;         // pet number that comes out
        uint32 storer = 0;      // the hunter that stored it: this one, or another of the account
        uint32 number = 0;      // the number it comes out as
        uint32 slot = 0;        // character_pet.slot it comes out to: 1 to 4, or 100
        std::string inName;
        std::string outName;
        std::string storerName;
    };

    void Reply(Player* player, std::string const& command, std::string const& req, bool ok, std::string const& message)
    {
        Send(player, command + "R:" + req + ":0:" + (ok ? "ok" : "err") + ":" + Escape(message, 160));
        Send(player, command + "E:" + req);
    }

    // The character that asked, while it is still the one on the session.
    using Current = std::function<Player*()>;

    Current CurrentOf(Player* player)
    {
        return [session = player->GetSession(), guid = player->GetGUID()]() -> Player*
        {
            Player* now = session->GetPlayer();
            return now && now->GetGUID() == guid ? now : nullptr;
        };
    }

    // One of the hunter's five pets, by number, with its slot as character_pet has it; nullptr when it has no such pet.
    PetStable::PetInfo const* FindPet(PetStable const& stable, uint32 number, uint32& slot)
    {
        if (stable.CurrentPet && stable.CurrentPet->PetNumber == number)
        {
            slot = PET_SAVE_AS_CURRENT;
            return &*stable.CurrentPet;
        }
        for (std::size_t i = 0; i < stable.StabledPets.size(); ++i)
            if (stable.StabledPets[i] && stable.StabledPets[i]->PetNumber == number)
            {
                slot = PET_SAVE_FIRST_STABLE_SLOT + i;
                return &*stable.StabledPets[i];
            }
        for (PetStable::PetInfo const& pet : stable.UnslottedPets)
            if (pet.PetNumber == number)
            {
                slot = PET_SAVE_NOT_IN_SLOT;
                return &pet;
            }
        return nullptr;
    }

    // The five pets as the database has them, the way Player::_LoadPetStable reads them at login. A pet that is out in the world stays as memory has it: its row still has the slot it was called from until its next save.
    void ReadStable(PetStable& stable, Pet* outside, PreparedQueryResult result)
    {
        Optional<PetStable::PetInfo> current;
        if (outside && stable.CurrentPet)
            current = std::move(stable.CurrentPet);
        uint32 const keep = current ? current->PetNumber : 0;
        stable.CurrentPet = std::move(current);
        stable.UnslottedPets.clear();
        for (Optional<PetStable::PetInfo>& pet : stable.StabledPets)
            pet.reset();
        if (!result)
            return;
        do
        {
            // SELECT id, entry, modelid, level, exp, Reactstate, slot, name, renamed, curhealth, curmana, curhappiness, abdata, savetime, CreatedBySpell, PetType FROM character_pet WHERE owner = ?
            Field* f = result->Fetch();
            PetStable::PetInfo pet;
            pet.PetNumber = f[0].Get<uint32>();
            if (pet.PetNumber == keep)
                continue;
            pet.CreatureId = f[1].Get<uint32>();
            pet.DisplayId = f[2].Get<uint32>();
            pet.Level = f[3].Get<uint16>();
            pet.Experience = f[4].Get<uint32>();
            pet.ReactState = ReactStates(f[5].Get<uint8>());
            uint8 const slot = f[6].Get<uint8>();
            pet.Name = f[7].Get<std::string>();
            pet.WasRenamed = f[8].Get<bool>();
            pet.Health = f[9].Get<uint32>();
            pet.Mana = f[10].Get<uint32>();
            pet.Happiness = f[11].Get<uint32>();
            pet.ActionBar = f[12].Get<std::string>();
            pet.LastSaveTime = f[13].Get<uint32>();
            pet.CreatedBySpellId = f[14].Get<uint32>();
            pet.Type = PetType(f[15].Get<uint8>());
            if (slot == PET_SAVE_AS_CURRENT && !stable.CurrentPet)
                stable.CurrentPet = std::move(pet);
            else if (slot >= PET_SAVE_FIRST_STABLE_SLOT && slot <= PET_SAVE_LAST_STABLE_SLOT)
                stable.StabledPets[slot - 1] = std::move(pet);
            else if (slot == PET_SAVE_NOT_IN_SLOT)
                stable.UnslottedPets.push_back(std::move(pet));
        } while (result->NextRow());
    }

    // Calls a dismissed pet, as the stock stable does. When it cannot come it stays dismissed, and Call Pet brings it.
    bool Summon(Player* player, uint32 number)
    {
        if (player->GetPet() || player->IsMounted() || !player->IsAlive())
            return false;
        Pet* pet = new Pet(player, HUNTER_PET);
        if (!pet->LoadPetFromDB(player, 0, number, false))
        {
            delete pet;
            return false;
        }
        CharacterDatabasePreparedStatement* stmt = CharacterDatabase.GetPreparedStatement(CHAR_UPD_CHAR_PET_SLOT_BY_ID);
        stmt->SetData(0, uint8(PET_SAVE_AS_CURRENT));
        stmt->SetData(1, player->GetGUID().GetCounter());
        stmt->SetData(2, number);
        CharacterDatabase.Execute(stmt);
        return true;
    }

    // The last step: memory read again from the database, then the answer.
    void Settle(Player* player, Move const& move, bool wasOut, PreparedQueryResult result)
    {
        uint32 const guid = player->GetGUID().GetCounter();
        PetStable& stable = player->GetOrInitPetStable();
        ReadStable(stable, player->GetPet(), std::move(result));
        Thaw(guid);

        uint32 slot = 0;
        bool const gone = !move.in || !FindPet(stable, move.in, slot);
        bool const came = !move.out || FindPet(stable, move.number, slot);
        if (!gone || !came)
        {
            LOG_ERROR("module", "mod-forever-journal: Stable Shelf: {} (guid {}): the move of pet {} in and pet {} out was not made in full; no pet was changed that is not in its new place", player->GetName(), guid, move.in, move.out);
            if (move.in && wasOut && !gone)
                Summon(player, move.in);
            Reply(player, move.command, move.req, false, "That didn't work. No pet is lost: the list shows where each one is.");
            return;
        }
        if (move.in)
            LOG_INFO("module", "mod-forever-journal: Stable Shelf: {} (guid {}) put in {} (pet {})", player->GetName(), guid, move.inName, move.in);
        if (move.out)
            LOG_INFO("module", "mod-forever-journal: Stable Shelf: {} (guid {}) took out {} (pet {}, now {}), stored by {} (guid {})", player->GetName(), guid, move.outName, move.out, move.number, move.storerName, move.storer);
        std::string message;
        if (move.out && move.slot == PET_SAVE_NOT_IN_SLOT && !Summon(player, move.number))
            message = move.outName + " is yours again. Use Call Pet to bring it out.";
        Reply(player, move.command, move.req, true, message);
    }

    // The checks are done and the pet to take out is known: the active pet is put away, and the transaction goes.
    void Run(Player* player, Move const& move)
    {
        uint32 const guid = player->GetGUID().GetCounter();
        WorldSession* session = player->GetSession();
        Current const current = CurrentOf(player);
        bool wasOut = false;
        Freeze(guid); // it is, unless it logged out and in again since
        if (Pet* pet = player->GetPet(); pet && move.in && pet->GetCharmInfo()->GetPetNumber() == move.in)
        {
            // The core saves the pet, abilities included, and marks it dismissed.
            player->RemovePet(pet, PET_SAVE_NOT_IN_SLOT);
            wasOut = true;
        }
        session->AddTransactionCallback(CharacterDatabase.AsyncCommitTransaction(MoveTransaction(guid, move.in, move.out, move.storer, move.number, move.slot))).AfterComplete([session, current, move, wasOut](bool)
        {
            // Whatever became of it, what the database says now is what the hunter has.
            if (!current())
                return;
            CharacterDatabasePreparedStatement* stmt = CharacterDatabase.GetPreparedStatement(CHAR_SEL_CHAR_PETS);
            stmt->SetData(0, current()->GetGUID().GetCounter());
            session->GetQueryProcessor().AddCallback(CharacterDatabase.AsyncQuery(stmt).WithPreparedCallback([current, move, wasOut](PreparedQueryResult result)
            {
                if (Player* player = current())
                    Settle(player, move, wasOut, std::move(result));
            }));
        });
    }

    // A pet of the five that is to go in: empty when it can, else why not.
    std::string CheckIn(Player* player, uint32 number, uint32& slot, std::string& name)
    {
        PetStable const* stable = player->GetPetStable();
        PetStable::PetInfo const* info = stable ? FindPet(*stable, number, slot) : nullptr;
        if (!info || info->Type != HUNTER_PET)
            return "You don't have that pet with you or in your stable.";
        name = info->Name;
        bool const outside = slot == PET_SAVE_AS_CURRENT || slot == PET_SAVE_NOT_IN_SLOT;
        Pet* pet = player->GetPet();
        if (outside && pet && (pet->getPetType() != HUNTER_PET || pet->GetCharmInfo()->GetPetNumber() != number))
            return "Dismiss the pet you have out first.";
        if (outside && pet && pet->isBeingLoaded())
            return "Your pet is still arriving. Try again.";
        if (outside && (pet ? !pet->IsAlive() : !info->Health))
            return "Revive your pet first.";
        return "";
    }

    // Memory's own check that at most one pet is with the hunter or dismissed: the core keeps only one of them.
    bool OneOutside(Player* player)
    {
        PetStable const* stable = player->GetPetStable();
        return !stable || (stable->CurrentPet ? 1 : 0) + stable->UnslottedPets.size() <= 1;
    }

    void HandleMove(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        Move move;
        move.command = std::string(command);
        move.req = req;
        uint32 first = 0, second = 0;
        bool const swap = command == "STBX";
        bool const in = command == "STBS";
        if (args.size() < (in ? 3u : 4u) || !ParseUInt(args[2], first) || !first || (!in && !ParseUInt(args[3], second)))
        {
            SendError(player, req, "bad");
            return;
        }
        std::string why = WhyNot(player);
        if (why.empty() && !OneOutside(player))
            why = "You have two pets outside the stable. Put one in your Active Stable at the stable master first.";
        uint32 from = 0;
        if (why.empty() && (in || swap))
        {
            move.in = in ? first : second;
            why = CheckIn(player, move.in, from, move.inName);
        }
        if (why.empty() && !in)
        {
            move.out = first;
            PetStable const& stable = player->GetOrInitPetStable();
            if (swap)
                move.slot = from == PET_SAVE_AS_CURRENT ? uint32(PET_SAVE_NOT_IN_SLOT) : from;
            else if (second == TO_HUNTER)
            {
                move.slot = PET_SAVE_NOT_IN_SLOT;
                if (stable.CurrentPet || !stable.UnslottedPets.empty() || player->GetPet())
                    why = "You already have a pet. Swap them instead.";
            }
            else if (second == TO_FREE_SLOT)
            {
                for (uint32 i = 0; i < stable.MaxStabledPets && !move.slot; ++i)
                    if (!stable.StabledPets[i])
                        move.slot = PET_SAVE_FIRST_STABLE_SLOT + i;
                if (!move.slot)
                    why = "Your Active Stable is full. Swap with a pet in it, or buy a slot from the stable master.";
            }
            else
                why = "There is no such slot.";
        }
        if (!why.empty())
        {
            Reply(player, move.command, req, false, why);
            return;
        }

        uint32 const guid = player->GetGUID().GetCounter();
        if (!Freeze(guid))
        {
            Reply(player, move.command, req, false, "Your last move isn't done yet.");
            return;
        }
        if (!move.out)
        {
            Run(player, move);
            return;
        }

        // The stored pet, by whichever hunter of the account, and whether its number is still free in character_pet.
        Current const current = CurrentOf(player);
        player->GetSession()->GetQueryProcessor().AddCallback(CharacterDatabase.AsyncQuery(Acore::StringFormat("SELECT CAST(s.`entry` AS UNSIGNED), s.`name`, CAST((SELECT COUNT(*) FROM `character_pet` c WHERE c.`id` = s.`id`) AS UNSIGNED), CAST(s.`owner` AS UNSIGNED), o.`name`, CAST(s.`level` AS UNSIGNED) FROM `mod_forever_journal_tofu_stable_pet` s JOIN `characters` o ON o.`guid` = s.`owner` WHERE s.`id` = {} AND o.`account` = {} AND o.`deleteInfos_Name` IS NULL", move.out, player->GetSession()->GetAccountId())).WithCallback([current, move, guid](QueryResult result) mutable
        {
            Player* player = current();
            if (!player)
                return;
            std::string why = WhyNot(player); // it may have changed since
            uint32 from = 0;
            if (why.empty() && move.in)
                why = CheckIn(player, move.in, from, move.inName);
            if (why.empty() && !result)
                why = "That pet isn't on your Stable Shelf.";
            if (why.empty())
            {
                Field* f = result->Fetch();
                CreatureTemplate const* creature = sObjectMgr->GetCreatureTemplate(uint32(f[0].Get<uint64>()));
                move.outName = f[1].Get<std::string>();
                move.storer = uint32(f[3].Get<uint64>());
                move.storerName = f[4].Get<std::string>();
                uint32 const level = uint32(f[5].Get<uint64>());
                if (move.storer != guid && level > player->GetLevel())
                    why = Acore::StringFormat("{} is level {}. You have to be at least that level to take another hunter's pet.", move.outName, level);
                else if (move.storer != guid && !MaySwapWith(player, move.storer))
                    why = "Challenge characters can only swap pets with other challenge characters.";
                else if (!creature)
                    why = "That creature no longer exists on this server. The pet stays on the Stable Shelf.";
                else if (move.slot == PET_SAVE_NOT_IN_SLOT && !creature->IsTameable(player->CanTameExoticPets()))
                    why = creature->IsTameable(true) ? "You need the Beast Mastery talent for exotic pets." : "That pet can't be called on this server. It stays on the Stable Shelf.";
                move.number = f[2].Get<uint64>() ? sObjectMgr->GeneratePetNumber() : move.out;
            }
            if (!why.empty())
            {
                Thaw(guid);
                Reply(player, move.command, move.req, false, why);
                return;
            }
            Run(player, move);
        }));
    }

    // ---- the pet that is out --------------------------------------------------------------------------

    // Turns on the autocast of a spell of the pet, never off.
    void HandleAutocast(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 id = 0;
        if (args.size() < 3 || !ParseUInt(args[2], id))
        {
            SendError(player, req, "bad");
            return;
        }
        Pet* pet = player->GetPet();
        SpellInfo const* spell = sSpellMgr->GetSpellInfo(id);
        std::string why;
        if (!pet || pet->isBeingLoaded())
            why = "Your pet isn't out.";
        else if (!spell || !pet->HasSpell(id))
            why = "Your pet doesn't know that spell.";
        else if (!spell->IsAutocastable())
            why = "That spell can't be cast automatically.";
        if (why.empty())
        {
            // The game's own way, as for a right-click on the pet bar: the spell, the bar, and what the core keeps of a demon's autocast.
            WorldPackets::Pet::PetSpellAutocast packet{WorldPacket(CMSG_PET_SPELL_AUTOCAST)};
            packet.PetGUID = pet->GetGUID();
            packet.SpellID = id;
            packet.AutocastEnabled = true;
            player->GetSession()->HandlePetSpellAutocastOpcode(packet);
            player->PetSpellInitialize(); // the client changed nothing itself, so it is told
        }
        Reply(player, "STBA", req, why.empty(), why);
    }

    void HandleUnlearn(Player* player, std::string const& req)
    {
        Pet* pet = player->GetPet();
        std::string why;
        if (IsFrozen(player->GetGUID().GetCounter()))
            why = "Your last move isn't done yet.";
        else if (!pet || pet->getPetType() != HUNTER_PET || pet->isBeingLoaded())
            why = "Call your pet first.";
        else if (!pet->IsAlive())
            why = "Revive your pet first.";
        else if (player->IsInCombat() || pet->IsInCombat())
            why = "You can't do that in combat.";
        else if (!pet->m_usedTalentCount)
            why = "Your pet has no talents to unlearn.";
        else
        {
            player->ResetPetTalents(); // it also sends the client the talents, the spells, and the pet bar
            if (pet->m_usedTalentCount)
                why = "Your pet's talents can't be unlearned right now.";
        }
        Reply(player, "STBU", req, why.empty(), why);
    }

    // ---- My Stable -----------------------------------------------------------------------------------

    // A pet as the P and Q rows have it.
    std::string PetFields(char home, uint32 slot, uint32 number, uint32 entry, uint32 display, uint32 level, uint32 stored, std::string const& name)
    {
        CreatureTemplate const* creature = sObjectMgr->GetCreatureTemplate(entry);
        uint32 const family = creature ? creature->family : 0;
        bool const exotic = creature && (creature->type_flags & CREATURE_TYPE_FLAG_TAMEABLE_EXOTIC) != 0;
        uint32 const lookId = LookOf(family, display);
        return Acore::StringFormat("{},{},{},{},{},{},{},{},{},{}", number, home, slot, ShownFor(lookId, entry), lookId, family, level, exotic ? 1 : 0, stored, Escape(name, 40));
    }

    // A hunter of the account and its pets.
    struct Hunter
    {
        uint32 guid = 0;
        std::string name;
        char team = 'H';
        uint32 level = 0;
        bool stores = false;    // has a pet on the Stable Shelf
    };

    constexpr std::size_t ABILITIES_IN_A_ROW = 20;

    // How a pet is: S,<number>,<happiness>,<experience>,<experience the next level takes>,<health>. The core keeps no other figure of a pet that is away.
    std::string StateRow(uint32 number, uint32 level, uint32 happiness, uint32 experience, uint32 health)
    {
        return Acore::StringFormat("S,{},{},{},{},{}", number, happiness, experience, uint32(sObjectMgr->GetXPForLevel(uint8(level)) * sWorld->getRate(RATE_XP_PET_NEXT_LEVEL)), health);
    }

    void HandleList(Player* player, std::string const& req)
    {
        uint32 const account = player->GetSession()->GetAccountId();
        // Numbers are cast to one type, or the union makes them decimals. Kind 0: a hunter of the account. Kind 1: one of its five pets. Kind 2: a pet it stored. Kind 3: a spell of any of those. The two names are in columns of their own, because their collations differ.
        std::string const hunters = Acore::StringFormat("(SELECT `guid` FROM `characters` WHERE `account` = {} AND `class` = {} AND `deleteInfos_Name` IS NULL)", account, uint32(CLASS_HUNTER));
        std::string const sql = "SELECT CAST(0 AS UNSIGNED) AS `kind`, CAST(COALESCE(`order`, `guid`) AS SIGNED) AS `rank`, CAST(`guid` AS UNSIGNED) AS `id`, CAST(`race` AS UNSIGNED) AS `a`, CAST(`level` AS UNSIGNED) AS `b`, CAST(0 AS UNSIGNED) AS `c`, CAST(0 AS UNSIGNED) AS `d`, CAST(0 AS UNSIGNED) AS `e`, `name` AS `hunter`, '' AS `pet`, CAST(0 AS UNSIGNED) AS `f`, CAST(0 AS UNSIGNED) AS `g`, CAST(0 AS UNSIGNED) AS `h` FROM `characters` WHERE `guid` IN " + hunters +
            " UNION ALL SELECT CAST(1 AS UNSIGNED), 0, CAST(`id` AS UNSIGNED), CAST(`entry` AS UNSIGNED), CAST(`modelid` AS UNSIGNED), CAST(`level` AS UNSIGNED), CAST(`slot` AS UNSIGNED), CAST(`owner` AS UNSIGNED), '', `name`, CAST(`curhappiness` AS UNSIGNED), CAST(`exp` AS UNSIGNED), CAST(`curhealth` AS UNSIGNED) FROM `character_pet` WHERE `PetType` = 1 AND `owner` IN " + hunters +
            " UNION ALL SELECT CAST(2 AS UNSIGNED), 0, CAST(`id` AS UNSIGNED), CAST(`entry` AS UNSIGNED), CAST(`modelid` AS UNSIGNED), CAST(`level` AS UNSIGNED), CAST(`stored` AS UNSIGNED), CAST(`owner` AS UNSIGNED), '', `name`, CAST(`curhappiness` AS UNSIGNED), CAST(`exp` AS UNSIGNED), CAST(`curhealth` AS UNSIGNED) FROM `mod_forever_journal_tofu_stable_pet` WHERE `owner` IN " + hunters +
            " UNION ALL SELECT CAST(3 AS UNSIGNED), 0, CAST(k.`pet` AS UNSIGNED), CAST(k.`spell` AS UNSIGNED), CAST(k.`active` AS UNSIGNED), CAST(0 AS UNSIGNED), CAST(0 AS UNSIGNED), CAST(0 AS UNSIGNED), '', '', CAST(0 AS UNSIGNED), CAST(0 AS UNSIGNED), CAST(0 AS UNSIGNED) FROM `mod_forever_journal_tofu_stable_spell` k JOIN `mod_forever_journal_tofu_stable_pet` s ON s.`id` = k.`pet` WHERE s.`owner` IN " + hunters +
            " UNION ALL SELECT CAST(3 AS UNSIGNED), 0, CAST(p.`guid` AS UNSIGNED), CAST(p.`spell` AS UNSIGNED), CAST(p.`active` AS UNSIGNED), CAST(0 AS UNSIGNED), CAST(0 AS UNSIGNED), CAST(0 AS UNSIGNED), '', '', CAST(0 AS UNSIGNED), CAST(0 AS UNSIGNED), CAST(0 AS UNSIGNED) FROM `pet_spell` p JOIN `character_pet` c ON c.`id` = p.`guid` WHERE c.`PetType` = 1 AND c.`owner` IN " + hunters +
            " ORDER BY `kind`, `rank`, `id`, `a`";
        Current const current = CurrentOf(player);
        player->GetSession()->GetQueryProcessor().AddCallback(CharacterDatabase.AsyncQuery(sql).WithCallback([current, req](QueryResult result)
        {
            Player* player = current();
            if (!player)
                return;
            uint32 const me = player->GetGUID().GetCounter();
            bool const hunter = player->getClass() == CLASS_HUNTER;
            std::vector<Hunter> hunters;
            std::vector<std::string> rows;
            std::map<uint32, std::vector<uint32>> talents;
            std::map<uint32, std::vector<std::pair<uint32, bool>>> abilities; // what a pet can cast, and whether it does so by itself
            auto learn = [&talents, &abilities](uint32 pet, uint32 spell, bool active)
            {
                if (sTalentSpells.count(spell))
                    talents[pet].push_back(spell);
                if (SpellInfo const* info = sSpellMgr->GetSpellInfo(spell); info && !info->IsPassive())
                    abilities[pet].emplace_back(spell, active);
            };
            // This hunter's five come from memory, which is ahead of the database.
            if (PetStable const* stable = hunter ? player->GetPetStable() : nullptr)
            {
                auto add = [&rows](char home, uint32 slot, PetStable::PetInfo const& pet)
                {
                    if (pet.Type == HUNTER_PET)
                    {
                        rows.push_back("P," + PetFields(home, slot, pet.PetNumber, pet.CreatureId, pet.DisplayId, pet.Level, 0, pet.Name));
                        rows.push_back(StateRow(pet.PetNumber, pet.Level, pet.Happiness, pet.Experience, pet.Health));
                    }
                };
                if (stable->CurrentPet)
                {
                    PetStable::PetInfo pet = *stable->CurrentPet;
                    if (Pet* outside = player->GetPet(); outside && outside->GetCharmInfo()->GetPetNumber() == pet.PetNumber)
                    {
                        // memory's copy waits for the next save
                        pet.Level = outside->GetLevel();
                        pet.Happiness = outside->GetPower(POWER_HAPPINESS);
                        pet.Experience = outside->GetUInt32Value(UNIT_FIELD_PETEXPERIENCE);
                        pet.Health = outside->GetHealth();
                    }
                    add('A', 0, pet);
                }
                for (PetStable::PetInfo const& pet : stable->UnslottedPets)
                    add('D', 0, pet);
                for (std::size_t i = 0; i < stable->StabledPets.size(); ++i)
                    if (stable->StabledPets[i])
                        add('S', uint32(i + 1), *stable->StabledPets[i]);
            }
            if (result)
                do
                {
                    Field* f = result->Fetch();
                    uint64 const kind = f[0].Get<uint64>();
                    uint32 const id = uint32(f[2].Get<uint64>());
                    uint32 const a = uint32(f[3].Get<uint64>());
                    uint32 const b = uint32(f[4].Get<uint64>());
                    uint32 const c = uint32(f[5].Get<uint64>());
                    uint32 const d = uint32(f[6].Get<uint64>());
                    uint32 const owner = uint32(f[7].Get<uint64>());
                    if (kind == 0)
                    {
                        Hunter one;
                        one.guid = id;
                        one.name = f[8].Get<std::string>();
                        one.team = Player::TeamIdForRace(uint8(a)) == TEAM_ALLIANCE ? 'A' : 'H';
                        one.level = id == me ? player->GetLevel() : b;
                        hunters.push_back(one);
                    }
                    else if (kind == 1 && owner != me)
                    {
                        bool const slotted = d >= PET_SAVE_FIRST_STABLE_SLOT && d <= PET_SAVE_LAST_STABLE_SLOT;
                        rows.push_back(StateRow(id, c, uint32(f[10].Get<uint64>()), uint32(f[11].Get<uint64>()), uint32(f[12].Get<uint64>())));
                        rows.push_back(Acore::StringFormat("Q,{},{}", owner, PetFields(d == PET_SAVE_AS_CURRENT ? 'A' : slotted ? 'S' : 'D', slotted ? d : 0, id, a, b, c, 0, f[9].Get<std::string>())));
                    }
                    else if (kind == 2)
                    {
                        std::string const fields = PetFields('J', 0, id, a, b, c, d, f[9].Get<std::string>());
                        rows.push_back(StateRow(id, c, uint32(f[10].Get<uint64>()), uint32(f[11].Get<uint64>()), uint32(f[12].Get<uint64>())));
                        rows.push_back(owner == me ? "P," + fields : Acore::StringFormat("Q,{},{}", owner, fields));
                        for (Hunter& one : hunters)
                            if (one.guid == owner)
                                one.stores = true;
                    }
                    else if (kind == 3)
                        learn(id, a, b == ACT_ENABLED);
                } while (result->NextRow());
            // The pet that is out: what it knows now.
            if (Pet* pet = player->GetPet(); pet && pet->getPetType() == HUNTER_PET && !pet->isBeingLoaded())
            {
                uint32 const number = pet->GetCharmInfo()->GetPetNumber();
                talents.erase(number);
                abilities.erase(number);
                for (auto const& [spell, state] : pet->m_spells)
                    if (state.state != PETSPELL_REMOVED)
                        learn(number, spell, state.active == ACT_ENABLED);
            }
            for (auto const& [number, spells] : talents)
            {
                std::string line;
                for (uint32 spell : spells)
                    line += (line.empty() ? "" : "/") + std::to_string(spell);
                if (!line.empty())
                    rows.push_back(Acore::StringFormat("T,{},{}", number, line));
            }
            for (auto const& [number, spells] : abilities)
                for (std::size_t i = 0; i < spells.size(); i += ABILITIES_IN_A_ROW)
                {
                    std::string line;
                    for (std::size_t k = i; k < std::min(spells.size(), i + ABILITIES_IN_A_ROW); ++k)
                        line += (line.empty() ? "" : "/") + std::to_string(spells[k].first) + (spells[k].second ? "*1" : "*0");
                    rows.push_back(Acore::StringFormat("A,{},{}", number, line));
                }
            // The challenge rule reads the other character from the database, so it is asked only where it matters.
            for (Hunter const& one : hunters)
                rows.push_back(Acore::StringFormat("H,{},{},{},{},{},{}", one.guid, one.team, one.level, one.guid == me ? 1 : 0, one.guid == me || !hunter || !one.stores || MaySwapWith(player, one.guid) ? 1 : 0, Escape(one.name, 24)));

            std::string const why = hunter ? WhyNot(player) : "";
            PetStable const* stable = player->GetPetStable();
            Send(player, Acore::StringFormat("STBR:{}:{}:{}:{}:{}:{}:{}", req, rows.size(), hunter ? 1 : 0, hunter && AtStableMaster(player) ? 1 : 0, stable ? stable->MaxStabledPets : 0, player->CanTameExoticPets() ? 1 : 0, Escape(why, 120)));
            SendRows(player, "STBD:" + req, rows);
            Send(player, "STBE:" + req);
        }));
    }

    // The food in the bags for the pet with the hunter.
    void HandleFood(Player* player, std::string const& req)
    {
        std::vector<std::string> rows;
        PetStable const* stable = player->getClass() == CLASS_HUNTER ? player->GetPetStable() : nullptr;
        PetStable::PetInfo const* kept = stable ? stable->CurrentPet ? &*stable->CurrentPet : stable->GetUnslottedHunterPet() : nullptr;
        CreatureTemplate const* creature = kept && kept->Type == HUNTER_PET ? sObjectMgr->GetCreatureTemplate(kept->CreatureId) : nullptr;
        CreatureFamilyEntry const* family = creature ? sCreatureFamilyStore.LookupEntry(creature->family) : nullptr;
        if (family)
        {
            Pet const* pet = player->GetPet();
            uint32 const level = pet && pet->getPetType() == HUNTER_PET ? pet->GetLevel() : kept->Level;
            std::map<uint32, uint32> found;
            auto see = [&](Item const* item)
            {
                if (!item || item->IsInTrade())
                    return;
                ItemTemplate const* proto = item->GetTemplate();
                if (proto->FoodType && (family->petFoodMask & (1 << (proto->FoodType - 1)))) // Pet::HaveInDiet
                    found[proto->ItemId] += item->GetCount();
            };
            for (uint8 slot = INVENTORY_SLOT_ITEM_START; slot < INVENTORY_SLOT_ITEM_END; ++slot)
                see(player->GetItemByPos(INVENTORY_SLOT_BAG_0, slot));
            for (uint8 slot = INVENTORY_SLOT_BAG_START; slot < INVENTORY_SLOT_BAG_END; ++slot)
                if (Bag const* bag = player->GetBagByPos(slot))
                    for (uint32 i = 0; i < bag->GetBagSize(); ++i)
                        see(bag->GetItemByPos(uint8(i)));
            for (auto const& [entry, count] : found)
            {
                ItemTemplate const* proto = sObjectMgr->GetItemTemplate(entry);
                uint32 const at = proto->ItemLevel;
                uint32 const gain = level <= at + 5 ? 35000 : level <= at + 10 ? 17000 : level <= at + 14 ? 8000 : 0; // Pet::GetCurrentFoodBenefitLevel
                rows.push_back(Acore::StringFormat("{},{},{},{}", entry, count, proto->FoodType, gain));
            }
        }
        Send(player, "STBFR:" + req + ":" + std::to_string(rows.size()) + ":" + std::to_string(family ? family->petFoodMask : 0));
        SendRows(player, "STBFD:" + req, rows);
        Send(player, "STBFE:" + req);
    }

    // ---- Looks ---------------------------------------------------------------------------------------

    std::string PlaceOf(Haunt const& haunt)
    {
        if (haunt.zone)
            return Index::AreaName(haunt.zone);
        Index::Place place;
        return Index::FindInstanceOnMap(haunt.map, place) ? place.name : Index::MapName(haunt.map);
    }

    uint32 InstanceOf(Haunt const& haunt)
    {
        Index::Place place;
        return Index::FindInstanceOnMap(haunt.map, place) ? place.instance : 0;
    }

    char ContinentOf(Haunt const& haunt)
    {
        switch (haunt.zone)
        {
            case 3430: case 3433: case 3487: case 4080: // Eversong Woods, Ghostlands, Silvermoon, Isle of Quel'Danas: on Outland's map
                return 'E';
            case 3524: case 3525: case 3557:            // Azuremyst Isle, Bloodmyst Isle, the Exodar
                return 'K';
            default:
                break;
        }
        switch (haunt.map)
        {
            case 0:   return 'E';
            case 1:   return 'K';
            case 530: return 'O';
            case 571: return 'N';
            default:  return 'I';
        }
    }

    // The Z rows.
    void AddPlaces(std::vector<std::string>& rows)
    {
        std::map<std::pair<char, uint32>, std::pair<std::string, std::set<uint32>>> places;
        for (auto const& [id, look] : sLooks)
            for (Haunt const& haunt : look.haunts)
            {
                char const continent = ContinentOf(haunt);
                auto& [name, looks] = places[{ continent, continent == 'I' ? haunt.map : haunt.zone }];
                if (looks.empty())
                    name = PlaceOf(haunt);
                looks.insert(id);
            }
        constexpr std::size_t PER_ROW = 14; // of at most 8 digits and a slash each: well under a message
        for (auto const& [key, place] : places)
        {
            std::string line;
            std::size_t count = 0;
            for (uint32 id : place.second)
            {
                line += (line.empty() ? "" : "/") + std::to_string(id);
                if (++count % PER_ROW == 0 || count == place.second.size())
                {
                    rows.push_back(Acore::StringFormat("Z,{},{},{},{}", key.first, key.second, Escape(place.first, 40), line));
                    line.clear();
                }
            }
        }
    }

    void HandleLooks(Player* player, std::string const& req)
    {
        uint32 const account = player->GetSession()->GetAccountId();
        std::string const sql = Acore::StringFormat("SELECT CAST(c.`guid` AS UNSIGNED), c.`name`, CAST(c.`race` AS UNSIGNED), CAST(p.`entry` AS UNSIGNED), CAST(p.`modelid` AS UNSIGNED), p.`name` FROM `characters` c "
            "JOIN (SELECT `owner`, `entry`, `modelid`, `name`, `id` FROM `character_pet` WHERE `PetType` = 1 AND `owner` IN (SELECT `guid` FROM `characters` WHERE `account` = {}) "
            "UNION ALL SELECT `owner`, `entry`, `modelid`, `name`, `id` FROM `mod_forever_journal_tofu_stable_pet` WHERE `owner` IN (SELECT `guid` FROM `characters` WHERE `account` = {})) p ON p.`owner` = c.`guid` "
            "WHERE c.`account` = {} AND c.`deleteInfos_Name` IS NULL ORDER BY COALESCE(c.`order`, c.`guid`), p.`id`", account, account, account);
        Current const current = CurrentOf(player);
        player->GetSession()->GetQueryProcessor().AddCallback(CharacterDatabase.AsyncQuery(sql).WithCallback([current, req](QueryResult result)
        {
            Player* player = current();
            if (!player)
                return;
            std::vector<std::string> owners;
            std::set<uint32> owned;
            std::map<uint32, std::string> strange; // looks no table row names
            if (result)
                do
                {
                    Field* f = result->Fetch();
                    uint32 const entry = uint32(f[3].Get<uint64>());
                    CreatureTemplate const* creature = sObjectMgr->GetCreatureTemplate(entry);
                    uint32 const family = creature ? creature->family : 0;
                    uint32 const look = LookOf(family, uint32(f[4].Get<uint64>()));
                    if (creature && !sLooks.count(look))
                        strange[look] = Acore::StringFormat("L,{},{},0,{},0,{},{},0", look, family, creature->type_flags & CREATURE_TYPE_FLAG_TAMEABLE_EXOTIC ? 1 : 0, entry, Escape(creature->Name, 48));
                    owned.insert(look);
                    owners.push_back(Acore::StringFormat("O,{},{},{},{},{}", look, f[0].Get<uint64>(), Player::TeamIdForRace(uint8(f[2].Get<uint64>())) == TEAM_ALLIANCE ? 'A' : 'H', Escape(f[1].Get<std::string>(), 24), Escape(f[5].Get<std::string>(), 40)));
                } while (result->NextRow());
            std::vector<std::string> rows;
            for (auto const& [id, look] : sLooks)
                if (!look.haunts.empty() || look.gone || owned.count(id))
                    rows.push_back(Acore::StringFormat("L,{},{},{},{},{},{},{},{},{}", id, look.family, look.era, look.exotic ? 1 : 0, look.haunts.empty() ? 0 : 1, ShownFor(id, 0), Escape(look.name, 48), uint32(look.scarce), Escape(look.gone ? look.gone : "", 60)));
            for (auto const& [id, row] : strange)
                rows.push_back(row);
            rows.insert(rows.end(), owners.begin(), owners.end());
            AddPlaces(rows);
            Send(player, "STBLR:" + req + ":" + std::to_string(rows.size()));
            SendRows(player, "STBLD:" + req, rows);
            Send(player, "STBLE:" + req);
        }));
    }

    void HandleWhere(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 id = 0;
        auto itr = args.size() >= 3 && ParseUInt(args[2], id) ? sLooks.find(id) : sLooks.end();
        std::vector<std::string> rows;
        if (itr != sLooks.end())
            for (std::size_t i = 0; i < itr->second.haunts.size(); ++i)
            {
                Haunt const& haunt = itr->second.haunts[i];
                CreatureTemplate const* creature = sObjectMgr->GetCreatureTemplate(haunt.creature);
                rows.push_back(Acore::StringFormat("C,{},{},{},{},{},{},{},{},{},{},{},{}", i, haunt.creature, creature->minlevel, creature->maxlevel, creature->rank, haunt.era, Escape(sObjectMgr->GetCreatureTemplate(haunt.named)->Name, 48), Escape(PlaceOf(haunt) + (haunt.heroic ? " (Heroic)" : ""), 48), haunt.zone ? 0 : 1, haunt.zone ? haunt.zone : InstanceOf(haunt), haunt.spots.size(), Escape(haunt.how ? haunt.how : "", 60)));
            }
        Send(player, Acore::StringFormat("STBWR:{}:{}:{}", req, id, rows.size()));
        SendRows(player, "STBWD:" + req, rows);
        Send(player, "STBWE:" + req);
    }

    void HandleSpots(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 id = 0, index = 0;
        auto itr = args.size() >= 4 && ParseUInt(args[2], id) && ParseUInt(args[3], index) ? sLooks.find(id) : sLooks.end();
        std::vector<std::string> rows;
        if (itr != sLooks.end() && index < itr->second.haunts.size() && itr->second.haunts[index].zone)
        {
            Haunt const& haunt = itr->second.haunts[index];
            std::vector<std::pair<float, float>> spots;
            for (Spot const& spot : haunt.spots)
                spots.emplace_back(spot.x, spot.y);
            rows = Shared::GroundRows(haunt.zone, spots);
        }
        Send(player, Acore::StringFormat("STBPR:{}:{}:{}", req, id, rows.size()));
        SendRows(player, "STBPD:" + req, rows);
        Send(player, "STBPE:" + req);
    }

    void HandleCommand(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        if (command == "STB")
            HandleList(player, req);
        else if (command == "STBL")
            HandleLooks(player, req);
        else if (command == "STBW")
            HandleWhere(player, req, args);
        else if (command == "STBP")
            HandleSpots(player, req, args);
        else if (command == "STBF")
            HandleFood(player, req);
        else if (command == "STBS" || command == "STBT" || command == "STBX")
            HandleMove(player, command, req, args);
        else if (command == "STBA")
            HandleAutocast(player, req, args);
        else if (command == "STBU")
            HandleUnlearn(player, req);
        else
            SendError(player, req, "unknown");
    }

    // ---- scripts -------------------------------------------------------------------------------------

    class JournalTofuStableWorld : public WorldScript
    {
    public:
        JournalTofuStableWorld() : WorldScript("JournalTofuStableWorld", { WORLDHOOK_ON_STARTUP }) { }

        void OnStartup() override
        {
            LoadLooks();

            sMovesOff.clear();
            if (sConfigMgr->GetOption<uint32>("CharacterDatabase.WorkerThreads", 1) != 1)
            {
                sMovesOff = "The Stable Shelf is closed: the server's settings don't fit it.";
                LOG_ERROR("module", "mod-forever-journal: Stable Shelf: CharacterDatabase.WorkerThreads is not 1, so saves have no certain order; pets can't be moved");
            }
            QueryResult columns = CharacterDatabase.Query("SELECT CAST(COALESCE(SUM(table_name = 'character_pet'), 0) AS UNSIGNED), CAST(COALESCE(SUM(table_name = 'pet_spell'), 0) AS UNSIGNED) FROM information_schema.columns WHERE table_schema = DATABASE() AND table_name IN ('character_pet', 'pet_spell')");
            if (!columns || columns->Fetch()[0].Get<uint64>() != CHARACTER_PET_COLUMNS || columns->Fetch()[1].Get<uint64>() != PET_SPELL_COLUMNS)
            {
                sMovesOff = "The Stable Shelf is closed until it is updated for the new server version.";
                LOG_ERROR("module", "mod-forever-journal: Stable Shelf: character_pet or pet_spell has columns this module doesn't know; pets can't be moved until JournalTofuCollectStable.cpp copies them");
            }

            // The core counts pet numbers from the highest in character_pet.
            uint64 pets = 0, orphans = 0;
            uint32 highest = 0;
            if (QueryResult result = CharacterDatabase.Query("SELECT COUNT(*), CAST(COALESCE(MAX(s.`id`), 0) AS UNSIGNED), CAST(COALESCE(SUM(c.`guid` IS NULL), 0) AS UNSIGNED) FROM `mod_forever_journal_tofu_stable_pet` s LEFT JOIN `characters` c ON c.`guid` = s.`owner`"))
            {
                Field* f = result->Fetch();
                pets = f[0].Get<uint64>();
                highest = uint32(f[1].Get<uint64>());
                orphans = f[2].Get<uint64>();
            }
            if (highest)
                while (sObjectMgr->GeneratePetNumber() < highest) { }
            LOG_INFO("server.loading", ">> mod-forever-journal: {} pets on the Stable Shelf", pets);
            if (orphans)
                LOG_WARN("module", "mod-forever-journal: Stable Shelf: {} of them belong to characters that no longer exist", orphans);
        }
    };

    class JournalTofuStablePlayer : public PlayerScript
    {
    public:
        JournalTofuStablePlayer() : PlayerScript("JournalTofuStablePlayer", { PLAYERHOOK_ON_LOGOUT, PLAYERHOOK_ON_DELETE_FROM_DB }) { }

        void OnPlayerLogout(Player* player) override
        {
            if (IsFrozen(player->GetGUID().GetCounter()))
                Thaw(player->GetGUID().GetCounter());
        }

        void OnPlayerDeleteFromDB(CharacterDatabaseTransaction trans, uint32 guid) override
        {
            trans->Append("DELETE k FROM `mod_forever_journal_tofu_stable_spell` k JOIN `mod_forever_journal_tofu_stable_pet` s ON s.`id` = k.`pet` WHERE s.`owner` = {}", guid);
            trans->Append("DELETE FROM `mod_forever_journal_tofu_stable_pet` WHERE `owner` = {}", guid);
        }
    };

    // While a move is under way, nothing the hunter does may call, tame, stable, rename, or abandon a pet.
    class JournalTofuStableServer : public ServerScript
    {
    public:
        JournalTofuStableServer() : ServerScript("JournalTofuStableServer", { SERVERHOOK_CAN_PACKET_RECEIVE }) { }

        bool CanPacketReceive(WorldSession* session, WorldPacket const& packet) override
        {
            if (!sFrozenCount || !session || !session->GetPlayer())
                return true;
            switch (packet.GetOpcode())
            {
                case CMSG_STABLE_PET:
                case CMSG_UNSTABLE_PET:
                case CMSG_STABLE_SWAP_PET:
                case CMSG_PET_ABANDON:
                case CMSG_PET_RENAME:
                case CMSG_CAST_SPELL:
                case CMSG_USE_ITEM:
                case CMSG_LEARN_TALENT:
                case CMSG_LEARN_PREVIEW_TALENTS:
                case CMSG_PET_LEARN_TALENT:
                case CMSG_LEARN_PREVIEW_TALENTS_PET:
                    return !IsFrozen(session->GetPlayer()->GetGUID().GetCounter());
                default:
                    return true;
            }
        }
    };

    // Stable masters offer hunters the page, after their own options.
    class JournalTofuStableCreature : public AllCreatureScript
    {
    public:
        JournalTofuStableCreature() : AllCreatureScript("JournalTofuStableCreature") { }

        bool CanCreatureGossipHello(Player* player, Creature* creature) override
        {
            if (!creature->HasNpcFlag(UNIT_NPC_FLAG_STABLEMASTER) || player->getClass() != CLASS_HUNTER || !GetConfig().enabled || !(AddonFeatures(player) & ADDON_OPEN))
                return false;
            // A script of its own keeps its menu; the core's one for stable masters has none.
            std::string const script = creature->GetScriptName();
            if (!script.empty() && script != "npc_stable_master")
                return false;
            player->PrepareGossipMenu(creature, creature->GetGossipMenuId(), true);
            AddGossipItemFor(player, GOSSIP_ICON_CHAT, "Show me every pet I have, in the Journal.", GOSSIP_SENDER_STABLE, GOSSIP_ACTION_OPEN);
            player->SendPreparedGossip(creature);
            return true;
        }

        bool CanCreatureGossipSelect(Player* player, Creature* /*creature*/, uint32 sender, uint32 action) override
        {
            if (sender != GOSSIP_SENDER_STABLE || action != GOSSIP_ACTION_OPEN)
                return false;
            CloseGossipMenuFor(player);
            Send(player, "OPEN:0:stable:pets"); // an addon from before the Pet page has the pets on that tab
            return true;
        }
    };
}

void AddJournalTofuCollectStable()
{
    Journal::RegisterCommand("STB", HandleCommand, 2.0f);
    new JournalTofuStableWorld();
    new JournalTofuStablePlayer();
    new JournalTofuStableServer();
    new JournalTofuStableCreature();
}
