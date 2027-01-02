/*
 * mod-forever-journal, Tofu Worldview fork: bosses defeated, and who of the account has what of the Collections. Addon: Data.lua (J.LoadBossKills) and CollectionData.lua.
 *
 * A boss counts once it was defeated on any difficulty. Everyone in the instance when the core credits the encounter gets it (Account::KIND_BOSS), so a boss that surrenders or an event counts as the core counts it. Kills from before this record come from what else the character database keeps (Account::SetBossProofs): boss kill statistics, unfinished achievements, and earned achievements that a kill of the boss is needed for.
 *
 *   DNG:<req>         -> DNGR:<req>:<rows>, DNGD rows, DNGE
 *       <instance>,<bosses>,<viewer>,<Horde>,<Alliance>,<both>,<rares>,<viewer>,<Horde>,<Alliance>,<rare encounters>   bit masks by boss key; bosses: the encounters that are no rares; both: the ones with a Horde and an Alliance version, done for the account only once each faction has defeated its own; rares and the three after it: by boss key less 100, killed as the Rares page counts it (Account::KIND_KILL); rare encounters: the encounters that are a rare by rank, by boss key
 *       S,<instance>,<variant>,<players>                         the players a mode is made for, where that isn't how many it lets in (mod-dynamic-scaling)
 *   OWN:<req>:<kind>  -> OWNR:<req>:<kind>:<rows>, OWND rows, OWNE
 *       <id>,<who>,<date>    kind M mounts, P pets, K consumables; who: 1 the viewer, 2 a Horde character, 4 an Alliance character, added up; only what someone has; date: of mounts and pets, when the account first had it, 1 when it had it before the journal kept count, 0 when unknown. Of mounts also R,<skill>: the viewer's riding skill, for the speed of mounts that go by it
 *
 * Released under the MIT License.
 */

#include "JournalTofuCounts.h"
#include "Journal.h"
#include "JournalAccount.h"
#include "JournalTofu.h"
#include "JournalTofuDungeons.h"
#include "JournalTofuGoals.h"
#include "JournalTofuInstance.h"
#include "JournalTofuPvpBosses.h"
#include "AchievementMgr.h"
#include "DBCStores.h"
#include "GlobalScript.h"
#include "Log.h"
#include "Map.h"
#include "ObjectMgr.h"
#include "Player.h"
#include "PlayerScript.h"
#include "ScriptMgr.h"
#include "StringFormat.h"
#include "UnitScript.h"
#include "WorldScript.h"
#include <algorithm>
#include <iterator>
#include <map>
#include <set>
#include <unordered_map>
#include <unordered_set>

namespace
{
    using namespace Journal;

    constexpr uint32 WHO_VIEWER = 1;
    constexpr uint32 WHO_HORDE = 2;
    constexpr uint32 WHO_ALLIANCE = 4;

    // Encounters whose enemies are the other faction's (Chris, 2026-12-26): one entry, for which the account needs both versions.
    struct TwoSided { uint32 map; uint32 key; };
    constexpr TwoSided TWO_SIDED[] =
    {
        { 650, 0 }, // Trial of the Champion: Grand Champions
        { 649, 2 }, // Trial of the Crusader: Faction Champions
        { 631, 2 }, // Icecrown Citadel: Gunship Battle
        { 576, 0 }, // The Nexus, heroic: Commander Stoutbeard or Kolurg
    };

    // The Nexus: an Alliance group's version of Commander Stoutbeard, whom the core credits alone.
    constexpr uint32 KOLURG = 26798;
    constexpr uint32 THE_NEXUS = 576;

    bool IsTwoSided(uint32 map, uint32 key)
    {
        return std::any_of(std::begin(TWO_SIDED), std::end(TWO_SIDED), [&](TwoSided const& t) { return t.map == map && t.key == key; });
    }

    // Built at startup and only read after, from map threads too.
    std::vector<Index::BossRef> sBosses;
    std::unordered_map<uint32, uint32> sEither; // creature whose death is a kill that the core credits nobody for -> boss id
    std::unordered_set<uint32> sCollected; // the mount and companion spells of the catalogs

    // Everyone in the instance, on the map's own thread.
    void Defeated(Map* map, uint32 boss)
    {
        map->DoForAllPlayers([boss](Player* player) { Account::Record(player, Account::KIND_BOSS, boss); });
    }

    // Which kill criteria and achievements prove that a boss was defeated.
    void ReadProofs()
    {
        std::unordered_map<uint32, uint32> scripted; // criterion -> boss
        auto bossOfEntry = [](uint32 map, uint32 creature) -> uint32
        {
            for (uint8 d = 0; d < MAX_DIFFICULTY; ++d)
                if (DungeonEncounterList const* list = sObjectMgr->GetDungeonEncounterList(map, Difficulty(d)))
                    for (DungeonEncounter const* e : *list)
                        if (e->creditType == ENCOUNTER_CREDIT_KILL_CREATURE && e->creditEntry == creature)
                            return Counts::BossId(map, Index::KeyOf(map, d, e->dbcEntry->encounterIndex));
            return 0;
        };
        for (Dungeons::Encounter const& e : Dungeons::SCRIPTED)
            if (uint32 boss = bossOfEntry(e.map, e.creature))
                scripted[e.criterion] = boss;
        for (Dungeons::Encounter const& e : Dungeons::EITHER)
            for (Index::BossRef const& b : sBosses)
                if (b.map == e.map && std::find(b.creatures.begin(), b.creatures.end(), e.creature) != b.creatures.end())
                {
                    // Any of them fulfills the criterion, so it proves none of them.
                    sEither[e.creature] = Counts::BossId(b.map, b.key);
                }

        sEither[KOLURG] = Counts::BossId(THE_NEXUS, 0);
        for (Index::BossRef const& b : sBosses)
            for (uint32 creature : b.uncredited)
                sEither[creature] = Counts::BossId(b.map, b.key);

        std::unordered_map<uint32, uint32> maps; // instance -> map
        for (Index::BossRef const& b : sBosses)
            maps[b.instance] = b.map;

        std::unordered_map<uint32, uint32> criteria;
        std::unordered_map<uint32, std::vector<uint32>> achievements;
        std::map<uint32, std::set<uint32>> killed; // achievement -> its bosses
        std::set<uint32> other;                    // achievements that ask for more than kills and quests
        for (AchievementCriteriaEntry const* c : sAchievementCriteriaStore)
        {
            if (!c)
                continue;
            uint32 boss = 0;
            if (c->requiredType == ACHIEVEMENT_CRITERIA_TYPE_KILL_CREATURE)
            {
                Index::Place place;
                if (auto itr = scripted.find(c->ID); itr != scripted.end())
                    boss = itr->second;
                else if (!Goals::IsMadeUpAsset(c->kill_creature.creatureID) && Index::FindBossOf(c->kill_creature.creatureID, place) && place.boss < 32)
                    if (auto map = maps.find(place.instance); map != maps.end())
                        boss = Counts::BossId(map->second, place.boss);
            }
            if (boss)
            {
                criteria[c->ID] = boss;
                killed[c->referredAchievement].insert(boss);
            }
            else if (c->requiredType != ACHIEVEMENT_CRITERIA_TYPE_COMPLETE_QUEST)
                other.insert(c->referredAchievement);
        }
        // The core deletes the progress of an achievement once it is earned, so an earned one speaks for its criteria: for all of them when it asks for all, and for its one boss when the rest are quests that end with the same kill.
        for (auto const& [id, bosses] : killed)
        {
            AchievementEntry const* ach = sAchievementStore.LookupEntry(id);
            if (!ach || (ach->flags & (ACHIEVEMENT_FLAG_SUMM | ACHIEVEMENT_FLAG_COUNTER)))
                continue;
            AchievementCriteriaEntryList const* all = sAchievementMgr->GetAchievementCriteriaByAchievement(id);
            bool const needsAll = !ach->count || (all && ach->count >= all->size());
            if (needsAll || (bosses.size() == 1 && !other.count(id)))
                achievements[id].assign(bosses.begin(), bosses.end());
        }
        LOG_INFO("module", "mod-forever-journal: {} bosses counted, {} kill criteria and {} achievements prove an earlier kill", sBosses.size(), criteria.size(), achievements.size());
        Account::SetBossProofs(std::move(criteria), std::move(achievements));
    }

    uint32 WhoHas(Account::Snapshot const& snap, Account::Kind kind, uint32 id)
    {
        uint32 who = 0;
        if (std::vector<Account::Done> const* list = snap.Who(kind, id))
            for (Account::Done const& d : *list)
            {
                if (d.guid == snap.viewer)
                    who |= WHO_VIEWER;
                who |= snap.InView(d.guid, Account::View::HORDE) ? WHO_HORDE : WHO_ALLIANCE;
            }
        return who;
    }

    constexpr uint32 BEFORE_COUNT = 1;

    // When the account first had a mount or companion: the earliest row of those who have it. BEFORE_COUNT when any of them had it before the journal kept count, 0 with no row. Copies that mod-account-bound writes have no row.
    uint32 CollectedOn(Account::Snapshot const& snap, uint32 id)
    {
        std::vector<Account::Done> const* holders = snap.Who(Account::KIND_SPELL, id);
        std::vector<Account::Done> const* rows = snap.Who(Account::KIND_COLLECTED, id);
        if (!holders || !rows)
            return 0;
        uint32 first = 0;
        for (Account::Done const& d : *holders)
            for (Account::Done const& row : *rows)
                if (row.guid == d.guid)
                {
                    if (!row.date)
                        return BEFORE_COUNT;
                    first = first ? std::min(first, row.date) : row.date;
                }
        return first;
    }

    // At startup, before anyone plays: everyone who has a spell that has no row at all had it before the journal kept count. Per spell, so that one new to the catalogs is covered, and a seed that failed runs again.
    void ReadCollected()
    {
        for (char letter : { 'M', 'P' })
            for (uint32 id : Collections::CatalogIds(letter))
                sCollected.insert(id);
        std::unordered_set<uint32> unseen = sCollected;
        if (QueryResult result = CharacterDatabase.Query("SELECT DISTINCT `id` FROM `mod_forever_journal_tofu_account_record` WHERE `kind` = {}", uint32(Account::KIND_COLLECTED)))
            do
                unseen.erase(result->Fetch()[0].Get<uint32>());
            while (result->NextRow());
        if (unseen.empty())
            return;
        std::string ids;
        for (uint32 id : unseen)
            ids += (ids.empty() ? "" : ",") + std::to_string(id);
        CharacterDatabase.DirectExecute("INSERT IGNORE INTO `mod_forever_journal_tofu_account_record` (`guid`, `kind`, `id`, `count`, `first`, `last`) SELECT `guid`, {}, `spell`, 1, 0, 0 FROM `character_spell` WHERE `spell` IN ({})", uint32(Account::KIND_COLLECTED), ids);
    }

    // A rare of the journal's lists, beside the encounters.
    struct RareRef { uint32 instance; uint32 bit; uint32 entry; };
    constexpr uint32 RARE_KEYS = 100;
    std::vector<RareRef> sRares; // built at startup, only read after

    void ReadRares()
    {
        sRares.clear();
        for (Index::Roster const& roster : Index::Rosters())
            for (Index::Roster::Member const& member : roster.bosses)
                if (member.key >= RARE_KEYS && member.key < RARE_KEYS + 32 && !member.creatures.empty())
                    sRares.push_back({ roster.instance, member.key - RARE_KEYS, member.creatures.front() });
    }

    void HandleBosses(Player* player, std::string const& req)
    {
        Account::Request request = { { Account::KIND_BOSS, {} } };
        std::vector<uint32> entries;
        for (RareRef const& r : sRares)
            entries.push_back(r.entry);
        if (!entries.empty())
            request.push_back({ Account::KIND_KILL, entries });
        Account::Load(player, request, [req](Player* viewer, Account::Snapshot const& snap)
        {
            struct Done
            {
                uint32 viewer = 0, horde = 0, alliance = 0;
                void Add(uint32 who, uint32 bit)
                {
                    viewer |= who & WHO_VIEWER ? bit : 0;
                    horde |= who & WHO_HORDE ? bit : 0;
                    alliance |= who & WHO_ALLIANCE ? bit : 0;
                }
            };
            struct Masks { uint32 bosses = 0, both = 0, rares = 0, rareEncounters = 0; Done boss, rare; };
            std::map<uint32, Masks> byInstance;
            for (Index::BossRef const& b : sBosses)
            {
                uint32 const bit = 1u << b.key;
                Masks& m = byInstance[b.instance];
                (b.rare ? m.rareEncounters : m.bosses) |= bit;
                if (IsTwoSided(b.map, b.key))
                    m.both |= bit;
                m.boss.Add(WhoHas(snap, Account::KIND_BOSS, Counts::BossId(b.map, b.key)), bit);
            }
            for (RareRef const& r : sRares)
            {
                // Bounty records the kills of the creatures it found a spawn for at startup; another could never be done.
                uint32 map = 0, zone = 0;
                if (!PvpBosses::HomeOf(r.entry, map, zone))
                    continue;
                Masks& m = byInstance[r.instance];
                m.rares |= 1u << r.bit;
                m.rare.Add(WhoHas(snap, Account::KIND_KILL, r.entry), 1u << r.bit);
            }
            std::vector<std::string> rows;
            for (auto const& [instance, m] : byInstance)
                rows.push_back(Acore::StringFormat("{},{},{},{},{},{},{},{},{},{},{}", instance, m.bosses, m.boss.viewer, m.boss.horde, m.boss.alliance, m.both, m.rares, m.rare.viewer, m.rare.horde, m.rare.alliance, m.rareEncounters));
            for (Index::ModeRef const& r : Index::Modes())
                if (uint32 const madeFor = Index::MadeFor(r.mode); madeFor != r.mode.players)
                    rows.push_back(Acore::StringFormat("S,{},{},{}", r.instance, r.variant, madeFor));
            Send(viewer, "DNGR:" + req + ":" + std::to_string(rows.size()));
            SendRows(viewer, "DNGD:" + req, rows);
            Send(viewer, "DNGE:" + req);
        });
    }

    void HandleOwners(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        char const letter = args.size() > 2 && args[2].size() == 1 ? args[2][0] : '-';
        if (letter != 'M' && letter != 'P' && letter != 'K')
        {
            SendError(player, req, "bad");
            return;
        }
        auto answer = [req, letter](Player* viewer, std::vector<std::string> const& rows)
        {
            Send(viewer, "OWNR:" + req + ":" + letter + ":" + std::to_string(rows.size()));
            SendRows(viewer, "OWND:" + req, rows);
            Send(viewer, "OWNE:" + req);
        };
        std::string const riding = letter == 'M' ? "R," + std::to_string(player->GetBaseSkillValue(SKILL_RIDING)) : "";
        std::vector<uint32> ids = Collections::CatalogIds(letter);
        if (ids.empty())
        {
            answer(player, {});
            return;
        }
        Account::Kind const kind = letter == 'K' ? Account::KIND_USED : Account::KIND_SPELL;
        std::vector<std::pair<uint32, uint32>> const temporary = letter == 'M' ? Collections::TemporaryMounts() : std::vector<std::pair<uint32, uint32>>();
        auto wanted = std::vector<std::pair<Account::Kind, std::vector<uint32>>>{ { kind, ids } };
        if (!temporary.empty())
        {
            std::vector<uint32> items;
            for (auto const& [item, spell] : temporary)
                items.push_back(item);
            wanted.push_back({ Account::KIND_USED, items });
        }
        if (kind == Account::KIND_SPELL)
            wanted.push_back({ Account::KIND_COLLECTED, ids });
        Account::Load(player, wanted, [answer, kind, ids, riding, temporary](Player* viewer, Account::Snapshot const& snap)
        {
            std::vector<std::string> rows;
            for (uint32 id : ids)
                if (uint32 const who = WhoHas(snap, kind, id))
                    rows.push_back(Acore::StringFormat("{},{},{}", id, who, kind == Account::KIND_SPELL ? CollectedOn(snap, id) : 0));
            for (auto const& [item, spell] : temporary)
                if (uint32 const who = WhoHas(snap, Account::KIND_USED, item))
                    rows.push_back(Acore::StringFormat("{},{}", spell, who));
            if (!riding.empty())
                rows.push_back(riding);
            answer(viewer, rows);
        });
    }

    class JournalTofuCountsPlayer : public PlayerScript
    {
    public:
        JournalTofuCountsPlayer() : PlayerScript("JournalTofuCountsPlayer", { PLAYERHOOK_ON_LEARN_SPELL }) { }

        void OnPlayerLearnSpell(Player* player, uint32 spell) override
        {
            if (sCollected.count(spell))
                Account::Record(player, Account::KIND_COLLECTED, spell);
        }
    };

    class JournalTofuCountsEncounter : public GlobalScript
    {
    public:
        JournalTofuCountsEncounter() : GlobalScript("JournalTofuCountsEncounter", { GLOBALHOOK_ON_AFTER_UPDATE_ENCOUNTER_STATE }) { }

        void OnAfterUpdateEncounterState(Map* map, EncounterCreditType type, uint32 creditEntry, Unit* /*source*/, Difficulty difficulty, DungeonEncounterList const* encounters, uint32 /*dungeonCompleted*/, bool /*updated*/) override
        {
            if (!map || !encounters)
                return;
            for (DungeonEncounter const* e : *encounters)
                if (e->creditType == type && e->creditEntry == creditEntry)
                    Defeated(map, Counts::BossId(map->GetId(), Index::KeyOf(map->GetId(), uint8(difficulty), e->dbcEntry->encounterIndex)));
        }
    };

    // The Edge of Madness of Zul'Gurub: one of four bosses comes, each a boss of its own here, and the core credits only one of them. Commander Kolurg of the Nexus isn't credited either, nor are the bosses that its encounter list lacks (mod_forever_journal_tofu_dungeon_boss).
    class JournalTofuCountsDeath : public UnitScript
    {
    public:
        JournalTofuCountsDeath() : UnitScript("JournalTofuCountsDeath", true, { UNITHOOK_ON_UNIT_DEATH }) { }

        void OnUnitDeath(Unit* unit, Unit* /*killer*/) override
        {
            if (!unit->IsCreature())
                return;
            auto itr = sEither.find(unit->GetEntry());
            if (itr != sEither.end() && itr->second / 100 == unit->GetMapId())
                Defeated(unit->GetMap(), itr->second);
        }
    };

    class JournalTofuCountsWorld : public WorldScript
    {
    public:
        JournalTofuCountsWorld() : WorldScript("JournalTofuCountsWorld", { WORLDHOOK_ON_STARTUP }) { }

        // After the index: the loader registers this one after AddJournalScripts.
        void OnStartup() override
        {
            if (!GetConfig().enabled)
                return;
            sBosses = Index::Bosses();
            ReadRares();
            ReadProofs();
            ReadCollected();
        }
    };
}

void AddJournalTofuCounts()
{
    Journal::RegisterCommand("DNG", [](Player* player, std::string_view /*command*/, std::string const& req, std::vector<std::string_view> const& /*args*/) { HandleBosses(player, req); }, 2.0f);
    Journal::RegisterCommand("OWN", [](Player* player, std::string_view /*command*/, std::string const& req, std::vector<std::string_view> const& args) { HandleOwners(player, req, args); }, 2.0f);
    new JournalTofuCountsPlayer();
    new JournalTofuCountsEncounter();
    new JournalTofuCountsDeath();
    new JournalTofuCountsWorld();
}
