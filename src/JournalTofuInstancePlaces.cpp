/*
 * mod-forever-journal, Tofu Worldview fork: what an instance holds besides its bosses: where its rares can stand and how likely each place is, who and what is worth finding in it, and what only its other creatures drop. Addon side: the instance page and its maps.
 *
 *   INSP:<req>:<instance>           -> INSPR:<req>:<map>:<rows>, INSPD rows, INSPE: places; from 10001 on <instance> is a place of the world that leads to instances (JournalTofuOutside.h), which has P rows of kind q, Q, M, N, and W rows alone
 *   INST:<req>:<instance>:<variant> -> INSTR:<req>:<rows>, INSTD rows, INSTE: trash drops
 *
 * Rows of INSP. Coordinates are the world's; <difficulties> is a mask by map difficulty; <chance> is in thousandths, how likely it is there when the instance is made; a character sees it from stage <from> until stage <until>, which is no longer one of them (255: for good).
 *   S,<boss key>,<creature>,<difficulties>,<x>,<y>,<z>,<chance>,<from>,<until>,<who stands there otherwise, or 0>,<their name, or ->        a place of a rare, encounters that are rares by rank included
 *   P,<kind>,<C creature, G object>,<entry>,<difficulties>,<x>,<y>,<z>,<chance>,<from>,<until>,<flags>,<name>
 *     kinds: q gives or takes quests, v vendor (flag 1: repairs), c chest or another container with something of green quality, or a recipe (flag 1: a boss's), d a door, cage, or other barrier that a key or lockpicking opens
 *   Q,<C or G>,<entry>,<quests it gives, with / between, or ->,<quests it takes back>
 *   L,<object>,<key item, or 0>,<lockpicking skill needed, or 0>,<the key's name, or ->
 *   M,<creature>,<1: named>,<name>,<quests it is killed for, with / between>        a quest mob: a creature, no boss and no rare of the instance, that a quest of the instance wants killed or that drops what it asks for; outside also one that any quest wants killed and that stands nowhere else. Named: at most 3 of it in the world, and killed for itself or for something hardly anybody else drops
 *   N,<quest>,<name>        a quest of an M row that is on no instance's list
 *   W,<creature>,<difficulties>,<x>,<y>,<z>,<chance>,<from>,<until>        a place of a quest mob, at most 40 for each
 * The two halves of a split map (Blackrock Spire) have the same P rows.
 *
 * Rows of INST, in no order.
 *   I,<the fields of an LD row (JournalIndex.cpp, HandleLoot), with the creature likeliest to drop it in place of the boss>,<how many kinds of creature drop it>
 *   C,<creature>,<how many of it there are>,<name>        every creature an I row names
 *
 * A trash drop is an item of green quality or better, or a recipe, that no boss and no rare of the map drops, and that creatures drop on at most 3 instance maps and nowhere in the open world. World drop tables count for the second half of that rule and are never listed themselves.
 *
 * Everything is read from the live tables at startup, so the server's own spawns and chances are in it. What only stands there during an event is left out.
 *
 * Released under the MIT License.
 */

#include "JournalTofuInstance.h"
#include "Journal.h"
#include "JournalTofu.h"
#include "JournalTofuOutside.h"
#include "JournalTofuPlaceRules.h"
#include "JournalTofuSpawnEras.h"

#include "Creature.h"
#include "CreatureData.h"
#include "DBCStores.h"
#include "DatabaseEnv.h"
#include "GameObject.h"
#include "GameObjectData.h"
#include "ItemTemplate.h"
#include "Log.h"
#include "ObjectMgr.h"
#include "Player.h"
#include "PoolMgr.h"
#include "QueryResult.h"
#include "QuestDef.h"
#include "StringFormat.h"
#include "Timer.h"
#include <algorithm>
#include <cmath>
#include <map>
#include <unordered_map>
#include <unordered_set>

namespace Journal::Places
{
namespace
{
    using Args = std::vector<std::string_view>;

    constexpr uint32 FLAG_REPAIRS = 1;
    constexpr uint32 FLAG_BOSS_CHEST = 1;
    constexpr uint32 MAX_DEPTH = 6;             // references in references, as JournalLoot.cpp
    constexpr std::size_t MAX_QUESTS_IN_ROW = 14;
    constexpr uint32 MAX_NAMED = 3;             // spawns in the world of a quest mob with a name of its own
    constexpr uint32 MAX_DROPPERS = 3;          // kinds of creature that drop what is hardly dropped by anybody
    constexpr uint32 MAX_MOB_PLACES = 40;       // of one quest mob on one map
    constexpr uint32 MAX_ALIKE = 40;            // more objects of one kind than this lie about, and are no chests (Naxxramas' 149 Frozen Runes)

    struct Trash
    {
        std::map<uint8, std::map<uint32, uint32>> creatures;    // difficulty -> base entry -> spawns
        std::unordered_set<uint32> items;
    };

    struct Data
    {
        std::unordered_map<uint32, std::vector<std::string>> places;    // instance -> rows of INSP
        std::unordered_map<uint32, Trash> trash;
    };

    Data sData;

    // ---- what the startup reads once -------------------------------------------------------------

    struct Reading
    {
        std::vector<Index::Roster> rosters;
        std::unordered_multimap<uint32, std::size_t> byMap;
        std::unordered_set<uint32> creatureEvents, objectEvents, poolEvents;    // spawns and pools that are up only during an event
    };

    std::unordered_set<uint32> ReadIds(char const* query)
    {
        std::unordered_set<uint32> ids;
        if (QueryResult result = WorldDatabase.Query(query))
            do
            {
                ids.insert(uint32(result->Fetch()[0].Get<uint64>()));
            } while (result->NextRow());
        return ids;
    }

    Reading Read()
    {
        Reading r;
        r.rosters = Index::Rosters();
        for (std::size_t i = 0; i < r.rosters.size(); ++i)
            r.byMap.emplace(r.rosters[i].map, i);
        r.creatureEvents = ReadIds("SELECT CAST(guid AS UNSIGNED) FROM game_event_creature WHERE eventEntry > 0");
        r.objectEvents = ReadIds("SELECT CAST(guid AS UNSIGNED) FROM game_event_gameobject WHERE eventEntry > 0");
        r.poolEvents = ReadIds("SELECT CAST(pool_entry AS UNSIGNED) FROM game_event_pool WHERE eventEntry > 0");
        return r;
    }

    bool IsRareRank(CreatureTemplate const* t)
    {
        return t->rank == CREATURE_ELITE_RARE || t->rank == CREATURE_ELITE_RAREELITE;
    }

    // ---- how likely a spawn is ---------------------------------------------------------------------

    template <class T>
    PoolGroup<T> const* GroupOf(uint32 pool);
    template <>
    PoolGroup<Creature> const* GroupOf<Creature>(uint32 pool) { return sPoolMgr->GetPoolCreatureGroup(pool); }
    template <>
    PoolGroup<GameObject> const* GroupOf<GameObject>(uint32 pool) { return sPoolMgr->GetPoolGameObjectGroup(pool); }
    template <>
    PoolGroup<Pool> const* GroupOf<Pool>(uint32 pool) { return sPoolMgr->GetPoolPoolGroup(pool); }

    bool IsHere(Creature const*, uint32 id, uint8 difficulty)
    {
        CreatureData const* data = sObjectMgr->GetCreatureData(id);
        return data && (data->spawnMask & (1 << difficulty));
    }

    bool IsHere(GameObject const*, uint32 id, uint8 difficulty)
    {
        GameObjectData const* data = sObjectMgr->GetGameObjectData(id);
        return data && (data->spawnMask & (1 << difficulty));
    }

    bool IsHere(Pool const*, uint32, uint8)
    {
        return true;
    }

    template <class T>
    float ChanceIn(uint32 pool, uint32 id, uint8 difficulty)
    {
        PoolTemplateData const* t = sPoolMgr->GetPoolTemplate(pool);
        PoolGroup<T> const* group = GroupOf<T>(pool);
        if (!t || !group)
            return 0.0f;
        std::vector<Member> members;
        for (PoolObject const& o : group->GetExplicitlyChanced())
            members.push_back({ o.guid, o.chance, IsHere(static_cast<T const*>(nullptr), o.guid, difficulty) });
        for (PoolObject const& o : group->GetEqualChanced())
            members.push_back({ o.guid, 0.0f, IsHere(static_cast<T const*>(nullptr), o.guid, difficulty) });
        return PoolChance(members, t->MaxLimit, id);
    }

    // 0 to 1; 0 for a pool that only an event brings up.
    template <class T>
    float SpawnChance(Reading const& r, uint32 spawn, uint8 difficulty)
    {
        uint32 pool = sPoolMgr->IsPartOfAPool<T>(spawn);
        if (!pool)
            return 1.0f;
        if (r.poolEvents.count(pool))
            return 0.0f;
        float chance = ChanceIn<T>(pool, spawn, difficulty);
        for (uint32 depth = 0; depth < MAX_DEPTH; ++depth)
        {
            uint32 const mother = sPoolMgr->IsPartOfAPool<Pool>(pool);
            if (!mother)
                break;
            if (r.poolEvents.count(mother))
                return 0.0f;
            chance *= ChanceIn<Pool>(mother, pool, difficulty);
            pool = mother;
        }
        return chance;
    }

    // Most dungeon rares have no pool: a SmartAI line (event 37, when the AI starts; action 41, despawn) sends them away again with a chance of its own. By entry, or by minus the spawn, whose lines take the place of the entry's.
    struct DespawnRolls
    {
        std::unordered_map<int64, float> stays;
        std::unordered_set<int64> own;          // spawns with lines of their own

        void Load()
        {
            if (QueryResult result = WorldDatabase.Query("SELECT CAST(entryorguid AS SIGNED), CAST(event_chance AS UNSIGNED) FROM smart_scripts WHERE source_type = 0 AND event_type = 37 AND action_type = 41"))
                do
                {
                    Field* f = result->Fetch();
                    uint32 const chance = uint32(f[1].Get<uint64>());
                    auto [itr, inserted] = stays.try_emplace(f[0].Get<int64>(), 1.0f);
                    itr->second *= chance > 0 && chance < 100 ? 1.0f - float(chance) / 100.0f : 0.0f; // SmartScript rolls only between the two
                } while (result->NextRow());
            if (QueryResult result = WorldDatabase.Query("SELECT DISTINCT CAST(entryorguid AS SIGNED) FROM smart_scripts WHERE source_type = 0 AND entryorguid < 0"))
                do
                {
                    own.insert(result->Fetch()[0].Get<int64>());
                } while (result->NextRow());
        }

        float Stays(uint32 spawn, uint32 entry) const
        {
            auto itr = stays.find(own.count(-int64(spawn)) ? -int64(spawn) : int64(entry));
            return itr != stays.end() ? itr->second : 1.0f;
        }
    };

    uint8 FirstDifficulty(uint8 mask)
    {
        for (uint8 d = 0; d < MAX_DIFFICULTY; ++d)
            if (mask & (1 << d))
                return d;
        return 0;
    }

    std::pair<uint8, uint8> StagesOf(SpawnData const& data, uint32 templateScript)
    {
        return Quests::SpawnEras(data.ScriptId ? data.ScriptId : templateScript);
    }

    // ---- whole loot tables, for the questions JournalLoot.cpp's chances don't answer ---------------

    class RawLoot
    {
    public:
        void Load()
        {
            Read("creature_loot_template", _creature);
            Read("gameobject_loot_template", _object);
            Read("reference_loot_template", _reference);
        }

        // Whether anything worth a chest's pin can be in it, world drops included.
        bool HasGood(uint32 objectLoot)
        {
            bool good = false;
            Each(_object, objectLoot, [&](uint32 item) { good = good || Good(item); });
            return good;
        }

        // The wanted items a creature's table can drop, world drops included.
        std::vector<uint32> const& Wanted(uint32 creatureLoot, std::unordered_set<uint32> const& wanted)
        {
            auto [itr, inserted] = _wanted.try_emplace(creatureLoot);
            if (inserted)
            {
                std::unordered_set<uint32> found;
                Each(_creature, creatureLoot, [&](uint32 item) { if (wanted.count(item)) found.insert(item); });
                itr->second.assign(found.begin(), found.end());
            }
            return itr->second;
        }

        static bool Good(uint32 item)
        {
            ItemTemplate const* proto = sObjectMgr->GetItemTemplate(item);
            return proto && proto->Class != ITEM_CLASS_QUEST && (proto->Quality >= ITEM_QUALITY_UNCOMMON || proto->Class == ITEM_CLASS_RECIPE);
        }

    private:
        struct Row
        {
            uint32 item = 0;
            uint32 reference = 0;
        };
        using Tables = std::unordered_map<uint32, std::vector<Row>>;

        static void Read(char const* table, Tables& into)
        {
            if (QueryResult result = WorldDatabase.Query("SELECT CAST(Entry AS UNSIGNED), CAST(Item AS UNSIGNED), CAST(ABS(Reference) AS UNSIGNED) FROM {}", table))
                do
                {
                    Field* f = result->Fetch();
                    into[uint32(f[0].Get<uint64>())].push_back({ uint32(f[1].Get<uint64>()), uint32(f[2].Get<uint64>()) });
                } while (result->NextRow());
        }

        // Every item of a reference and those in it, once worked out.
        std::unordered_set<uint32> const& ItemsOf(uint32 reference, uint32 depth)
        {
            auto [itr, inserted] = _items.try_emplace(reference);
            if (!inserted)
                return itr->second;
            std::unordered_set<uint32> items;
            if (auto rows = _reference.find(reference); rows != _reference.end())
                for (Row const& row : rows->second)
                {
                    if (!row.reference)
                        items.insert(row.item);
                    else if (depth < MAX_DEPTH)
                    {
                        std::unordered_set<uint32> const& more = ItemsOf(row.reference, depth + 1);
                        items.insert(more.begin(), more.end());
                    }
                }
            return _items[reference] = std::move(items);
        }

        template <class Fn>
        void Each(Tables const& tables, uint32 id, Fn&& fn)
        {
            auto itr = tables.find(id);
            if (itr == tables.end())
                return;
            for (Row const& row : itr->second)
            {
                if (!row.reference)
                    fn(row.item);
                else
                    for (uint32 item : ItemsOf(row.reference, 0))
                        fn(item);
            }
        }

        Tables _creature, _object, _reference;
        std::unordered_map<uint32, std::unordered_set<uint32>> _items;
        std::unordered_map<uint32, std::vector<uint32>> _wanted;
    };

    // ---- quest mobs --------------------------------------------------------------------------------

    // Which creatures quests want killed, or drop what they ask for.
    class QuestMobs
    {
    public:
        struct Want
        {
            uint32 quest = 0;
            bool kill = false;
            bool own = false;       // killed for itself, or for something hardly anybody else drops
        };

        void Load()
        {
            std::unordered_set<uint32> started;
            for (QuestRelations const* relations : { sObjectMgr->GetCreatureQuestRelationMap(), sObjectMgr->GetGOQuestRelationMap() })
                for (auto const& [entry, quest] : *relations)
                    started.insert(quest);
            std::unordered_map<uint32, std::vector<uint32>> killed, asked;
            for (auto const& [id, quest] : sObjectMgr->GetQuestTemplates())
            {
                if (quest->IsSeasonal() || (!Index::QuestMap(id) && !started.count(id)))
                    continue;
                for (int32 target : quest->RequiredNpcOrGo)
                    if (target > 0)
                        killed[uint32(target)].push_back(id);
                for (uint32 item : quest->RequiredItemId)
                    if (item)
                        asked[item].push_back(id);
            }

            std::unordered_set<uint32> items;
            for (auto const& [item, quests] : asked)
                items.insert(item);
            RawLoot raw;    // its own, because RawLoot keeps what was wanted of a table
            raw.Load();
            std::unordered_map<uint32, uint32> kinds;
            for (auto const& [spawn, data] : sObjectMgr->GetAllCreatureData())
                for (uint32 entry : { data.id, data.id2, data.id3 })
                    if (CreatureTemplate const* t = entry && data.spawnMask ? sObjectMgr->GetCreatureTemplate(entry) : nullptr; t && ++_spawns[entry] == 1 && t->lootid)
                        for (uint32 item : raw.Wanted(t->lootid, items))
                            ++kinds[item];

            for (auto const& [entry, spawns] : _spawns)
            {
                CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(entry);
                std::map<uint32, Want> wants;
                auto add = [&](uint32 quest, bool kill, bool own)
                {
                    Want& w = wants[quest];
                    w.quest = quest;
                    w.kill = w.kill || kill;
                    w.own = w.own || own;
                };
                auto kills = [&](uint32 target)
                {
                    if (auto itr = killed.find(target); target && itr != killed.end())
                        for (uint32 quest : itr->second)
                            add(quest, true, true);
                };
                kills(entry);
                for (uint32 credit : t->KillCredit)
                    kills(credit);
                if (t->lootid)
                    for (uint32 item : raw.Wanted(t->lootid, items))
                    {
                        ItemTemplate const* proto = sObjectMgr->GetItemTemplate(item);
                        bool const few = kinds[item] <= MAX_DROPPERS;
                        if (few || (proto && proto->Class == ITEM_CLASS_QUEST))
                            for (uint32 quest : asked[item])
                                add(quest, false, few);
                    }
                for (auto const& [quest, want] : wants)
                    _wants[entry].push_back(want);
            }
        }

        std::vector<Want> const* Of(uint32 entry) const
        {
            auto itr = _wants.find(entry);
            return itr != _wants.end() ? &itr->second : nullptr;
        }

        uint32 Spawns(uint32 entry) const
        {
            auto itr = _spawns.find(entry);
            return itr != _spawns.end() ? itr->second : 0;
        }

    private:
        std::unordered_map<uint32, std::vector<Want>> _wants;
        std::unordered_map<uint32, uint32> _spawns;
    };

    // ---- places ------------------------------------------------------------------------------------

    struct Lock
    {
        uint32 key = 0;
        uint32 lockpicking = 0;
        bool treasure = false;      // opened as a chest is
        bool gathered = false;      // an herb or a vein
    };

    Lock LockOf(uint32 id)
    {
        Lock out;
        LockEntry const* lock = id ? sLockStore.LookupEntry(id) : nullptr;
        if (!lock)
            return out;
        for (uint8 i = 0; i < MAX_LOCK_CASE; ++i)
        {
            if (lock->Type[i] == LOCK_KEY_ITEM)
                out.key = out.key ? out.key : lock->Index[i];
            else if (lock->Type[i] == LOCK_KEY_SKILL)
                switch (lock->Index[i])
                {
                    case LOCKTYPE_PICKLOCK: out.lockpicking = std::max<uint32>(1, lock->Skill[i]); break;
                    case LOCKTYPE_TREASURE: out.treasure = true; break;
                    case LOCKTYPE_HERBALISM:
                    case LOCKTYPE_MINING: out.gathered = true; break;
                    default: break;
                }
        }
        // A lock nobody can pick, Tanzar's Trunk for one: a script opens it.
        if (out.lockpicking > 400)
            out.lockpicking = 0;
        return out;
    }

    std::string QuestList(QuestRelations const& relations, uint32 entry)
    {
        std::string out;
        std::size_t n = 0;
        auto const range = relations.equal_range(entry);
        for (auto itr = range.first; itr != range.second && n < MAX_QUESTS_IN_ROW; ++itr)
            if (sObjectMgr->GetQuestTemplate(itr->second))
            {
                out += (out.empty() ? "" : "/") + std::to_string(itr->second);
                ++n;
            }
        return out.empty() ? "-" : out;
    }

    class PlaceBuilder
    {
    public:
        explicit PlaceBuilder(Reading const& r, RawLoot& raw) : _r(r), _raw(raw)
        {
            _rolls.Load();
            _mobs.Load();
            for (std::size_t i = 0; i < r.rosters.size(); ++i)
                for (Index::Roster::Member const& m : r.rosters[i].bosses)
                    for (uint32 c : m.creatures)
                    {
                        _listed.insert((uint64(r.rosters[i].map) << 32) | c);
                        if (m.rare)
                            _rares.emplace((uint64(r.rosters[i].map) << 32) | c, std::pair{ i, m.key });
                    }
        }

        void Creatures()
        {
            for (auto const& [spawn, data] : sObjectMgr->GetAllCreatureData())
            {
                if (!data.spawnMask || _r.creatureEvents.count(spawn))
                    continue;
                std::vector<uint32> const keys = KeysOf(data);
                CreatureTemplate const* t = keys.empty() ? nullptr : sObjectMgr->GetCreatureTemplate(data.id);
                if (!t)
                    continue;
                bool const outside = !_r.byMap.count(data.mapid);
                auto rare = _rares.find((uint64(data.mapid) << 32) | data.id);
                uint32 npc = 0, unitFlags = 0, dynamic = 0;
                ObjectMgr::ChooseCreatureFlags(t, npc, unitFlags, dynamic, &data);
                bool const giver = npc & UNIT_NPC_FLAG_QUESTGIVER;
                bool const vendor = !outside && (npc & UNIT_NPC_FLAG_VENDOR);
                bool const mob = !_listed.count((uint64(data.mapid) << 32) | data.id) && _mobs.Of(data.id);
                if (rare == _rares.end() && !giver && !vendor && !mob)
                    continue;
                uint32 const chance = PerMille(SpawnChance<Creature>(_r, spawn, FirstDifficulty(data.spawnMask)) * _rolls.Stays(spawn, data.id));
                if (!chance)
                    continue;
                auto const [from, until] = StagesOf(data, t->ScriptID);
                if (rare != _rares.end())
                    AddRare(rare->second.first, rare->second.second, spawn, data, chance, from, until);
                if (giver)
                    AddGiver('C', data.id, data, chance, from, until, t->Name, *sObjectMgr->GetCreatureQuestRelationMap(), *sObjectMgr->GetCreatureQuestInvolvedRelationMap());
                if (mob)
                    for (uint32 key : keys)
                    {
                        Mob& m = _found[{ key, data.id }];
                        ++m.here;
                        if (m.places.size() < MAX_MOB_PLACES)
                            m.places.push_back(Acore::StringFormat("W,{},{},{},{},{}", data.id, At(data), chance, from, until));
                    }
                if (vendor)
                    if (VendorItemData const* items = sObjectMgr->GetNpcVendorItemList(data.id); items && !items->Empty())
                        AddPoint('v', 'C', data.id, data, chance, from, until, npc & UNIT_NPC_FLAG_REPAIR ? FLAG_REPAIRS : 0, t->Name);
            }
        }

        // After Creatures: which of the quest mobs that were found belong to an instance or a place outside of some.
        void Mobs()
        {
            std::unordered_map<uint32, std::vector<uint32>> mapsOf;
            for (Index::Roster const& roster : _r.rosters)
                mapsOf[roster.instance] = { roster.map };
            for (Outside const& o : OUTSIDE)
                mapsOf[o.id] = o.instances;
            for (auto const& [at, m] : _found)
            {
                auto const& [key, entry] = at;
                std::vector<uint32> const& maps = mapsOf[key];
                uint32 const all = _mobs.Spawns(entry);
                bool named = false;
                std::size_t n = 0;
                std::string quests;
                for (QuestMobs::Want const& w : *_mobs.Of(entry))
                {
                    uint32 const map = Index::QuestMap(w.quest);
                    bool const onlyHere = key >= OUTSIDE.front().id && w.kill && m.here == all;
                    if (!onlyHere && std::find(maps.begin(), maps.end(), map) == maps.end())
                        continue;
                    named = named || (w.own && all <= MAX_NAMED);
                    if (n++ >= MAX_QUESTS_IN_ROW)
                        continue;
                    quests += (quests.empty() ? "" : "/") + std::to_string(w.quest);
                    if (!map && _told.insert(Acore::StringFormat("N{}:{}", w.quest, key)).second)
                        sData.places[key].push_back(Acore::StringFormat("N,{},{}", w.quest, Escape(sObjectMgr->GetQuestTemplate(w.quest)->GetTitle(), 80)));
                }
                if (!n)
                    continue;
                std::vector<std::string>& rows = sData.places[key];
                rows.push_back(Acore::StringFormat("M,{},{},{},{}", entry, named ? 1 : 0, Escape(sObjectMgr->GetCreatureTemplate(entry)->Name, 60), quests));
                rows.insert(rows.end(), m.places.begin(), m.places.end());
                ++mobs;
            }
        }

        void Objects()
        {
            std::unordered_set<uint32> bossChests;
            for (Index::Roster const& roster : _r.rosters)
                bossChests.insert(roster.chests.begin(), roster.chests.end());
            std::unordered_map<uint64, uint32> alike;
            for (auto const& [spawn, data] : sObjectMgr->GetAllGOData())
                if (_r.byMap.count(data.mapid))
                    ++alike[(uint64(data.mapid) << 32) | data.id];

            for (auto const& [spawn, data] : sObjectMgr->GetAllGOData())
            {
                if (!data.spawnMask || _r.objectEvents.count(spawn) || KeysOf(data).empty())
                    continue;
                bool const outside = !_r.byMap.count(data.mapid);
                GameObjectTemplate const* t = sObjectMgr->GetGameObjectTemplate(data.id);
                if (!t)
                    continue;
                QuestRelations const& starts = *sObjectMgr->GetGOQuestRelationMap();
                QuestRelations const& ends = *sObjectMgr->GetGOQuestInvolvedRelationMap();
                bool const giver = starts.count(data.id) || ends.count(data.id);
                Lock lock;
                char kind = 0;
                uint32 flags = 0;
                if (!outside && t->type == GAMEOBJECT_TYPE_CHEST)
                {
                    lock = LockOf(t->chest.lockId);
                    if (bossChests.count(data.id))
                    {
                        kind = 'c';
                        flags = FLAG_BOSS_CHEST;
                    }
                    else if (!lock.gathered && alike[(uint64(data.mapid) << 32) | data.id] <= MAX_ALIKE && IsChest(t->chest.lootId, lock))
                        kind = 'c';
                }
                else if (!outside && t->type == GAMEOBJECT_TYPE_DOOR)
                {
                    lock = LockOf(t->door.lockId);
                    if (lock.key || lock.lockpicking)
                        kind = 'd';
                }
                if (!kind && !giver)
                    continue;
                uint32 const chance = PerMille(SpawnChance<GameObject>(_r, spawn, FirstDifficulty(data.spawnMask)));
                if (!chance)
                    continue;
                auto const [from, until] = StagesOf(data, t->ScriptId);
                if (giver)
                    AddGiver('G', data.id, data, chance, from, until, t->name, starts, ends);
                if (kind)
                {
                    AddPoint(kind, 'G', data.id, data, chance, from, until, flags, t->name);
                    if (lock.key || lock.lockpicking)
                        AddLock(data, lock);
                }
            }
        }

        std::size_t rares = 0;
        std::size_t points = 0;
        std::size_t mobs = 0;

    private:
        static uint32 PerMille(float chance)
        {
            return chance <= 0.0f ? 0 : std::max<uint32>(1, uint32(std::lround(chance * 1000.0f)));
        }

        // What it holds itself is worth it (a plan on a table counts), or it is opened as a chest and its world drops are.
        bool IsChest(uint32 lootId, Lock const& lock)
        {
            if (!lootId)
                return false;
            for (Loot::Drop const& d : Loot::For(Loot::Store::GameObject, lootId))
                if (!(d.flags & (LOOT_QUEST | LOOT_SHARED)) && RawLoot::Good(d.item))
                    return true;
            return (lock.treasure || lock.key || lock.lockpicking) && _raw.HasGood(lootId);
        }

        std::string At(SpawnData const& data) const
        {
            return Acore::StringFormat("{},{:.1f},{:.1f},{:.1f}", data.spawnMask, data.posX, data.posY, data.posZ);
        }

        // The instances of a spawn's map, or the places outside of some that it stands in.
        std::vector<uint32> KeysOf(SpawnData const& data) const
        {
            std::vector<uint32> keys;
            auto const range = _r.byMap.equal_range(data.mapid);
            for (auto itr = range.first; itr != range.second; ++itr)
                keys.push_back(_r.rosters[itr->second].instance);
            if (keys.empty())
                for (Outside const& o : OUTSIDE)
                    if (o.map == data.mapid && std::any_of(o.boxes.begin(), o.boxes.end(), [&](OutsideBox const& b) { return b.Holds(data.posX, data.posY, data.posZ); }))
                        keys.push_back(o.id);
            return keys;
        }

        void ToMap(SpawnData const& data, std::string const& row)
        {
            for (uint32 key : KeysOf(data))
                sData.places[key].push_back(row);
        }

        void AddRare(std::size_t roster, uint32 key, uint32 spawn, CreatureData const& data, uint32 chance, uint32 from, uint32 until)
        {
            // Who takes the place when the pool rolls somebody else: the nearest of the pool's other creatures.
            uint32 other = 0;
            float least = 0.0f;
            if (uint32 const pool = sPoolMgr->IsPartOfAPool<Creature>(spawn))
                if (PoolGroup<Creature> const* group = sPoolMgr->GetPoolCreatureGroup(pool))
                    for (std::vector<PoolObject> const* list : { &group->GetExplicitlyChanced(), &group->GetEqualChanced() })
                        for (PoolObject const& o : *list)
                            if (CreatureData const* mate = sObjectMgr->GetCreatureData(o.guid); mate && mate->id != data.id)
                            {
                                float const d = Distance2({ data.posX, data.posY, data.posZ }, { mate->posX, mate->posY, mate->posZ });
                                if (!other || d < least)
                                {
                                    other = mate->id;
                                    least = d;
                                }
                            }
            CreatureTemplate const* t = other ? sObjectMgr->GetCreatureTemplate(other) : nullptr;
            sData.places[_r.rosters[roster].instance].push_back(Acore::StringFormat("S,{},{},{},{},{},{},{},{}", key, data.id, At(data), chance, from, until, t ? other : 0, t ? Escape(t->Name, 60) : std::string("-")));
            ++rares;
        }

        void AddPoint(char kind, char what, uint32 entry, SpawnData const& data, uint32 chance, uint32 from, uint32 until, uint32 flags, std::string const& name)
        {
            ToMap(data, Acore::StringFormat("P,{},{},{},{},{},{},{},{},{}", kind, what, entry, At(data), chance, from, until, flags, Escape(name, 60)));
            ++points;
        }

        void AddGiver(char what, uint32 entry, SpawnData const& data, uint32 chance, uint32 from, uint32 until, std::string const& name, QuestRelations const& starts, QuestRelations const& ends)
        {
            std::string const gives = QuestList(starts, entry);
            std::string const takes = QuestList(ends, entry);
            if (gives == "-" && takes == "-")
                return;
            AddPoint('q', what, entry, data, chance, from, until, 0, name);
            if (_told.insert(Acore::StringFormat("{}{}:{}", what, entry, KeysOf(data).front())).second)
                ToMap(data, Acore::StringFormat("Q,{},{},{},{}", what, entry, gives, takes));
        }

        void AddLock(GameObjectData const& data, Lock const& lock)
        {
            if (!_told.insert(Acore::StringFormat("L{}:{}", data.id, data.mapid)).second)
                return;
            ItemTemplate const* key = lock.key ? sObjectMgr->GetItemTemplate(lock.key) : nullptr;
            ToMap(data, Acore::StringFormat("L,{},{},{},{}", data.id, key ? lock.key : 0, lock.lockpicking, key ? Escape(key->Name1, 60) : std::string("-")));
        }

        Reading const& _r;
        RawLoot& _raw;
        DespawnRolls _rolls;
        std::unordered_map<uint64, std::pair<std::size_t, uint32>> _rares;  // map and creature -> roster and boss key
        std::unordered_set<uint64> _listed;                                 // map and creature of every boss and rare
        std::unordered_set<std::string> _told;

        struct Mob
        {
            uint32 here = 0;
            std::vector<std::string> places;
        };
        QuestMobs _mobs;
        std::map<std::pair<uint32, uint32>, Mob> _found;                    // instance or place outside, and creature
    };

    // ---- trash drops ---------------------------------------------------------------------------------

    // The creatures of each instance that are neither a boss nor a rare. On a split map a creature belongs to the half whose boss stands nearest.
    void FindTrash(Reading const& r)
    {
        std::unordered_map<uint32, std::unordered_set<uint32>> bosses;     // by map
        for (Index::Roster const& roster : r.rosters)
            for (Index::Roster::Member const& m : roster.bosses)
                bosses[roster.map].insert(m.creatures.begin(), m.creatures.end());

        std::unordered_map<uint32, std::vector<Point>> points;             // by split map, and whose they are
        std::unordered_map<uint32, std::vector<std::size_t>> owners;
        for (auto const& [spawn, data] : sObjectMgr->GetAllCreatureData())
        {
            if (r.byMap.count(data.mapid) < 2)
                continue;
            auto const range = r.byMap.equal_range(data.mapid);
            for (auto itr = range.first; itr != range.second; ++itr)
                for (Index::Roster::Member const& m : r.rosters[itr->second].bosses)
                    if (m.key < 100 && std::find(m.creatures.begin(), m.creatures.end(), data.id) != m.creatures.end())
                    {
                        points[data.mapid].push_back({ data.posX, data.posY, data.posZ });
                        owners[data.mapid].push_back(itr->second);
                    }
        }

        for (auto const& [spawn, data] : sObjectMgr->GetAllCreatureData())
        {
            auto home = r.byMap.find(data.mapid);
            if (!data.spawnMask || home == r.byMap.end() || r.creatureEvents.count(spawn) || bosses[data.mapid].count(data.id))
                continue;
            CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(data.id);
            // A named one the encounter list leaves out (Sister Svalna, Scarlet Commander Mograine) stays in: its drops are listed nowhere else, and the row says whose they are.
            if (!t || IsRareRank(t) || t->rank == CREATURE_ELITE_WORLDBOSS)
                continue;
            std::size_t roster = home->second;
            if (auto itr = points.find(data.mapid); itr != points.end())
                if (std::size_t const at = Nearest(itr->second, { data.posX, data.posY, data.posZ }); at < itr->second.size())
                    roster = owners[data.mapid][at];
            for (uint8 d = 0; d < MAX_DIFFICULTY; ++d)
                if (data.spawnMask & (1 << d))
                    ++sData.trash[r.rosters[roster].instance].creatures[d][data.id];
        }
    }

    void KeepTrashItems(Reading const& r, RawLoot& raw)
    {
        auto eachDrop = [](CreatureTemplate const* t, auto&& fn)
        {
            if (t && t->lootid)
                for (Loot::Drop const& d : Loot::For(Loot::Store::Creature, t->lootid))
                    fn(d);
        };

        // What a boss or a rare of the map drops, on any difficulty.
        std::unordered_map<uint32, std::unordered_set<uint32>> taken;
        for (Index::Roster const& roster : r.rosters)
        {
            std::unordered_set<uint32>& items = taken[roster.map];
            for (Index::Roster::Member const& m : roster.bosses)
                for (uint32 c : m.creatures)
                    for (uint8 d = 0; d < MAX_DIFFICULTY; ++d)
                        eachDrop(Index::CreatureOn(c, d, roster.raid), [&](Loot::Drop const& drop) { items.insert(drop.item); });
            for (uint32 chest : roster.chests)
                if (GameObjectTemplate const* t = sObjectMgr->GetGameObjectTemplate(chest))
                    for (Loot::Drop const& drop : Loot::For(Loot::Store::GameObject, t->GetLootId()))
                        items.insert(drop.item);
        }

        std::unordered_set<uint32> wanted;
        for (Index::Roster const& roster : r.rosters)
            if (auto itr = sData.trash.find(roster.instance); itr != sData.trash.end())
                for (auto const& [d, creatures] : itr->second.creatures)
                    for (auto const& [entry, spawns] : creatures)
                        eachDrop(Index::CreatureOn(entry, d, roster.raid), [&](Loot::Drop const& drop)
                        {
                            if (!(drop.flags & (LOOT_SHARED | LOOT_QUEST)) && !taken[roster.map].count(drop.item) && RawLoot::Good(drop.item))
                            {
                                itr->second.items.insert(drop.item);
                                wanted.insert(drop.item);
                            }
                        });

        // Every map a creature that drops one stands on.
        std::unordered_map<uint32, std::set<uint32>> maps;
        std::unordered_set<uint64> seen;
        auto stands = [&](uint32 map, uint32 entry)
        {
            CreatureTemplate const* t = entry && seen.insert((uint64(map) << 32) | entry).second ? sObjectMgr->GetCreatureTemplate(entry) : nullptr;
            if (!t)
                return;
            auto drops = [&](CreatureTemplate const* version)
            {
                if (version && version->lootid)
                    for (uint32 item : raw.Wanted(version->lootid, wanted))
                        maps[item].insert(map);
            };
            drops(t);
            for (uint32 version : t->DifficultyEntry)
                if (version)
                    drops(sObjectMgr->GetCreatureTemplate(version));
        };
        for (auto const& [spawn, data] : sObjectMgr->GetAllCreatureData())
            if (data.spawnMask && !r.creatureEvents.count(spawn))
            {
                stands(data.mapid, data.id);
                stands(data.mapid, data.id2);
                stands(data.mapid, data.id3);
            }

        for (auto& [instance, trash] : sData.trash)
            std::erase_if(trash.items, [&](uint32 item) { return !OfFewInstances(maps[item]); });
    }

    // ---- the commands ----------------------------------------------------------------------------------

    void Answer(Player* player, std::string const& command, std::string const& req, std::string const& meta, std::vector<std::string> const& rows)
    {
        Send(player, command + "R:" + req + ":" + meta);
        SendRows(player, command + "D:" + req, rows);
        Send(player, command + "E:" + req);
    }

    std::vector<std::string> TrashRows(uint32 instance, Index::Mode const& mode)
    {
        std::vector<std::string> rows;
        auto itr = sData.trash.find(instance);
        if (itr == sData.trash.end())
            return rows;
        auto creatures = itr->second.creatures.find(mode.difficulty);
        if (creatures == itr->second.creatures.end())
            return rows;

        struct Best
        {
            Loot::Drop drop;
            uint32 creature = 0;
            uint32 kinds = 0;
        };
        std::map<uint32, Best> best;
        for (auto const& [entry, spawns] : creatures->second)
            if (CreatureTemplate const* t = Index::CreatureOn(entry, mode.difficulty, mode.raid); t && t->lootid)
                for (Loot::Drop const& d : Loot::For(Loot::Store::Creature, t->lootid))
                    if (itr->second.items.count(d.item))
                    {
                        Best& b = best[d.item];
                        ++b.kinds;
                        if (!b.creature || d.chance > b.drop.chance)
                        {
                            b.drop = d;
                            b.creature = entry;
                        }
                    }
        std::map<uint32, uint32> named;
        for (auto const& [item, b] : best)
        {
            rows.push_back(Acore::StringFormat("I,{},{}", Index::LootRowOf(b.drop, b.creature), b.kinds));
            named[b.creature] = creatures->second.at(b.creature);
        }
        for (auto const& [entry, spawns] : named)
            rows.push_back(Acore::StringFormat("C,{},{},{}", entry, spawns, Escape(sObjectMgr->GetCreatureTemplate(entry)->Name, 60)));
        return rows;
    }
}

    void AddLoot(Loot::LootIds& ids)
    {
        sData = Data();
        Reading const r = Read();
        FindTrash(r);

        std::unordered_set<uint32> creature, object;
        for (Index::Roster const& roster : r.rosters)
            if (auto itr = sData.trash.find(roster.instance); itr != sData.trash.end())
                for (auto const& [d, creatures] : itr->second.creatures)
                    for (auto const& [entry, spawns] : creatures)
                        if (CreatureTemplate const* t = Index::CreatureOn(entry, d, roster.raid); t && t->lootid)
                            creature.insert(t->lootid);
        for (auto const& [spawn, data] : sObjectMgr->GetAllGOData())
            if (r.byMap.count(data.mapid))
                if (GameObjectTemplate const* t = sObjectMgr->GetGameObjectTemplate(data.id); t && t->type == GAMEOBJECT_TYPE_CHEST && t->chest.lootId)
                    object.insert(t->chest.lootId);

        auto add = [&](Loot::Store store, std::unordered_set<uint32> const& more)
        {
            std::vector<uint32>& list = ids[std::size_t(store)];
            std::unordered_set<uint32> const have(list.begin(), list.end());
            for (uint32 id : more)
                if (!have.count(id))
                    list.push_back(id);
        };
        add(Loot::Store::Creature, creature);
        add(Loot::Store::GameObject, object);
    }

    void Build()
    {
        uint32 const start = getMSTime();
        Reading const r = Read();
        RawLoot raw;
        raw.Load();
        PlaceBuilder builder(r, raw);
        builder.Creatures();
        builder.Mobs();
        builder.Objects();
        for (auto& [instance, rows] : sData.places)
            std::sort(rows.begin(), rows.end());
        KeepTrashItems(r, raw);

        std::size_t items = 0;
        for (auto const& [instance, trash] : sData.trash)
            items += trash.items.size();
        LOG_INFO("server.loading", ">> mod-forever-journal: {} places of rares, {} points of interest, {} quest mobs, and {} trash drops in {} ms", builder.rares, builder.points, builder.mobs, items, GetMSTimeDiffToNow(start));
    }

    bool Handle(Player* player, std::string_view command, std::string const& req, Args const& args)
    {
        if (command != "INSP" && command != "INST")
            return false;
        uint32 instance = 0;
        uint32 map = 0;
        if (args.size() >= 3 && ParseUInt(args[2], instance) && command == "INSP")
            for (Outside const& o : OUTSIDE)
                if (o.id == instance)
                    map = o.map + 1;    // one more, because the Eastern Kingdoms are map 0
        bool const outside = map != 0;
        if (outside)
            --map;
        else if (args.size() < 3 || !ParseUInt(args[2], instance) || !(map = Index::MapOf(instance)))
        {
            SendError(player, req, "bad");
            return true;
        }
        if (command == "INSP")
        {
            static std::vector<std::string> const NONE;
            auto itr = sData.places.find(instance);
            std::vector<std::string> const& rows = itr != sData.places.end() ? itr->second : NONE;
            Answer(player, "INSP", req, Acore::StringFormat("{}:{}", map, rows.size()), rows);
            return true;
        }
        Index::Mode mode;
        if (!Index::FindMode(args, 2, 3, mode))
        {
            SendError(player, req, "bad");
            return true;
        }
        std::vector<std::string> const rows = TrashRows(instance, mode);
        Answer(player, "INST", req, std::to_string(rows.size()), rows);
        return true;
    }
}
